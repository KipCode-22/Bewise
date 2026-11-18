import uuid

from fastapi import APIRouter, Depends, Header, Response
from sqlalchemy.orm import Session

from app.db.session import get_db
from app.modules.auth.dependencies import get_current_user
from app.modules.goals import service
from app.modules.goals.schemas import ContributionCreate, GoalCreate, GoalDetail, GoalRead, GoalUpdate
from app.modules.users.models import User

router = APIRouter(prefix="/goals", tags=["goals"])


@router.get("", response_model=list[GoalRead])
def list_goals(
    include_archived: bool = False, user: User = Depends(get_current_user), db: Session = Depends(get_db)
) -> list[GoalRead]:
    return service.list_goals(db, user, include_archived)


@router.post("", response_model=GoalDetail, status_code=201)
def create_goal(
    payload: GoalCreate, user: User = Depends(get_current_user), db: Session = Depends(get_db)
) -> GoalDetail:
    return service.create(db, user, payload)


@router.get("/{goal_id}", response_model=GoalDetail)
def read_goal(
    goal_id: uuid.UUID, user: User = Depends(get_current_user), db: Session = Depends(get_db)
) -> GoalDetail:
    return service.get_goal(db, user, goal_id)


@router.patch("/{goal_id}", response_model=GoalDetail)
def update_goal(
    goal_id: uuid.UUID,
    payload: GoalUpdate,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> GoalDetail:
    return service.update(db, user, goal_id, payload)


@router.delete("/{goal_id}", status_code=204)
def delete_goal(goal_id: uuid.UUID, user: User = Depends(get_current_user), db: Session = Depends(get_db)) -> None:
    service.delete(db, user, goal_id)


@router.post("/{goal_id}/contributions", response_model=GoalDetail, status_code=201)
def add_contribution(
    goal_id: uuid.UUID,
    payload: ContributionCreate,
    response: Response,
    # En-tête optionnel "Idempotency-Key" : permet de réessayer sans mettre la somme de côté deux fois.
    idempotency_key: str | None = Header(default=None, max_length=64),
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> GoalDetail:
    goal, created = service.add_contribution(db, user, goal_id, payload, idempotency_key)
    if not created:
        response.status_code = 200  # déjà traitée : même résultat
    return goal
