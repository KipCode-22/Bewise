"""Lectures du simulateur. Toutes filtrées par utilisateur et sans les opérations supprimées."""
import uuid
from datetime import date
from decimal import Decimal

from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app.modules.transactions.models import Transaction, TransactionStatus, TransactionType


def _expenses(user_id: uuid.UUID):
    return (
        Transaction.user_id == user_id,
        Transaction.deleted_at.is_(None),
        Transaction.type == TransactionType.EXPENSE,
        Transaction.status == TransactionStatus.CONFIRMED,
    )


def first_expense_date(db: Session, user_id: uuid.UUID) -> date | None:
    """Date de la plus ancienne dépense : mesure la longueur de l'historique disponible."""
    return db.scalar(select(func.min(Transaction.occurred_on)).where(*_expenses(user_id)))


def category_spent(db: Session, user_id: uuid.UUID, category_id: uuid.UUID, date_from: date, date_to: date) -> Decimal:
    total = db.scalar(
        select(func.coalesce(func.sum(Transaction.amount), 0)).where(
            *_expenses(user_id),
            Transaction.category_id == category_id,
            Transaction.occurred_on >= date_from,
            Transaction.occurred_on <= date_to,
        )
    )
    return Decimal(str(total))
