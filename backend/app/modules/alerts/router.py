from datetime import date

from fastapi import APIRouter, Depends, Query
from sqlalchemy.orm import Session

from app.db.session import get_db
from app.modules.alerts import service
from app.modules.alerts.schemas import AlertRead, DismissRequest
from app.modules.auth.dependencies import get_current_user
from app.modules.users.models import User

router = APIRouter(prefix="/alerts", tags=["alerts"])


@router.get("", response_model=list[AlertRead])
def list_alerts(
    as_of: date | None = Query(default=None, description="Date locale de l'utilisateur (tolérance : 1 jour)"),
    include_dismissed: bool = False,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> list[AlertRead]:
    return service.list_alerts(db, user, as_of, include_dismissed)


@router.post("/dismiss", status_code=204)
def dismiss_alert(
    payload: DismissRequest, user: User = Depends(get_current_user), db: Session = Depends(get_db)
) -> None:
    service.dismiss(db, user, payload.key)
