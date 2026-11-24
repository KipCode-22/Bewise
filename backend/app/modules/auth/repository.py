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


def latest_pending_reset(db: Session, user_id) -> PasswordResetToken | None:
    """Le dernier code de réinitialisation non utilisé de ce compte (les précédents sont annulés à chaque demande)."""
    return db.scalar(
        select(PasswordResetToken)
        .where(PasswordResetToken.user_id == user_id, PasswordResetToken.used_at.is_(None))
        .order_by(PasswordResetToken.created_at.desc())
        .limit(1)
    )


def cancel_pending_resets(db: Session, user_id) -> None:
    db.execute(
        update(PasswordResetToken)
        .where(PasswordResetToken.user_id == user_id, PasswordResetToken.used_at.is_(None))
        .values(used_at=utcnow())
    )
