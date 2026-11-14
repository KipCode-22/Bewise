"""Routes réservées au rôle ADMIN. Elles ne donnent accès qu'aux comptes, jamais aux finances."""
import uuid

from fastapi import APIRouter, Depends, Query, Request
from sqlalchemy.orm import Session

from app.core.http import client_ip
from app.db.session import get_db
from app.modules.admin import service
from app.modules.admin.schemas import UserStatusUpdate
from app.modules.auth.dependencies import require_admin
from app.modules.users import repository as users_repo
from app.modules.users.models import User
from app.modules.users.schemas import UserRead

# dependencies=[...] applique la vérification du rôle à TOUTES les routes de ce router.
router = APIRouter(prefix="/admin", tags=["admin"], dependencies=[Depends(require_admin)])


@router.get("/users", response_model=list[UserRead])
def list_users(
    limit: int = Query(50, ge=1, le=100),
    offset: int = Query(0, ge=0),
    db: Session = Depends(get_db),
) -> list[User]:
    return users_repo.list_users(db, limit, offset)


@router.patch("/users/{user_id}/status", response_model=UserRead)
def update_user_status(
    user_id: uuid.UUID,
    payload: UserStatusUpdate,
    request: Request,
    db: Session = Depends(get_db),
    admin: User = Depends(require_admin),
) -> User:
    return service.set_user_status(db, admin, user_id, payload.is_active, client_ip(request))
