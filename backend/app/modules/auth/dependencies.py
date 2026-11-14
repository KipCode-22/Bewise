"""Dépendances FastAPI de sécurité : qui est l'utilisateur ? a-t-il le droit ?"""
import uuid

import jwt
from fastapi import Depends
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from sqlalchemy.orm import Session

from app.core.email import ConsoleEmailSender, EmailSender
from app.core.exceptions import AppError
from app.core.security import decode_access_token
from app.db.session import get_db
from app.modules.users.models import User, UserRole

bearer_scheme = HTTPBearer(auto_error=False)


def get_email_sender() -> EmailSender:
    return ConsoleEmailSender()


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
    return user


def require_roles(*allowed: UserRole):
    def checker(user: User = Depends(get_current_user)) -> User:
        if user.role not in allowed:
            raise AppError(403, "Accès refusé.")
        return user

    return checker


require_admin = require_roles(UserRole.ADMIN)
