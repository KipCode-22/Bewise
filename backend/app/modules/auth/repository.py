"""Accès aux tables refresh_tokens et password_reset_tokens."""
import uuid

from sqlalchemy import select, update
from sqlalchemy.orm import Session

from app.core.clock import utcnow
from app.modules.auth.models import PasswordResetToken, RefreshToken


def get_refresh_token(db: Session, token_hash: str) -> RefreshToken | None:
    return db.scalar(select(RefreshToken).where(RefreshToken.token_hash == token_hash))


def revoke_all_refresh_tokens(db: Session, user_id: uuid.UUID) -> None:
    """Déconnecte l'utilisateur de tous ses appareils."""
    db.execute(
        update(RefreshToken)
        .where(RefreshToken.user_id == user_id, RefreshToken.revoked_at.is_(None))
        .values(revoked_at=utcnow())
    )


def get_reset_token(db: Session, token_hash: str) -> PasswordResetToken | None:
    return db.scalar(select(PasswordResetToken).where(PasswordResetToken.token_hash == token_hash))
