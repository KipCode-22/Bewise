import uuid

from sqlalchemy.orm import Session

from app.core.exceptions import AppError
from app.modules.audit import service as audit
from app.modules.auth import repository as auth_repo
from app.modules.users import repository as users_repo
from app.modules.users.models import User


def set_user_status(db: Session, actor: User, user_id: uuid.UUID, is_active: bool, ip: str | None) -> User:
    if actor.id == user_id:
        raise AppError(400, "Vous ne pouvez pas modifier le statut de votre propre compte.")

    target = users_repo.get_by_id(db, user_id)
    if target is None:
        raise AppError(404, "Utilisateur introuvable.")

    if target.is_active != is_active:
        target.is_active = is_active
        if not is_active:
            auth_repo.revoke_all_refresh_tokens(db, target.id)  # coupe ses sessions ouvertes
        audit.record(
            db,
            audit.ADMIN_USER_STATUS_CHANGED,
            actor_id=actor.id,
            target_user_id=target.id,
            details={"is_active": is_active},
            ip=ip,
        )
    db.commit()
    return target
