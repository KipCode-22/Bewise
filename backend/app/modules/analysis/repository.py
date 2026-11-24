"""Lectures de l'analyse. Filtrées par utilisateur, sans les opérations supprimées."""
import uuid
from datetime import date

from sqlalchemy import select
from sqlalchemy.orm import Session

from app.modules.analysis.calculations import Expense
from app.modules.categories.models import Category
from app.modules.transactions.models import Transaction, TransactionStatus, TransactionType


def expenses(db: Session, user_id: uuid.UUID, date_from: date, date_to: date) -> list[Expense]:
    """Dépenses confirmées de la période, avec leur catégorie."""
    stmt = (
        select(
            Transaction.occurred_on,
            Transaction.amount,
            Transaction.category_id,
            Category.code,
            Category.name,
            Transaction.description,
            Transaction.recurring_charge_id,
        )
        .select_from(Transaction)
        .outerjoin(Category, Transaction.category_id == Category.id)
        .where(
            Transaction.user_id == user_id,
            Transaction.deleted_at.is_(None),
            Transaction.type == TransactionType.EXPENSE,
            Transaction.status == TransactionStatus.CONFIRMED,
            Transaction.occurred_on >= date_from,
            Transaction.occurred_on <= date_to,
        )
        .order_by(Transaction.occurred_on)
    )
    return [
        Expense(day, amount, category_id, code, name, description, charge_id is not None)
        for day, amount, category_id, code, name, description, charge_id in db.execute(stmt).all()
    ]
