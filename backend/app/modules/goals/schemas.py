import uuid
from datetime import date, datetime
from decimal import Decimal
from typing import Annotated

from pydantic import BaseModel, ConfigDict, StringConstraints

from app.modules.goals.models import ContributionKind, GoalPriority, GoalStatus
from app.modules.transactions.schemas import Amount

GoalName = Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=60)]
GoalText = Annotated[str, StringConstraints(strip_whitespace=True, max_length=255)]


class ContributionRead(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    kind: ContributionKind
    amount: Decimal
    contributed_on: date
    note: str | None
    created_at: datetime


class GoalRead(BaseModel):
    id: uuid.UUID
    name: str
    target_amount: Decimal
    deadline: date | None
    priority: GoalPriority
    status: GoalStatus
    description: str | None
    saved_amount: Decimal
    remaining_amount: Decimal
    progress_pct: float
    state: str  # IN_PROGRESS | REACHED | OVERDUE
    days_left: int | None
    # Efforts INDICATIFS : un plan à suivre n'est jamais imposé (cahier §5.6).
    weekly_effort: Decimal | None
    monthly_effort: Decimal | None


class GoalDetail(GoalRead):
    contributions: list[ContributionRead]


class GoalCreate(BaseModel):
    model_config = ConfigDict(extra="forbid")

    name: GoalName
    target_amount: Amount
    deadline: date | None = None
    priority: GoalPriority = GoalPriority.MEDIUM
    description: GoalText | None = None


class GoalUpdate(BaseModel):
    """Modification partielle. `deadline: null` ou `description: null` effacent la valeur."""

    model_config = ConfigDict(extra="forbid")

    name: GoalName | None = None
    target_amount: Amount | None = None
    deadline: date | None = None
    priority: GoalPriority | None = None
    status: GoalStatus | None = None
    description: GoalText | None = None


class ContributionCreate(BaseModel):
    model_config = ConfigDict(extra="forbid")

    kind: ContributionKind = ContributionKind.ADD
    amount: Amount
    contributed_on: date | None = None
    note: GoalText | None = None
