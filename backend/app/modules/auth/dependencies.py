"""Dépendances FastAPI de sécurité : qui est l'utilisateur ? a-t-il le droit ?"""
import uuid
from datetime import timedelta

import jwt
from fastapi import Depends
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from sqlalchemy.orm import Session

from app.core.clock import as_utc, utcnow
from app.core.config import settings
from app.core.email import ConsoleEmailSender, EmailSender, SmtpEmailSender, smtp_ready
from app.core.exceptions import AppError
from app.core.security import decode_access_token
from app.db.session import get_db
from app.modules.users.models import User, UserRole

bearer_scheme = HTTPBearer(auto_error=False)


def get_email_sender() -> EmailSender:
    # Un vrai serveur SMTP s'il est configuré (production), sinon les logs (développement).
    return SmtpEmailSender(settings) if smtp_ready(settings) else ConsoleEmailSender()


def get_current_user(
    credentials: HTTPAuthorizationCredentials | None = Depends(bearer_scheme),
    db: Session = Depends(get_db),
) -> User:
    if credentials is None:
        raise AppError(401, "Authentification requise.")
    try:
        payload = decode_access_token(credentials.credentials)
        user_id = uuid.UUID(payload["sub"])
    except (jwt.PyJWTError, KeyError, ValueError):
        raise AppError(401, "Jeton invalide ou expiré.") from None

    # On relit l'utilisateur en base à chaque requête : son rôle et son statut actuels
    # font foi, pas ce qui est écrit dans le jeton.
    user = db.get(User, user_id)
    if user is None or not user.is_active:
        raise AppError(401, "Jeton invalide ou expiré.")
    _touch_last_seen(db, user)
    return user


LAST_SEEN_PRECISION = timedelta(minutes=1)


def _touch_last_seen(db: Session, user: User) -> None:
    """Note l'activité du compte (pour « utilisateurs en ligne »). Au plus une écriture par minute et par compte :
    l'application fait plusieurs requêtes à chaque écran, inutile d'écrire en base à chaque fois."""
    now = utcnow()
    if user.last_seen_at is None or now - as_utc(user.last_seen_at) >= LAST_SEEN_PRECISION:
        user.last_seen_at = now
        db.commit()


def require_roles(*allowed: UserRole):
    def checker(user: User = Depends(get_current_user)) -> User:
        if user.role not in allowed:
            raise AppError(403, "Accès refusé.")
        return user

    return checker


_admin_role = require_roles(UserRole.ADMIN)


def require_admin(user: User = Depends(_admin_role)) -> User:
    """ADMIN, et double authentification activée si la configuration l'exige (ADMIN_2FA_REQUIRED=true)."""
    if settings.admin_2fa_required and not user.totp_enabled:
        raise AppError(
            403,
            "Activez la double authentification pour accéder à l'administration.",
            code="ADMIN_2FA_REQUIRED",
        )
    return user
