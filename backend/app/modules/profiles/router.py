from fastapi import APIRouter, Depends
from sqlalchemy.orm import Session

from app.db.session import get_db
from app.modules.auth.dependencies import get_current_user
from app.modules.profiles import service
from app.modules.profiles.models import UserProfile
from app.modules.profiles.schemas import ProfileRead, ProfileUpdate
from app.modules.users.models import User

router = APIRouter(prefix="/profile", tags=["profile"])


@router.get("/me", response_model=ProfileRead)
def read_profile(user: User = Depends(get_current_user), db: Session = Depends(get_db)) -> UserProfile:
    return service.get_or_create(db, user.id)


@router.patch("/me", response_model=ProfileRead)
def update_profile(
    payload: ProfileUpdate,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> UserProfile:
    return service.update_profile(db, user.id, payload)
