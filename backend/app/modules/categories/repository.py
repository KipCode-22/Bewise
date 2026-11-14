import uuid

from sqlalchemy import or_, select
from sqlalchemy.orm import Session

from app.modules.categories.models import Category, CategoryType


def get(db: Session, category_id: uuid.UUID) -> Category | None:
    return db.get(Category, category_id)


def list_visible(
    db: Session, user_id: uuid.UUID, type_: CategoryType | None, include_inactive: bool
) -> list[Category]:
    """Catégories communes + catégories personnelles de CET utilisateur (jamais celles des autres)."""
    stmt = select(Category).where(or_(Category.user_id.is_(None), Category.user_id == user_id))
    if type_ is not None:
        stmt = stmt.where(Category.type == type_)
    if not include_inactive:
        stmt = stmt.where(Category.is_active.is_(True))
    stmt = stmt.order_by(Category.type, Category.sort_order, Category.name)
    return list(db.scalars(stmt).all())


def list_common(db: Session) -> list[Category]:
    stmt = (
        select(Category)
        .where(Category.user_id.is_(None))
        .order_by(Category.type, Category.sort_order, Category.name)
    )
    return list(db.scalars(stmt).all())


def name_exists(
    db: Session,
    name: str,
    type_: CategoryType,
    *,
    user_id: uuid.UUID | None,
    include_common: bool,
    exclude_id: uuid.UUID | None = None,
) -> bool:
    """Un nom est-il déjà pris (sans tenir compte des majuscules) dans la portée donnée ?

    La comparaison se fait en Python (casefold) : elle gère correctement les accents,
    ce que la fonction lower() de certaines bases ne fait pas.
    """
    if user_id is None:
        scope = Category.user_id.is_(None)
    elif include_common:
        scope = or_(Category.user_id.is_(None), Category.user_id == user_id)
    else:
        scope = Category.user_id == user_id

    stmt = select(Category.id, Category.name).where(scope, Category.type == type_)
    wanted = name.casefold()
    return any(
        existing_name.casefold() == wanted and existing_id != exclude_id
        for existing_id, existing_name in db.execute(stmt).all()
    )
