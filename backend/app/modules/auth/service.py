"""Règles métier de l'authentification.

Principes appliqués :
- messages d'erreur identiques pour "email inconnu" et "mauvais mot de passe" ;
- aucun jeton stocké en clair (seulement leur empreinte) ;
- refresh token à rotation : chaque utilisation en produit un nouveau ;
- chaque événement sensible est écrit dans le journal d'audit.
"""
import hashlib
import hmac
import secrets
import uuid
from datetime import timedelta

from sqlalchemy import func, select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app.core import totp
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
from app.modules.audit.models import AuditLog
from app.modules.auth import repository as auth_repo
from app.modules.auth.models import PasswordResetToken, RefreshToken
from app.modules.auth.schemas import TokenResponse, TwoFactorSetup, TwoFactorStatus
from app.modules.users import repository as users_repo
from app.modules.users.models import User, UserRole

EMAIL_TAKEN = "Un compte existe déjà avec cet email."
INVALID_CREDENTIALS = "Email ou mot de passe incorrect."
ACCOUNT_DISABLED = "Ce compte est désactivé."
SESSION_EXPIRED = "Session expirée. Veuillez vous reconnecter."
INVALID_RESET = "Code incorrect ou expiré."
FORGOT_PASSWORD_MESSAGE = "Si un compte existe pour cet email, un code de réinitialisation a été envoyé."
TOO_MANY_ATTEMPTS = "Trop de tentatives. Réessayez dans quelques minutes."
OTP_REQUIRED = "Saisissez le code de votre application d'authentification."
OTP_INVALID = "Code de vérification incorrect."
TWO_FACTOR_ALREADY = "La double authentification est déjà activée."
TWO_FACTOR_NOT_SET = "Commencez par configurer la double authentification."


def _failures_since(db: Session, since, *, user_id=None, ip: str | None = None) -> tuple[int, object]:
    """(nombre d'échecs de connexion depuis `since`, date du plus ancien) pour un compte ou une adresse IP."""
    stmt = select(func.count(AuditLog.id), func.min(AuditLog.created_at)).where(
        AuditLog.action == audit.LOGIN_FAILED, AuditLog.created_at >= since
    )
    stmt = stmt.where(AuditLog.target_user_id == user_id) if user_id is not None else stmt.where(AuditLog.ip_address == ip)
    count, oldest = db.execute(stmt).one()
    return int(count), oldest


def _check_rate_limit(db: Session, user: User | None, ip: str | None) -> None:
    """Refuse la tentative (429) si le compte ou l'adresse IP a trop d'échecs récents, AVANT de vérifier le mot de
    passe : un attaquant ne peut pas continuer à essayer. Une connexion réussie remet le compteur du compte à zéro."""
    window = timedelta(minutes=settings.login_window_minutes)
    now = utcnow()
    checks = []
    if user is not None:
        last_success = db.scalar(
            select(func.max(AuditLog.created_at)).where(
                AuditLog.action == audit.LOGIN_SUCCESS, AuditLog.target_user_id == user.id
            )
        )
        since = max(now - window, as_utc(last_success)) if last_success else now - window
        checks.append((_failures_since(db, since, user_id=user.id), settings.login_max_failures_per_account))
    if ip:
        checks.append((_failures_since(db, now - window, ip=ip), settings.login_max_failures_per_ip))
    for (count, oldest), limit in checks:
        if count >= limit:
            retry = max(int((as_utc(oldest) + window - now).total_seconds()), 60)
            audit.record(db, audit.LOGIN_RATE_LIMITED, target_user_id=user.id if user else None, ip=ip)
            db.commit()
            raise AppError(429, TOO_MANY_ATTEMPTS, code="TOO_MANY_ATTEMPTS", headers={"Retry-After": str(retry)})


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


def login(db: Session, email: str, password: str, ip: str | None, otp: str | None = None) -> TokenResponse:
    user = users_repo.get_by_email(db, normalize_email(email))
    _check_rate_limit(db, user, ip)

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

    if user.totp_enabled:
        if not otp:
            # Pas un échec : le mot de passe est bon, l'application doit maintenant demander le code.
            raise AppError(401, OTP_REQUIRED, code="OTP_REQUIRED")
        step = totp.verify(user.totp_secret or "", otp, utcnow(), user.totp_last_step)
        if step is None:
            audit.record(db, audit.LOGIN_FAILED, target_user_id=user.id, details={"reason": "otp"}, ip=ip)
            db.commit()
            raise AppError(401, OTP_INVALID, code="OTP_INVALID")
        user.totp_last_step = step

    tokens = _issue_tokens(db, user)
    audit.record(db, audit.LOGIN_SUCCESS, actor_id=user.id, target_user_id=user.id, ip=ip)
    db.commit()
    return tokens


def two_factor_status(user: User) -> TwoFactorStatus:
    return TwoFactorStatus(
        enabled=user.totp_enabled, required=settings.admin_2fa_required and user.role == UserRole.ADMIN
    )


def two_factor_setup(db: Session, user: User) -> TwoFactorSetup:
    """Nouvelle clé, en attente : elle ne protège le compte qu'une fois un premier code confirmé."""
    if user.totp_enabled:
        raise AppError(409, TWO_FACTOR_ALREADY)
    user.totp_secret = totp.generate_secret()
    user.totp_last_step = None
    db.commit()
    return TwoFactorSetup(secret=user.totp_secret, otpauth_uri=totp.provisioning_uri(user.totp_secret, user.email))


def two_factor_enable(db: Session, user: User, code: str, ip: str | None) -> TwoFactorStatus:
    if user.totp_enabled:
        raise AppError(409, TWO_FACTOR_ALREADY)
    if not user.totp_secret:
        raise AppError(409, TWO_FACTOR_NOT_SET)
    step = totp.verify(user.totp_secret, code, utcnow(), user.totp_last_step)
    if step is None:
        raise AppError(422, OTP_INVALID, code="OTP_INVALID")
    user.totp_enabled = True
    user.totp_last_step = step
    audit.record(db, audit.TWO_FACTOR_ENABLED, actor_id=user.id, target_user_id=user.id, ip=ip)
    db.commit()
    return two_factor_status(user)


def two_factor_disable(db: Session, user: User, code: str, ip: str | None) -> TwoFactorStatus:
    """Désactiver demande un code valide : un voleur de session ne peut pas retirer la protection."""
    if not user.totp_enabled:
        return two_factor_status(user)
    step = totp.verify(user.totp_secret or "", code, utcnow(), user.totp_last_step)
    if step is None:
        raise AppError(422, OTP_INVALID, code="OTP_INVALID")
    user.totp_enabled = False
    user.totp_secret = None
    user.totp_last_step = None
    audit.record(db, audit.TWO_FACTOR_DISABLED, actor_id=user.id, target_user_id=user.id, ip=ip)
    db.commit()
    return two_factor_status(user)


def refresh(db: Session, raw_refresh_token: str, ip: str | None) -> TokenResponse:
    row = auth_repo.get_refresh_token(db, hash_token(raw_refresh_token))
    if row is None:
        raise AppError(401, SESSION_EXPIRED)

    if row.revoked_at is not None:
        if utcnow() - as_utc(row.revoked_at) <= timedelta(seconds=settings.refresh_reuse_grace_seconds):
            # Rejeu juste après la rotation : très probablement le même téléphone qui réessaie après une coupure.
            # On refuse ce jeton, mais SANS couper les sessions des autres appareils.
            audit.record(db, audit.REFRESH_REUSE_GRACE, target_user_id=row.user_id, ip=ip)
            db.commit()
            raise AppError(401, SESSION_EXPIRED)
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


RESET_CODE_MAX_ATTEMPTS = 5


def _reset_code_hash(token_id: uuid.UUID, code: str) -> str:
    """Empreinte du code, liée à sa ligne et à la clé secrète du serveur : la base seule ne permet pas de le retrouver."""
    message = f"{token_id}:{code}".encode()
    return hmac.new(settings.secret_key.encode(), message, hashlib.sha256).hexdigest()


def forgot_password(db: Session, email: str, email_sender: EmailSender, ip: str | None) -> None:
    """Envoie un code à 6 chiffres, valable 30 minutes. Une nouvelle demande annule le code précédent."""
    user = users_repo.get_by_email(db, normalize_email(email))
    if user is not None and user.is_active:
        recent = db.scalar(
            select(func.count(AuditLog.id)).where(
                AuditLog.action == audit.PASSWORD_RESET_REQUESTED,
                AuditLog.target_user_id == user.id,
                AuditLog.created_at >= utcnow() - timedelta(hours=1),
            )
        )
        if recent >= settings.password_reset_max_per_hour:
            # Limite atteinte : on n'envoie rien, mais la réponse reste identique (on ne révèle pas le compte).
            audit.record(db, audit.PASSWORD_RESET_THROTTLED, target_user_id=user.id, ip=ip)
            db.commit()
            return
        auth_repo.cancel_pending_resets(db, user.id)
        code = f"{secrets.randbelow(10**6):06d}"
        token_id = uuid.uuid4()
        db.add(
            PasswordResetToken(
                id=token_id,
                user_id=user.id,
                token_hash=_reset_code_hash(token_id, code),
                expires_at=utcnow() + timedelta(minutes=settings.password_reset_expire_minutes),
            )
        )
        audit.record(db, audit.PASSWORD_RESET_REQUESTED, target_user_id=user.id, ip=ip)
        db.commit()
        email_sender.send_password_reset(user.email, code)
    # Réponse identique que le compte existe ou non (voir le router).


def _consume_reset_code(db: Session, user: User | None, code: str, ip: str | None) -> bool:
    """Vrai si `code` est le code en cours de ce compte (il est alors marqué utilisé). Un mauvais code est compté :
    5 erreurs l'annulent, impossible de deviner parmi le million de possibilités. L'appelant fait le commit."""
    row = auth_repo.latest_pending_reset(db, user.id) if user is not None and user.is_active else None
    if row is None or as_utc(row.expires_at) <= utcnow():
        return False
    cleaned = "".join(ch for ch in code if ch.isdigit())
    if not hmac.compare_digest(_reset_code_hash(row.id, cleaned), row.token_hash):
        audit.record(db, audit.PASSWORD_RESET_FAILED, target_user_id=user.id, ip=ip)
        db.flush()  # pour que le comptage inclue cet échec
        failures = db.scalar(
            select(func.count(AuditLog.id)).where(
                AuditLog.action == audit.PASSWORD_RESET_FAILED,
                AuditLog.target_user_id == user.id,
                AuditLog.created_at >= as_utc(row.created_at),
            )
        )
        if failures >= RESET_CODE_MAX_ATTEMPTS:
            row.used_at = utcnow()  # code annulé : il faudra en demander un nouveau
        return False
    row.used_at = utcnow()
    return True


def _notify_password_changed(email_sender: EmailSender, user: User) -> None:
    # Après le commit : si quelqu'un d'autre a changé le mot de passe, le titulaire du compte est prévenu.
    email_sender.send_password_changed(user.email)


def reset_password(
    db: Session, email: str, code: str, new_password: str, ip: str | None, email_sender: EmailSender
) -> None:
    """Mot de passe oublié (sans être connecté) : email + code à 6 chiffres reçu par email."""
    user = users_repo.get_by_email(db, normalize_email(email))
    if not _consume_reset_code(db, user, code, ip):
        db.commit()
        raise AppError(400, INVALID_RESET)

    user.password_hash = hash_password(new_password)
    auth_repo.revoke_all_refresh_tokens(db, user.id)  # on déconnecte tous les appareils
    audit.record(db, audit.PASSWORD_RESET_COMPLETED, actor_id=user.id, target_user_id=user.id, ip=ip)
    db.commit()
    _notify_password_changed(email_sender, user)


WRONG_PASSWORD = "Mot de passe actuel incorrect."
PASSWORD_CHANGE_NEEDS_PROOF = "Indiquez votre mot de passe actuel ou le code reçu par email."


def request_password_code(db: Session, user: User, email_sender: EmailSender, ip: str | None) -> None:
    """Utilisateur connecté qui ne se souvient plus de son mot de passe actuel : code envoyé à SON adresse."""
    forgot_password(db, user.email, email_sender, ip)


def change_password(
    db: Session,
    user: User,
    new_password: str,
    ip: str | None,
    email_sender: EmailSender,
    *,
    current_password: str | None = None,
    code: str | None = None,
) -> TokenResponse:
    """Changer son mot de passe en étant connecté. Il faut prouver qu'on est le titulaire du compte (mot de passe
    actuel, ou code reçu par email) : quelqu'un qui emprunte un téléphone déverrouillé ne peut pas le changer.

    Toutes les autres sessions sont coupées ; ce téléphone reçoit de nouveaux jetons et reste connecté.
    Un email prévient le titulaire du compte."""
    if not current_password and not code:
        raise AppError(422, PASSWORD_CHANGE_NEEDS_PROOF)

    window = utcnow() - timedelta(minutes=settings.login_window_minutes)
    recent_failures = db.scalar(
        select(func.count(AuditLog.id)).where(
            AuditLog.action == audit.PASSWORD_CHANGE_FAILED,
            AuditLog.target_user_id == user.id,
            AuditLog.created_at >= window,
        )
    )
    if recent_failures >= settings.login_max_failures_per_account:
        raise AppError(429, TOO_MANY_ATTEMPTS, code="TOO_MANY_ATTEMPTS", headers={"Retry-After": "900"})

    if current_password:
        if not verify_password(current_password, user.password_hash):
            audit.record(db, audit.PASSWORD_CHANGE_FAILED, actor_id=user.id, target_user_id=user.id, ip=ip)
            db.commit()
            raise AppError(400, WRONG_PASSWORD, code="WRONG_PASSWORD")
    elif not _consume_reset_code(db, user, code or "", ip):
        db.commit()
        raise AppError(400, INVALID_RESET, code="INVALID_CODE")

    user.password_hash = hash_password(new_password)
    auth_repo.revoke_all_refresh_tokens(db, user.id)
    tokens = _issue_tokens(db, user)
    audit.record(db, audit.PASSWORD_CHANGED, actor_id=user.id, target_user_id=user.id, ip=ip)
    db.commit()
    _notify_password_changed(email_sender, user)
    return tokens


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

