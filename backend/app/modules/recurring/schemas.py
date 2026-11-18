import uuid
from datetime import date
from decimal import Decimal
from typing import Annotated

from pydantic import BaseModel, ConfigDict, Field, StringConstraints

from app.modules.recurring.models import ChargeFrequency
from app.modules.transactions.schemas import Amount, CategoryBrief, TransactionRead

ChargeName = Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=60)]
ChargeDescription = Annotated[str, StringConstraints(strip_whitespace=True, max_length=255)]


class ChargeRead(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    name: str
    amount: Decimal
    frequency: ChargeFrequency
    next_due_date: date
    category: CategoryBrief | None
    description: str | None
    is_active: bool


class ChargeCreate(BaseModel):
    model_config = ConfigDict(extra="forbid")

    name: ChargeName
    amount: Amount
    frequency: ChargeFrequency
    next_due_date: date
    category_id: uuid.UUID
    description: ChargeDescription | None = None


class ChargeUpdate(BaseModel):
    """Modification partielle. Un champ non envoyé ne change pas ; `description: null` l'efface."""

    model_config = ConfigDict(extra="forbid")

    name: ChargeName | None = None
    amount: Amount | None = None
    frequency: ChargeFrequency | None = None
    next_due_date: date | None = None
    category_id: uuid.UUID | None = None
    description: ChargeDescription | None = None
    is_active: bool | None = None


class OccurrenceRequest(BaseModel):
    """Désigne l'échéance traitée : le serveur refuse si ce n'est plus la prochaine (double appui, réseau)."""

    model_config = ConfigDict(extra="forbid")

    occurrence_date: date


class PayRequest(OccurrenceRequest):
    amount: Amount | None = Field(default=None, description="Montant réellement payé (par défaut : celui de la charge)")
    paid_on: date | None = Field(default=None, description="Date du paiement (par défaut : aujourd'hui)")


class PayResult(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    charge: ChargeRead
    transaction: TransactionRead
