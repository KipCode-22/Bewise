"""Requêtes SQL sur les opérations. Toutes sont filtrées par utilisateur et ignorent les suppressions."""
import uuid
from dataclasses import dataclass
from datetime import date
from decimal import Decimal

from sqlalchemy import and_, case, func, or_, select
from sqlalchemy.orm import Session

from app.modules.categories.models import Category
from app.modules.transactions.models import Transaction, TransactionStatus, TransactionType


@dataclass(frozen=True)
class TransactionFilters:
    type: TransactionType | None = None
    status: TransactionStatus | None = None
    category_id: uuid.UUID | None = None
    date_from: date | None = None
    date_to: date | None = None
    q: str | None = None


@dataclass(frozen=True)
class Totals:
    income_confirmed: Decimal
    income_expected: Decimal
    expense: Decimal
    count: int


def _dec(value: object) -> Decimal:
    return Decimal(str(value))


def _conditions(user_id: uuid.UUID, f: TransactionFilters) -> list:
    conds = [Transaction.user_id == user_id, Transaction.deleted_at.is_(None)]
    if f.type is not None:
        conds.append(Transaction.type == f.type)
    if f.status is not None:
        conds.append(Transaction.status == f.status)
    if f.category_id is not None:
        conds.append(Transaction.category_id == f.category_id)
    if f.date_from is not None:
        conds.append(Transaction.occurred_on >= f.date_from)
    if f.date_to is not None:
        conds.append(Transaction.occurred_on <= f.date_to)
    if f.q:
        # autoescape : un "%" ou "_" saisi par l'utilisateur est cherché tel quel.
        conds.append(
            or_(
                Transaction.description.icontains(f.q, autoescape=True),
                Transaction.source.icontains(f.q, autoescape=True),
                Category.name.icontains(f.q, autoescape=True),
            )
        )
    return conds


def get_owned(db: Session, user_id: uuid.UUID, transaction_id: uuid.UUID) -> Transaction | None:
    stmt = select(Transaction).where(
        Transaction.id == transaction_id,
        Transaction.user_id == user_id,  # l'opération d'un autre utilisateur est introuvable
        Transaction.deleted_at.is_(None),
    )
    return db.scalars(stmt).first()


def find_by_idempotency_key(db: Session, user_id: uuid.UUID, key: str) -> Transaction | None:
    stmt = select(Transaction).where(
        Transaction.user_id == user_id, Transaction.idempotency_key == key
    )
    return db.scalars(stmt).first()


def search(
    db: Session, user_id: uuid.UUID, f: TransactionFilters, limit: int, offset: int
) -> tuple[list[Transaction], int]:
    conds = _conditions(user_id, f)
    join_on = Transaction.category_id == Category.id

    items_stmt = (
        select(Transaction)
        .outerjoin(Category, join_on)
        .where(*conds)
        .order_by(Transaction.occurred_on.desc(), Transaction.created_at.desc())
        .limit(limit)
        .offset(offset)
    )
    items = list(db.scalars(items_stmt).unique().all())

    count_stmt = (
        select(func.count(Transaction.id))
        .select_from(Transaction)
        .outerjoin(Category, join_on)
        .where(*conds)
    )
    total = db.scalar(count_stmt) or 0
    return items, total


def aggregate(
    db: Session, user_id: uuid.UUID, date_from: date | None, date_to: date | None
) -> Totals:
    """Totaux calculés par la base : un seul passage, sans charger les opérations en mémoire."""

    def sum_if(*conds):
        return func.coalesce(func.sum(case((and_(*conds), Transaction.amount), else_=0)), 0)

    income = Transaction.type == TransactionType.INCOME
    stmt = select(
        sum_if(income, Transaction.status == TransactionStatus.CONFIRMED),
        sum_if(income, Transaction.status == TransactionStatus.EXPECTED),
        sum_if(Transaction.type == TransactionType.EXPENSE),
        func.count(Transaction.id),
    ).where(Transaction.user_id == user_id, Transaction.deleted_at.is_(None))
    if date_from is not None:
        stmt = stmt.where(Transaction.occurred_on >= date_from)
    if date_to is not None:
        stmt = stmt.where(Transaction.occurred_on <= date_to)

    income_confirmed, income_expected, expense, count = db.execute(stmt).one()
    return Totals(_dec(income_confirmed), _dec(income_expected), _dec(expense), int(count))
