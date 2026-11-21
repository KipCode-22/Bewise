import uuid
from datetime import date
from decimal import Decimal
from typing import Annotated

from pydantic import BaseModel, ConfigDict, StringConstraints


class FactorRead(BaseModel):
    code: str
    value: str
    kind: str  # money | number | date | percent


class AlertRead(BaseModel):
    key: str
    type: str
    severity: str  # HIGH | MEDIUM
    subject_id: uuid.UUID | None
    subject_name: str | None
    amount: Decimal | None
    days: int | None
    date: date | None
    factors: list[FactorRead]  # « pourquoi cette alerte ? »
    dismissed: bool


class DismissRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")

    key: Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=120)]
