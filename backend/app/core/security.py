"""Briques de sécurité : mots de passe, jetons JWT, jetons opaques.

Rien ici ne touche la base de données : ce sont des fonctions pures, faciles à tester.
"""
import hashlib
import secrets
import uuid
from datetime import timedelta

import jwt
from argon2 import PasswordHasher
from argon2.exceptions import InvalidHashError, VerificationError

from app.core.clock import utcnow
from app.core.config import settings

_hasher = PasswordHasher()

# Hash factice : sert à "perdre le même temps" quand l'email n'existe pas (voir auth/service.py).
DUMMY_PASSWORD_HASH = _hasher.hash("mot-de-passe-factice")


def hash_password(password: str) -> str:
    """Argon2id : lent exprès, avec un sel aléatoire inclus dans le résultat."""
    return _hasher.hash(password)


def verify_password(password: str, password_hash: str) -> bool:
    try:
        return _hasher.verify(password_hash, password)
    except (VerificationError, InvalidHashError):
        return False


def create_access_token(user_id: uuid.UUID, role: str, expires_delta: timedelta | None = None) -> str:
    now = utcnow()
    lifetime = expires_delta or timedelta(minutes=settings.access_token_expire_minutes)
    payload = {"sub": str(user_id), "role": role, "type": "access", "iat": now, "exp": now + lifetime}
    return jwt.encode(payload, settings.secret_key, algorithm=settings.jwt_algorithm)


def decode_access_token(token: str) -> dict:
    """Lève jwt.PyJWTError si le jeton est invalide, falsifié ou expiré."""
    payload = jwt.decode(token, settings.secret_key, algorithms=[settings.jwt_algorithm])
    if payload.get("type") != "access":
        raise jwt.InvalidTokenError("Type de jeton incorrect")
    return payload


def generate_opaque_token() -> str:
    """Jeton aléatoire imprévisible (refresh token, jeton de réinitialisation)."""
    return secrets.token_urlsafe(48)


def hash_token(token: str) -> str:
    """On ne stocke jamais un jeton en clair en base, uniquement son empreinte SHA-256."""
    return hashlib.sha256(token.encode("utf-8")).hexdigest()
