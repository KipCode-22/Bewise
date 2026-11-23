import uuid
from decimal import Decimal

from fastapi import APIRouter, Depends, Header, Query, Response
from sqlalchemy.orm import Session

from app.core.clock import utcnow
from app.db.session import get_db
from app.modules.auth.dependencies import get_current_user
from app.modules.dashboard.calculations import month_bounds
from app.modules.debts import service
from app.modules.debts.models import DebtDirection
from app.modules.debts.schemas import (
    DebtCreate,
    DebtDetail,
    DebtRead,
    DebtsSummary,
    DebtUpdate,
    PaymentCreate,
    ScheduleReplace,
    StrategyComparison,
)
from app.modules.users.models import User

router = APIRouter(prefix="/debts", tags=["debts"])


@router.get("", response_model=list[DebtRead])
def list_debts(
    direction: DebtDirection | None = None,
    include_settled: bool = True,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> list[DebtRead]:
    return service.list_debts(db, user, direction, include_settled)


@router.post("", response_model=DebtDetail, status_code=201)
def create_debt(
    payload: DebtCreate,
    response: Response,
    # En-tête optionnel "Idempotency-Key" : réessayer après une coupure réseau ne crée pas la dette deux fois.
    idempotency_key: str | None = Header(default=None, max_length=64),
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> DebtDetail:
    debt, created = service.create(db, user, payload, idempotency_key)
    if not created:
        response.status_code = 200
    return debt


# Routes fixes AVANT « /{debt_id} » : sinon « summary » serait lu comme un identifiant.
@router.get("/summary", response_model=DebtsSummary)
def read_summary(user: User = Depends(get_current_user), db: Session = Depends(get_db)) -> DebtsSummary:
    today = utcnow().date()
    return service.summary(db, user.id, as_of=today, month=month_bounds(today.year, today.month))


@router.get("/strategy", response_model=StrategyComparison)
def read_strategy(
    # Somme que l'utilisateur peut consacrer chaque mois à ses dettes (facultatif) : active la simulation.
    monthly_budget: Decimal | None = Query(default=None, gt=0, max_digits=16, decimal_places=2),
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> StrategyComparison:
    return service.strategy(db, user, monthly_budget)


@router.get("/{debt_id}", response_model=DebtDetail)
def read_debt(debt_id: uuid.UUID, user: User = Depends(get_current_user), db: Session = Depends(get_db)) -> DebtDetail:
    return service.get_debt(db, user, debt_id)


@router.patch("/{debt_id}", response_model=DebtDetail)
def update_debt(
    debt_id: uuid.UUID,
    payload: DebtUpdate,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> DebtDetail:
    return service.update(db, user, debt_id, payload)


@router.put("/{debt_id}/schedule", response_model=DebtDetail)
def replace_schedule(
    debt_id: uuid.UUID,
    payload: ScheduleReplace,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> DebtDetail:
    return service.replace_schedule(db, user, debt_id, payload)


@router.delete("/{debt_id}", status_code=204)
def delete_debt(debt_id: uuid.UUID, user: User = Depends(get_current_user), db: Session = Depends(get_db)) -> None:
    service.delete(db, user, debt_id)


@router.post("/{debt_id}/payments", response_model=DebtDetail, status_code=201)
def add_payment(
    debt_id: uuid.UUID,
    payload: PaymentCreate,
    response: Response,
    idempotency_key: str | None = Header(default=None, max_length=64),
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> DebtDetail:
    debt, created = service.add_payment(db, user, debt_id, payload, idempotency_key)
    if not created:
        response.status_code = 200  # déjà enregistré : même résultat
    return debt


@router.delete("/{debt_id}/payments/{payment_id}", response_model=DebtDetail)
def delete_payment(
    debt_id: uuid.UUID,
    payment_id: uuid.UUID,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> DebtDetail:
    return service.delete_payment(db, user, debt_id, payment_id)
