"""Requêtes SQL des dettes et créances. Toutes sont filtrées par utilisateur et ignorent les suppressions."""
import uuid
from datetime import date
from decimal import Decimal

from sqlalchemy import and_, case, func, select
from sqlalchemy.orm import Session

from app.modules.debts.models import Debt, DebtDirection, DebtPayment


def _dec(value: object) -> Decimal:
    return Decimal(str(value)) if value is not None else Decimal("0")


def list_for_user(db: Session, user_id: uuid.UUID, direction: DebtDirection | None = None) -> list[Debt]:
    stmt = select(Debt).where(Debt.user_id == user_id, Debt.deleted_at.is_(None))
    if direction is not None:
        stmt = stmt.where(Debt.direction == direction)
    stmt = stmt.order_by(Debt.due_date.is_(None), Debt.due_date, Debt.created_at)
    return list(db.scalars(stmt).all())


def get(db: Session, user_id: uuid.UUID, debt_id: uuid.UUID, *, lock: bool = False) -> Debt | None:
    stmt = select(Debt).where(Debt.id == debt_id, Debt.user_id == user_id, Debt.deleted_at.is_(None))
    if lock:
        stmt = stmt.with_for_update()  # sérialise les remboursements simultanés sur une même dette
    return db.scalar(stmt)


def find_by_key(db: Session, user_id: uuid.UUID, key: str) -> Debt | None:
    return db.scalar(select(Debt).where(Debt.user_id == user_id, Debt.idempotency_key == key))


def find_payment_by_key(db: Session, user_id: uuid.UUID, key: str) -> DebtPayment | None:
    return db.scalar(select(DebtPayment).where(DebtPayment.user_id == user_id, DebtPayment.idempotency_key == key))


def get_payment(db: Session, user_id: uuid.UUID, debt_id: uuid.UUID, payment_id: uuid.UUID) -> DebtPayment | None:
    return db.scalar(
        select(DebtPayment).where(
            DebtPayment.id == payment_id,
            DebtPayment.debt_id == debt_id,
            DebtPayment.user_id == user_id,
            DebtPayment.deleted_at.is_(None),
        )
    )


def balance_flow(db: Session, user_id: uuid.UUID, since: date | None) -> Decimal:
    """Effet net des dettes et créances sur le solde, depuis la date du solde de départ (incluse).

    + argent emprunté (reçu)          - argent prêté (sorti)
    - remboursements versés (dettes)  + remboursements reçus (créances)

    Comme pour les opérations, ce qui est daté AVANT le solde de départ y est déjà inclus : un emprunt en cours
    déclaré à l'inscription ne gonfle donc pas le solde ; seuls ses remboursements futurs le font baisser.
    """
    owed = Debt.direction == DebtDirection.OWED

    principal_stmt = select(
        func.coalesce(func.sum(case((owed, Debt.principal), else_=-Debt.principal)), 0)
    ).where(Debt.user_id == user_id, Debt.deleted_at.is_(None))
    if since is not None:
        principal_stmt = principal_stmt.where(Debt.borrowed_on >= since)

    paid = DebtPayment.capital + DebtPayment.interest
    payments_stmt = (
        select(func.coalesce(func.sum(case((owed, -paid), else_=paid)), 0))
        .select_from(DebtPayment)
        .join(Debt, and_(DebtPayment.debt_id == Debt.id))
        .where(Debt.user_id == user_id, Debt.deleted_at.is_(None), DebtPayment.deleted_at.is_(None))
    )
    if since is not None:
        payments_stmt = payments_stmt.where(DebtPayment.paid_on >= since)

    return _dec(db.scalar(principal_stmt)) + _dec(db.scalar(payments_stmt))
