"""Règles métier de l'authentification.

Principes appliqués :
- messages d'erreur identiques pour "email inconnu" et "mauvais mot de passe" ;
- aucun jeton stocké en clair (seulement leur empreinte) ;
- refresh token à rotation : chaque utilisation en produit un nouveau ;
- chaque événement sensible est écrit dans le journal d'audit.
"""
from datetime import timedelta

from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app.core.clock import as_utc, utcnow
from app.core.config import settings
from app.core.email import EmailSender
from app.core.exceptions import AppError
from app.core.security import (
    DUMMY_PASSWORD_HASH,
    create_access_token,
    generate_opaque_token,
    hash_password,
    hash_token,
    verify_password,
)
from app.modules.audit import service as audit
from app.modules.auth import repository as auth_repo
from app.modules.auth.models import PasswordResetToken, RefreshToken
from app.modules.auth.schemas import TokenResponse
from app.modules.users import repository as users_repo
from app.modules.users.models import User, UserRole

EMAIL_TAKEN = "Un compte existe déjà avec cet email."
INVALID_CREDENTIALS = "Email ou mot de passe incorrect."
ACCOUNT_DISABLED = "Ce compte est désactivé."
SESSION_EXPIRED = "Session expirée. Veuillez vous reconnecter."
INVALID_RESET = "Lien invalide ou expiré."
FORGOT_PASSWORD_MESSAGE = "Si un compte existe pour cet email, un lien de réinitialisation a été envoyé."


def normalize_email(email: str) -> str:
    return email.strip().lower()


def _issue_tokens(db: Session, user: User) -> TokenResponse:
    """Crée un access token (JWT) et un refresh token. L'appelant doit faire le commit."""
    raw_refresh = generate_opaque_token()
    db.add(
        RefreshToken(
            user_id=user.id,
            token_hash=hash_token(raw_refresh),
            expires_at=utcnow() + timedelta(days=settings.refresh_token_expire_days),
        )
    )
    return TokenResponse(
        access_token=create_access_token(user.id, user.role.value),
        refresh_token=raw_refresh,
        expires_in=settings.access_token_expire_minutes * 60,
    )


def register(db: Session, email: str, password: str, ip: str | None) -> User:
    email = normalize_email(email)
    if users_repo.get_by_email(db, email) is not None:
        raise AppError(409, EMAIL_TAKEN)

    # Le rôle est toujours USER à l'inscription : le client ne peut pas le choisir.
    user = User(email=email, password_hash=hash_password(password), role=UserRole.USER)
    db.add(user)
    try:
        db.flush()  # envoie l'INSERT maintenant : détecte un doublon créé en parallèle
    except IntegrityError:
        db.rollback()
        raise AppError(409, EMAIL_TAKEN) from None

    audit.record(db, audit.USER_REGISTERED, actor_id=user.id, target_user_id=user.id, ip=ip)
    db.commit()
    return user


def login(db: Session, email: str, password: str, ip: str | None) -> TokenResponse:
    user = users_repo.get_by_email(db, normalize_email(email))

    # On vérifie TOUJOURS un hash, même si l'email n'existe pas : le temps de réponse
    # ne permet donc pas de deviner si un compte existe.
    password_ok = verify_password(password, user.password_hash if user else DUMMY_PASSWORD_HASH)

    if user is None or not password_ok:
        audit.record(db, audit.LOGIN_FAILED, target_user_id=user.id if user else None, ip=ip)
        db.commit()  # on valide AVANT de lever l'erreur, sinon le journal serait annulé
        raise AppError(401, INVALID_CREDENTIALS)

    if not user.is_active:
        audit.record(db, audit.LOGIN_BLOCKED, actor_id=user.id, target_user_id=user.id, ip=ip)
        db.commit()
        raise AppError(403, ACCOUNT_DISABLED)

    tokens = _issue_tokens(db, user)
    audit.record(db, audit.LOGIN_SUCCESS, actor_id=user.id, target_user_id=user.id, ip=ip)
    db.commit()
    return tokens


def refresh(db: Session, raw_refresh_token: str, ip: str | None) -> TokenResponse:
    row = auth_repo.get_refresh_token(db, hash_token(raw_refresh_token))
    if row is None:
        raise AppError(401, SESSION_EXPIRED)

    if row.revoked_at is not None:
        # Un jeton déjà utilisé est rejoué : il a peut-être été volé.
        # Par précaution, on coupe toutes les sessions de cet utilisateur.
        auth_repo.revoke_all_refresh_tokens(db, row.user_id)
        audit.record(db, audit.REFRESH_REUSE_DETECTED, target_user_id=row.user_id, ip=ip)
        db.commit()
        raise AppError(401, SESSION_EXPIRED)

    if as_utc(row.expires_at) <= utcnow():
        raise AppError(401, SESSION_EXPIRED)

    user = users_repo.get_by_id(db, row.user_id)
    if user is None or not user.is_active:
        raise AppError(401, SESSION_EXPIRED)

    row.revoked_at = utcnow()  # rotation : l'ancien jeton ne sert plus
    tokens = _issue_tokens(db, user)
    db.commit()
    return tokens


def logout(db: Session, raw_refresh_token: str) -> None:
    row = auth_repo.get_refresh_token(db, hash_token(raw_refresh_token))
    if row is not None and row.revoked_at is None:
        row.revoked_at = utcnow()
        db.commit()


def forgot_password(db: Session, email: str, email_sender: EmailSender, ip: str | None) -> None:
    user = users_repo.get_by_email(db, normalize_email(email))
    if user is not None and user.is_active:
        raw_token = generate_opaque_token()
        db.add(
            PasswordResetToken(
                user_id=user.id,
                token_hash=hash_token(raw_token),
                expires_at=utcnow() + timedelta(minutes=settings.password_reset_expire_minutes),
            )
        )
        audit.record(db, audit.PASSWORD_RESET_REQUESTED, target_user_id=user.id, ip=ip)
        db.commit()
        email_sender.send_password_reset(user.email, raw_token)
    # Réponse identique que le compte existe ou non (voir le router).


def reset_password(db: Session, raw_token: str, new_password: str, ip: str | None) -> None:
    row = auth_repo.get_reset_token(db, hash_token(raw_token))
    if row is None or row.used_at is not None or as_utc(row.expires_at) <= utcnow():
        raise AppError(400, INVALID_RESET)

    user = users_repo.get_by_id(db, row.user_id)
    if user is None or not user.is_active:
        raise AppError(400, INVALID_RESET)

    user.password_hash = hash_password(new_password)
    row.used_at = utcnow()
    auth_repo.revoke_all_refresh_tokens(db, user.id)  # on déconnecte tous les appareils
    audit.record(db, audit.PASSWORD_RESET_COMPLETED, actor_id=user.id, target_user_id=user.id, ip=ip)
    db.commit()


def create_admin(db: Session, email: str, password: str) -> User:
    """Utilisé uniquement par le script en ligne de commande (jamais exposé par l'API)."""
    email = normalize_email(email)
    user = users_repo.get_by_email(db, email)
    if user is None:
        user = User(email=email, password_hash=hash_password(password), role=UserRole.ADMIN)
        db.add(user)
        db.flush()
    else:
        user.role = UserRole.ADMIN
    audit.record(db, audit.ADMIN_ACCOUNT_CREATED, target_user_id=user.id, details={"via": "cli"})
    db.commit()
    return user

