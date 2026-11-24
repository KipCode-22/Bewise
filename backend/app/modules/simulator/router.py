from datetime import date

from fastapi import APIRouter, Depends
from sqlalchemy.orm import Session

from app.db.session import get_db
from app.modules.auth.dependencies import get_current_user
from app.modules.simulator import service
from app.modules.simulator.schemas import (
    PurchaseRequest,
    SavingsRead,
    SavingsRequest,
    SimulationRead,
)
from app.modules.users.models import User

router = APIRouter(prefix="/simulator", tags=["simulator"])


# POST car la demande a un corps (achat, options) ; rien n'est enregistré : c'est un calcul à la demande.
@router.post("/purchase", response_model=SimulationRead)
def simulate_purchase(
    payload: PurchaseRequest,
    as_of: date | None = None,  # date locale du téléphone (un jour de tolérance)
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> SimulationRead:
    return service.simulate_purchase(db, user, payload, as_of)


@router.post("/savings", response_model=SavingsRead)
def simulate_savings(
    payload: SavingsRequest,
    as_of: date | None = None,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> SavingsRead:
    return service.simulate_savings(db, user, payload, as_of)
