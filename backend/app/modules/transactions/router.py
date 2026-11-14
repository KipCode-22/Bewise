import uuid
from datetime import date

from fastapi import APIRouter, Depends, Header, Query, Response
from sqlalchemy.orm import Session

from app.db.session import get_db
from app.modules.auth.dependencies import get_current_user
from app.modules.transactions import service
from app.modules.transactions.models import Transaction, TransactionStatus, TransactionType
from app.modules.transactions.repository import TransactionFilters
from app.modules.transactions.schemas import (
    BalanceRead,
    SummaryRead,
    TransactionCreate,
    TransactionPage,
    TransactionRead,
    TransactionUpdate,
)
from app.modules.users.models import User

router = APIRouter(prefix="/transactions", tags=["transactions"])


@router.post("", response_model=TransactionRead, status_code=201)
def create_transaction(
    payload: TransactionCreate,
    response: Response,
    # En-tête optionnel "Idempotency-Key" : le mobile l'envoie pour pouvoir réessayer sans créer de doublon.
    idempotency_key: str | None = Header(default=None, max_length=64),
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> Transaction:
    transaction, created = service.create(db, user, payload, idempotency_key)
    if not created:
        response.status_code = 200  # la requête avait déjà été traitée : on renvoie le même résultat
    return transaction


@router.get("", response_model=TransactionPage)
def list_transactions(
    type_: TransactionType | None = Query(default=None, alias="type"),
    status_: TransactionStatus | None = Query(default=None, alias="status"),
    category_id: uuid.UUID | None = None,
    date_from: date | None = None,
    date_to: date | None = None,
    q: str | None = Query(default=None, max_length=100),
    limit: int = Query(default=50, ge=1, le=100),
    offset: int = Query(default=0, ge=0),
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> TransactionPage:
    filters = TransactionFilters(
        type=type_,
        status=status_,
        category_id=category_id,
        date_from=date_from,
        date_to=date_to,
        q=q,
    )
    items, total = service.list_transactions(db, user, filters, limit, offset)
    return TransactionPage(items=items, total=total, limit=limit, offset=offset)


# Routes fixes AVANT "/{transaction_id}" : sinon "summary" serait pris pour un identifiant.
@router.get("/summary", response_model=SummaryRead)
def read_summary(
    date_from: date | None = None,
    date_to: date | None = None,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> SummaryRead:
    return service.summary(db, user, date_from, date_to)


@router.get("/balance", response_model=BalanceRead)
def read_balance(user: User = Depends(get_current_user), db: Session = Depends(get_db)) -> BalanceRead:
    return service.balance(db, user)


@router.get("/{transaction_id}", response_model=TransactionRead)
def read_transaction(
    transaction_id: uuid.UUID, user: User = Depends(get_current_user), db: Session = Depends(get_db)
) -> Transaction:
    return service.get(db, user, transaction_id)


@router.patch("/{transaction_id}", response_model=TransactionRead)
def update_transaction(
    transaction_id: uuid.UUID,
    payload: TransactionUpdate,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> Transaction:
    return service.update(db, user, transaction_id, payload)


@router.delete("/{transaction_id}", status_code=204)
def delete_transaction(
    transaction_id: uuid.UUID, user: User = Depends(get_current_user), db: Session = Depends(get_db)
) -> None:
    service.delete(db, user, transaction_id)
