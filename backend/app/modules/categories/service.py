import uuid

from sqlalchemy.orm import Session

from app.core.exceptions import AppError
from app.modules.audit import service as audit
from app.modules.categories import repository
from app.modules.categories.models import Category, CategoryType
from app.modules.categories.schemas import CategoryCreate, CategoryUpdate
from app.modules.users.models import User

COMMON_ONLY = "Les catégories communes sont gérées par l'administrateur."
NAME_TAKEN = "Une catégorie portant ce nom existe déjà."
NOT_FOUND = "Catégorie introuvable."
PERSONAL_SORT_ORDER = 1000  # les catégories personnelles s'affichent après les communes


def _apply_update(db: Session, category: Category, payload: CategoryUpdate) -> dict:
    """Applique les champs envoyés et renvoie seulement ceux qui ont réellement changé."""
    data = payload.model_dump(exclude_unset=True)
    for key, value in data.items():
        if value is None:
            raise AppError(422, f"Le champ « {key} » ne peut pas être vide.")

    new_name = data.get("name")
    if new_name is not None and new_name.casefold() != category.name.casefold():
        taken = repository.name_exists(
            db,
            new_name,
            category.type,
            user_id=category.user_id,
            include_common=category.user_id is not None,
            exclude_id=category.id,
        )
        if taken:
            raise AppError(409, NAME_TAKEN)

    changes: dict = {}
    for key, value in data.items():
        if getattr(category, key) != value:
            changes[key] = value
            setattr(category, key, value)
    return changes


# ---------- côté utilisateur ----------


def list_for_user(
    db: Session, user: User, type_: CategoryType | None, include_inactive: bool
) -> list[Category]:
    return repository.list_visible(db, user.id, type_, include_inactive)


def create_personal(db: Session, user: User, payload: CategoryCreate) -> Category:
    # Le nom ne doit pas doublonner une catégorie commune ni une des siennes (même type).
    if repository.name_exists(db, payload.name, payload.type, user_id=user.id, include_common=True):
        raise AppError(409, NAME_TAKEN)
    category = Category(
        user_id=user.id,
        name=payload.name,
        type=payload.type,
        is_active=True,
        sort_order=PERSONAL_SORT_ORDER,
    )
    db.add(category)
    db.commit()
    return category


def update_personal(db: Session, user: User, category_id: uuid.UUID, payload: CategoryUpdate) -> Category:
    category = repository.get(db, category_id)
    # 404 (et non 403) pour la catégorie d'un autre : on ne révèle pas qu'elle existe.
    if category is None or (category.user_id is not None and category.user_id != user.id):
        raise AppError(404, NOT_FOUND)
    if category.user_id is None:
        raise AppError(403, COMMON_ONLY)
    _apply_update(db, category, payload)
    db.commit()
    return category


# ---------- côté administrateur ----------


def list_common(db: Session) -> list[Category]:
    return repository.list_common(db)


def create_common(db: Session, admin: User, payload: CategoryCreate, ip: str | None) -> Category:
    if repository.name_exists(db, payload.name, payload.type, user_id=None, include_common=False):
        raise AppError(409, NAME_TAKEN)
    category = Category(
        user_id=None,
        name=payload.name,
        type=payload.type,
        is_active=True,
        sort_order=PERSONAL_SORT_ORDER,
    )
    db.add(category)
    db.flush()  # génère l'identifiant pour le journal d'audit
    audit.record(
        db,
        audit.ADMIN_CATEGORY_CREATED,
        actor_id=admin.id,
        details={"category_id": str(category.id), "name": category.name, "type": payload.type.value},
        ip=ip,
    )
    db.commit()
    return category


def update_common(
    db: Session, admin: User, category_id: uuid.UUID, payload: CategoryUpdate, ip: str | None
) -> Category:
    category = repository.get(db, category_id)
    # Un admin ne peut pas modifier les catégories personnelles des utilisateurs.
    if category is None or category.user_id is not None:
        raise AppError(404, NOT_FOUND)
    changes = _apply_update(db, category, payload)
    if changes:
        audit.record(
            db,
            audit.ADMIN_CATEGORY_UPDATED,
            actor_id=admin.id,
            details={"category_id": str(category.id), "changes": changes},
            ip=ip,
        )
    db.commit()
    return category
