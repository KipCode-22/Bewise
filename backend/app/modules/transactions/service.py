"""Règles métier des revenus et dépenses.

Rappel des règles du cahier des charges appliquées ici :
- une opération n'appartient qu'à un seul utilisateur ;
- un revenu attendu n'est pas un revenu reçu (il ne compte pas dans le solde) ;
- une suppression ou une correction recalcule les totaux (ils sont calculés à la demande, jamais stockés).
"""
import uuid
from datetime import date, timedelta
from decimal import Decimal

from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app.core.clock import utcnow
from app.core.config import settings
from app.core.exceptions import AppError
from app.modules.categories import repository as categories_repo
from app.modules.debts import repository as debts_repo
from app.modules.profiles import repository as profiles_repo
from app.modules.transactions import repository
from app.modules.transactions.models import (
    PaymentMethod,
    Transaction,
    TransactionStatus,
    TransactionType,
)
from app.modules.transactions.repository import TransactionFilters
from app.modules.transactions.schemas import (
    BalanceRead,
    SummaryRead,
    TransactionCreate,
    TransactionUpdate,
)
from app.modules.users.models import User

NOT_FOUND = "Opération introuvable."
CATEGORY_REQUIRED = "Une dépense doit avoir une catégorie."
INVALID_CATEGORY = "Catégorie invalide pour cette opération."
SOURCE_INCOME_ONLY = "La source ne s'applique qu'aux revenus."
PAYMENT_EXPENSE_ONLY = "Le moyen de paiement ne s'applique qu'aux dépenses."
EXPECTED_INCOME_ONLY = "Seul un revenu peut être « attendu »."
FUTURE_CONFIRMED = "Une opération confirmée ne peut pas être datée dans le futur."
INVALID_PERIOD = "La date de début doit précéder la date de fin."
ALREADY_DELETED = "Cette opération a déjà été supprimée."


def _clean(value: str | None) -> str | None:
    """Texte vide ou fait d'espaces -> pas de valeur."""
    return value or None


def _validate_final_state(
    db: Session,
    user_id: uuid.UUID,
    *,
    type_: TransactionType,
    status: TransactionStatus,
    occurred_on: date,
    category_id: uuid.UUID | None,
    source: str | None,
    payment_method: PaymentMethod | None,
    check_category: bool,
) -> None:
    """Valide l'état FINAL de l'opération (valeurs envoyées + valeurs déjà enregistrées)."""
    if type_ == TransactionType.EXPENSE:
        if category_id is None:
            raise AppError(422, CATEGORY_REQUIRED)
        if source is not None:
            raise AppError(422, SOURCE_INCOME_ONLY)
        if status == TransactionStatus.EXPECTED:
            raise AppError(422, EXPECTED_INCOME_ONLY)
    elif payment_method is not None:
        raise AppError(422, PAYMENT_EXPENSE_ONLY)

    # Tolérance d'un jour : l'utilisateur est peut-être à l'est de l'UTC.
    if status == TransactionStatus.CONFIRMED and occurred_on > utcnow().date() + timedelta(days=1):
        raise AppError(422, FUTURE_CONFIRMED)

    if category_id is not None and check_category:
        ensure_usable_category(db, user_id, category_id, type_)


def ensure_usable_category(
    db: Session, user_id: uuid.UUID, category_id: uuid.UUID, type_: TransactionType
) -> None:
    """La catégorie doit exister, être commune ou à l'utilisateur, du bon type, et active."""
    category = categories_repo.get(db, category_id)
    usable = (
        category is not None
        and (category.user_id is None or category.user_id == user_id)  # commune ou à lui
        and category.type.value == type_.value  # catégorie de dépense pour une dépense, etc.
        and category.is_active
    )
    if not usable:
        raise AppError(422, INVALID_CATEGORY)


def stage_expense(
    db: Session,
    user: User,
    *,
    amount: Decimal,
    occurred_on: date,
    category_id: uuid.UUID | None,
    description: str | None,
    recurring_charge_id: uuid.UUID | None = None,
) -> Transaction:
    """Prépare une dépense confirmée SANS valider la transaction SQL : l'appelant fait le commit.

    Sert quand une autre action doit réussir ou échouer en même temps que la dépense
    (par exemple payer une charge récurrente et avancer son échéance).
    """
    _validate_final_state(
        db,
        user.id,
        type_=TransactionType.EXPENSE,
        status=TransactionStatus.CONFIRMED,
        occurred_on=occurred_on,
        category_id=category_id,
        source=None,
        payment_method=None,
        check_category=True,
    )
    transaction = Transaction(
        user_id=user.id,
        type=TransactionType.EXPENSE,
        status=TransactionStatus.CONFIRMED,
        amount=amount,
        occurred_on=occurred_on,
        category_id=category_id,
        description=_clean(description),
        recurring_charge_id=recurring_charge_id,
    )
    db.add(transaction)
    return transaction


def create(
    db: Session, user: User, payload: TransactionCreate, idempotency_key: str | None
) -> tuple[Transaction, bool]:
    """Renvoie (opération, créée ?). Si la clé d'idempotence a déjà servi, renvoie l'opération existante."""
    key = (idempotency_key or "").strip() or None
    if key is not None:
        existing = repository.find_by_idempotency_key(db, user.id, key)
        if existing is not None:
            if existing.deleted_at is not None:
                raise AppError(409, ALREADY_DELETED)
            return existing, False

    description = _clean(payload.description)
    source = _clean(payload.source)
    _validate_final_state(
        db,
        user.id,
        type_=payload.type,
        status=payload.status,
        occurred_on=payload.occurred_on,
        category_id=payload.category_id,
        source=source,
        payment_method=payload.payment_method,
        check_category=True,
    )

    transaction = Transaction(
        user_id=user.id,
        type=payload.type,
        status=payload.status,
        amount=payload.amount,
        occurred_on=payload.occurred_on,
        category_id=payload.category_id,
        description=description,
        source=source,
        payment_method=payload.payment_method,
        idempotency_key=key,
    )
    db.add(transaction)
    try:
        db.commit()
    except IntegrityError:
        # Deux requêtes identiques arrivées en même temps : la seconde récupère la première.
        db.rollback()
        existing = repository.find_by_idempotency_key(db, user.id, key) if key else None
        if existing is None or existing.deleted_at is not None:
            raise
        return existing, False
    db.refresh(transaction)
    return transaction, True


def get(db: Session, user: User, transaction_id: uuid.UUID) -> Transaction:
    transaction = repository.get_owned(db, user.id, transaction_id)
    if transaction is None:
        raise AppError(404, NOT_FOUND)  # 404 aussi pour l'opération d'un autre : on ne révèle rien
    return transaction


def update(
    db: Session, user: User, transaction_id: uuid.UUID, payload: TransactionUpdate
) -> Transaction:
    transaction = get(db, user, transaction_id)
    data = payload.model_dump(exclude_unset=True)

    # Ces champs ne peuvent pas être vidés ; les autres (catégorie, description...) le peuvent avec null.
    for field in ("amount", "occurred_on", "status"):
        if field in data and data[field] is None:
            raise AppError(422, f"Le champ « {field} » ne peut pas être vide.")

    for field in ("description", "source"):
        if field in data:
            data[field] = _clean(data[field])

    final = {
        "category_id": data.get("category_id", transaction.category_id),
        "source": data.get("source", transaction.source),
        "payment_method": data.get("payment_method", transaction.payment_method),
        "status": data.get("status", transaction.status),
        "occurred_on": data.get("occurred_on", transaction.occurred_on),
    }
    _validate_final_state(
        db,
        user.id,
        type_=transaction.type,
        check_category="category_id" in data,  # une ancienne catégorie désactivée reste acceptée
        **final,
    )

    for key, value in data.items():
        setattr(transaction, key, value)
    db.commit()
    db.refresh(transaction)
    return transaction


def delete(db: Session, user: User, transaction_id: uuid.UUID) -> None:
    transaction = get(db, user, transaction_id)
    transaction.deleted_at = utcnow()  # suppression logique
    db.commit()


def list_transactions(
    db: Session, user: User, filters: TransactionFilters, limit: int, offset: int
) -> tuple[list[Transaction], int]:
    if filters.date_from and filters.date_to and filters.date_from > filters.date_to:
        raise AppError(422, INVALID_PERIOD)
    q = (filters.q or "").strip() or None
    filters = TransactionFilters(
        type=filters.type,
        status=filters.status,
        category_id=filters.category_id,
        date_from=filters.date_from,
        date_to=filters.date_to,
        q=q,
    )
    return repository.search(db, user.id, filters, limit, offset)


def summary(db: Session, user: User, date_from: date | None, date_to: date | None) -> SummaryRead:
    if date_from and date_to and date_from > date_to:
        raise AppError(422, INVALID_PERIOD)
    totals = repository.aggregate(db, user.id, date_from, date_to)
    return SummaryRead(
        date_from=date_from,
        date_to=date_to,
        income_confirmed=totals.income_confirmed,
        income_expected=totals.income_expected,
        expense=totals.expense,
        net=totals.income_confirmed - totals.expense,
        count=totals.count,
    )


def balance(db: Session, user: User) -> BalanceRead:
    """Solde calculé = solde de départ + revenus CONFIRMÉS - dépenses + flux net des dettes et créances.

    Règle : seules comptent les opérations datées du jour du solde de départ ou après
    (le solde déclaré est celui du début de cette journée). Les revenus attendus sont
    renvoyés à part et ne sont jamais ajoutés au solde : pas de double comptage.
    """
    profile = profiles_repo.get_by_user_id(db, user.id)
    currency = profile.currency if profile else settings.default_currency
    opening = (
        profile.opening_balance
        if profile and profile.opening_balance is not None
        else Decimal("0")
    )
    since = profile.opening_balance_date if profile else None

    totals = repository.aggregate(db, user.id, since, None)
    debt_flow = debts_repo.balance_flow(db, user.id, since)
    return BalanceRead(
        currency=currency,
        opening_balance=opening,
        opening_balance_date=since,
        income_confirmed=totals.income_confirmed,
        expense=totals.expense,
        debt_flow=debt_flow,
        balance=opening + totals.income_confirmed - totals.expense + debt_flow,
        income_expected=totals.income_expected,
    )
