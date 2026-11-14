from datetime import date

from fastapi import APIRouter, Depends, Query
from sqlalchemy.orm import Session

from app.db.session import get_db
from app.modules.auth.dependencies import get_current_user
from app.modules.dashboard import service
from app.modules.dashboard.schemas import DashboardRead
from app.modules.users.models import User

router = APIRouter(prefix="/dashboard", tags=["dashboard"])


@router.get("", response_model=DashboardRead)
def read_dashboard(
    month: str | None = Query(default=None, pattern=r"^\d{4}-(0[1-9]|1[0-2])$", description="AAAA-MM"),
    as_of: date | None = Query(default=None, description="Date locale de l'utilisateur (tolérance : 1 jour)"),
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> DashboardRead:
    return service.get_dashboard(db, user, month, as_of)
