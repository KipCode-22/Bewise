from datetime import date

from fastapi import APIRouter, Depends
from sqlalchemy.orm import Session

from app.db.session import get_db
from app.modules.analysis import service
from app.modules.analysis.schemas import AnalysisRead
from app.modules.auth.dependencies import get_current_user
from app.modules.users.models import User

router = APIRouter(prefix="/analysis", tags=["analysis"])


@router.get("", response_model=AnalysisRead)
def read_analysis(
    as_of: date | None = None,  # date locale du téléphone (un jour de tolérance)
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> AnalysisRead:
    return service.get_analysis(db, user, as_of)
