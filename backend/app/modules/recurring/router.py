import uuid

from fastapi import APIRouter, Depends
from sqlalchemy.orm import Session

from app.db.session import get_db
from app.modules.auth.dependencies import get_current_user
from app.modules.recurring import service
from app.modules.recurring.models import RecurringCharge
from app.modules.recurring.schemas import (
    ChargeCreate,
    ChargeRead,
    ChargeUpdate,
    OccurrenceRequest,
    PayRequest,
    PayResult,
)
from app.modules.users.models import User

router = APIRouter(prefix="/recurring-charges", tags=["recurring-charges"])


@router.get("", response_model=list[ChargeRead])
def list_charges(
    include_inactive: bool = False, user: User = Depends(get_current_user), db: Session = Depends(get_db)
) -> list[RecurringCharge]:
    return service.list_charges(db, user, include_inactive)


@router.post("", response_model=ChargeRead, status_code=201)
def create_charge(
    payload: ChargeCreate, user: User = Depends(get_current_user), db: Session = Depends(get_db)
) -> RecurringCharge:
    return service.create(db, user, payload)


@router.get("/{charge_id}", response_model=ChargeRead)
def read_charge(
    charge_id: uuid.UUID, user: User = Depends(get_current_user), db: Session = Depends(get_db)
) -> RecurringCharge:
    return service.get_charge(db, user, charge_id)


@router.patch("/{charge_id}", response_model=ChargeRead)
def update_charge(
    charge_id: uuid.UUID,
    payload: ChargeUpdate,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> RecurringCharge:
    return service.update(db, user, charge_id, payload)


@router.delete("/{charge_id}", status_code=204)
def delete_charge(
    charge_id: uuid.UUID, user: User = Depends(get_current_user), db: Session = Depends(get_db)
) -> None:
    service.delete(db, user, charge_id)


@router.post("/{charge_id}/pay", response_model=PayResult)
def pay_charge(
    charge_id: uuid.UUID,
    payload: PayRequest,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> PayResult:
    charge, transaction = service.pay(db, user, charge_id, payload)
    return PayResult(charge=charge, transaction=transaction)


@router.post("/{charge_id}/skip", response_model=ChargeRead)
def skip_charge(
    charge_id: uuid.UUID,
    payload: OccurrenceRequest,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> RecurringCharge:
    return service.skip(db, user, charge_id, payload)
