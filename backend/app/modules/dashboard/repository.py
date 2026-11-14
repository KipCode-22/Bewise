"""Agrégations du tableau de bord. Tout est calculé par la base, filtré par utilisateur."""
import uuid
from dataclasses import dataclass
from datetime import date
from decimal import Decimal

from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app.modules.categories.models import Category
from app.modules.transactions.models import Transaction, TransactionStatus, TransactionType


@dataclass(frozen=True)
class CategoryTotal:
    category_id: uuid.UUID | None
    code: str | None
    name: str | None
    is_common: bool
    amount: Decimal


def expense_by_category(
    db: Session, user_id: uuid.UUID, date_from: date, date_to: date
) -> list[CategoryTotal]:
    total = func.sum(Transaction.amount)
    stmt = (
        select(Transaction.category_id, Category.code, Category.name, Category.user_id, total)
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
        .group_by(Transaction.category_id, Category.code, Category.name, Category.user_id)
        .order_by(total.desc())
    )
    return [
        CategoryTotal(
            category_id=category_id,
            code=code,
            name=name,
            is_common=owner_id is None,
            amount=Decimal(str(amount)),
        )
        for category_id, code, name, owner_id, amount in db.execute(stmt).all()
    ]


def daily_totals(
    db: Session, user_id: uuid.UUID, date_from: date, date_to: date
) -> dict[tuple[date, TransactionType], Decimal]:
    total = func.sum(Transaction.amount)
    stmt = (
        select(Transaction.occurred_on, Transaction.type, total)
        .where(
            Transaction.user_id == user_id,
            Transaction.deleted_at.is_(None),
            Transaction.status == TransactionStatus.CONFIRMED,
            Transaction.occurred_on >= date_from,
            Transaction.occurred_on <= date_to,
        )
        .group_by(Transaction.occurred_on, Transaction.type)
    )
    return {(day, type_): Decimal(str(amount)) for day, type_, amount in db.execute(stmt).all()}
