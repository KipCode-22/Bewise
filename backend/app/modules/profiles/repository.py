import uuid

from sqlalchemy.orm import Session

from app.modules.profiles.models import UserProfile


def get_by_user_id(db: Session, user_id: uuid.UUID) -> UserProfile | None:
    return db.get(UserProfile, user_id)
