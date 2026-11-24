"""Lectures des prévisions. Toutes filtrées par utilisateur et sans les opérations supprimées."""
import uuid
from datetime import date
from decimal import Decimal

from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app.modules.categories.models import Category
from app.modules.debts.models import Debt, DebtDirection, DebtPayment
from app.modules.transactions.models import Transaction, TransactionStatus, TransactionType


def _dec(value: object) -> Decimal:
    return Decimal(str(value)) if value is not None else Decimal("0")


def _variable_expenses(user_id: uuid.UUID):
    """Dépenses COURANTES : confirmées et sans lien avec une charge récurrente (celles-ci sont prévues à leur date)."""
    return (
        Transaction.user_id == user_id,
        Transaction.deleted_at.is_(None),
        Transaction.type == TransactionType.EXPENSE,
        Transaction.status == TransactionStatus.CONFIRMED,
        Transaction.recurring_charge_id.is_(None),
    )


def daily_variable(db: Session, user_id: uuid.UUID, date_from: date, date_to: date) -> dict[date, Decimal]:
    stmt = (
        select(Transaction.occurred_on, func.sum(Transaction.amount))
        .where(*_variable_expenses(user_id), Transaction.occurred_on >= date_from, Transaction.occurred_on <= date_to)
        .group_by(Transaction.occurred_on)
    )
    return {day: _dec(amount) for day, amount in db.execute(stmt).all()}


def variable_by_category(
    db: Session, user_id: uuid.UUID, date_from: date, date_to: date
) -> dict[object, tuple[str | None, str | None, Decimal]]:
    """{catégorie: (code, nom, montant)} des dépenses courantes sur la période."""
    stmt = (
        select(Transaction.category_id, Category.code, Category.name, func.sum(Transaction.amount))
        .select_from(Transaction)
        .outerjoin(Category, Transaction.category_id == Category.id)
        .where(*_variable_expenses(user_id), Transaction.occurred_on >= date_from, Transaction.occurred_on <= date_to)
        .group_by(Transaction.category_id, Category.code, Category.name)
    )
    return {cid: (code, name, _dec(amount)) for cid, code, name, amount in db.execute(stmt).all()}


def owed_payments(db: Session, user_id: uuid.UUID, date_from: date, date_to: date) -> Decimal:
    """Remboursements de DETTES versés (capital + intérêts) sur la période."""
    stmt = (
        select(func.coalesce(func.sum(DebtPayment.capital + DebtPayment.interest), 0))
        .select_from(DebtPayment)
        .join(Debt, DebtPayment.debt_id == Debt.id)
        .where(
            Debt.user_id == user_id,
            Debt.deleted_at.is_(None),
            Debt.direction == DebtDirection.OWED,
            DebtPayment.deleted_at.is_(None),
            DebtPayment.paid_on >= date_from,
            DebtPayment.paid_on <= date_to,
        )
    )
    return _dec(db.scalar(stmt))


def expected_incomes(db: Session, user_id: uuid.UUID, date_to: date) -> list[tuple[date, Decimal]]:
    """Revenus ATTENDUS (pas encore reçus) datés jusqu'à `date_to`, y compris ceux dont la date est passée."""
    stmt = select(Transaction.occurred_on, Transaction.amount).where(
        Transaction.user_id == user_id,
        Transaction.deleted_at.is_(None),
        Transaction.type == TransactionType.INCOME,
        Transaction.status == TransactionStatus.EXPECTED,
        Transaction.occurred_on <= date_to,
    )
    return [(day, _dec(amount)) for day, amount in db.execute(stmt).all()]
