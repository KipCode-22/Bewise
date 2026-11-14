"""Gestion des catégories COMMUNES par l'administrateur (cahier des charges §7)."""
import uuid

from fastapi import APIRouter, Depends, Request
from sqlalchemy.orm import Session

from app.core.http import client_ip
from app.db.session import get_db
from app.modules.auth.dependencies import require_admin
from app.modules.categories import service
from app.modules.categories.models import Category
from app.modules.categories.schemas import CategoryCreate, CategoryRead, CategoryUpdate
from app.modules.users.models import User

router = APIRouter(
    prefix="/admin/categories", tags=["admin"], dependencies=[Depends(require_admin)]
)


@router.get("", response_model=list[CategoryRead])
def list_common_categories(db: Session = Depends(get_db)) -> list[Category]:
    return service.list_common(db)  # y compris les catégories désactivées


@router.post("", response_model=CategoryRead, status_code=201)
def create_common_category(
    payload: CategoryCreate,
    request: Request,
    admin: User = Depends(require_admin),
    db: Session = Depends(get_db),
) -> Category:
    return service.create_common(db, admin, payload, client_ip(request))


@router.patch("/{category_id}", response_model=CategoryRead)
def update_common_category(
    category_id: uuid.UUID,
    payload: CategoryUpdate,
    request: Request,
    admin: User = Depends(require_admin),
    db: Session = Depends(get_db),
) -> Category:
    return service.update_common(db, admin, category_id, payload, client_ip(request))
