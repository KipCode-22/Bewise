from datetime import date

from fastapi import APIRouter, Depends
from sqlalchemy.orm import Session

from app.db.session import get_db
from app.modules.auth.dependencies import get_current_user
from app.modules.income import service
from app.modules.income.schemas import IncomeInsightsRead
from app.modules.users.models import User

router = APIRouter(prefix="/income", tags=["income"])


@router.get("/insights", response_model=IncomeInsightsRead)
def read_insights(
    as_of: date | None = None,  # date locale du téléphone (un jour de tolérance)
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> IncomeInsightsRead:
    return service.get_insights(db, user, as_of)
