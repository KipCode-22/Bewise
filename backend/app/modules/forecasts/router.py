from datetime import date

from fastapi import APIRouter, Depends
from sqlalchemy.orm import Session

from app.db.session import get_db
from app.modules.auth.dependencies import get_current_user
from app.modules.forecasts import service
from app.modules.forecasts.schemas import ForecastRead
from app.modules.users.models import User

router = APIRouter(prefix="/forecasts", tags=["forecasts"])


@router.get("", response_model=ForecastRead)
def read_forecast(
    as_of: date | None = None,  # date locale du téléphone (un jour de tolérance)
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> ForecastRead:
    return service.get_forecast(db, user, as_of)
