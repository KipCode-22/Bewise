import uuid

from sqlalchemy import select
from sqlalchemy.orm import Session

from app.modules.recurring.models import RecurringCharge


def get(db: Session, user_id: uuid.UUID, charge_id: uuid.UUID, *, lock: bool = False) -> RecurringCharge | None:
    """Une charge de CET utilisateur, non supprimée. `lock` bloque la ligne pendant la transaction
    (deux paiements simultanés de la même échéance ne peuvent pas passer tous les deux)."""
    stmt = select(RecurringCharge).where(
        RecurringCharge.id == charge_id,
        RecurringCharge.user_id == user_id,
        RecurringCharge.deleted_at.is_(None),
    )
    if lock:
        # `of=` : le verrou ne porte que sur la charge, pas sur la catégorie jointe.
        stmt = stmt.with_for_update(of=RecurringCharge)
    return db.scalars(stmt).unique().first()


def list_for_user(db: Session, user_id: uuid.UUID, include_inactive: bool) -> list[RecurringCharge]:
    stmt = select(RecurringCharge).where(RecurringCharge.user_id == user_id, RecurringCharge.deleted_at.is_(None))
    if not include_inactive:
        stmt = stmt.where(RecurringCharge.is_active.is_(True))
    stmt = stmt.order_by(RecurringCharge.is_active.desc(), RecurringCharge.next_due_date, RecurringCharge.name)
    return list(db.scalars(stmt).unique().all())
