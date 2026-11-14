import uuid

from fastapi import APIRouter, Depends, Query
from sqlalchemy.orm import Session

from app.db.session import get_db
from app.modules.auth.dependencies import get_current_user
from app.modules.categories import service
from app.modules.categories.models import Category, CategoryType
from app.modules.categories.schemas import CategoryCreate, CategoryRead, CategoryUpdate
from app.modules.users.models import User

router = APIRouter(prefix="/categories", tags=["categories"])


@router.get("", response_model=list[CategoryRead])
def list_categories(
    type_: CategoryType | None = Query(default=None, alias="type"),
    include_inactive: bool = False,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> list[Category]:
    return service.list_for_user(db, user, type_, include_inactive)


@router.post("", response_model=CategoryRead, status_code=201)
def create_category(
    payload: CategoryCreate, user: User = Depends(get_current_user), db: Session = Depends(get_db)
) -> Category:
    return service.create_personal(db, user, payload)


@router.patch("/{category_id}", response_model=CategoryRead)
def update_category(
    category_id: uuid.UUID,
    payload: CategoryUpdate,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> Category:
    return service.update_personal(db, user, category_id, payload)
