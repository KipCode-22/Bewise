import uuid
from datetime import date, datetime
from decimal import Decimal
from typing import Annotated

from pydantic import BaseModel, ConfigDict, Field, StringConstraints

from app.modules.transactions.models import PaymentMethod, TransactionStatus, TransactionType

Description = Annotated[str, StringConstraints(strip_whitespace=True, max_length=255)]
Source = Annotated[str, StringConstraints(strip_whitespace=True, max_length=100)]
# gt=0 : un montant est toujours positif ; c'est le TYPE (revenu/dépense) qui donne le sens.
Amount = Annotated[Decimal, Field(gt=0, max_digits=16, decimal_places=2)]


class CategoryBrief(BaseModel):
    """Résumé de la catégorie, pour afficher une opération sans second appel."""

    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    code: str | None
    name: str
    is_common: bool


class TransactionRead(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    type: TransactionType
    status: TransactionStatus
    amount: Decimal
    occurred_on: date
    category: CategoryBrief | None
    description: str | None
    source: str | None
    payment_method: PaymentMethod | None
    recurring_charge_id: uuid.UUID | None = None
    created_at: datetime
    updated_at: datetime


class TransactionCreate(BaseModel):
    model_config = ConfigDict(extra="forbid")

    type: TransactionType
    amount: Amount
    occurred_on: date
    category_id: uuid.UUID | None = None
    description: Description | None = None
    source: Source | None = None
    payment_method: PaymentMethod | None = None
    status: TransactionStatus = TransactionStatus.CONFIRMED


class TransactionUpdate(BaseModel):
    """Modification partielle. Le type (revenu/dépense) n'est pas modifiable : le champ est refusé."""

    model_config = ConfigDict(extra="forbid")

    amount: Amount | None = None
    occurred_on: date | None = None
    category_id: uuid.UUID | None = None
    description: Description | None = None
    source: Source | None = None
    payment_method: PaymentMethod | None = None
    status: TransactionStatus | None = None


class TransactionPage(BaseModel):
    items: list[TransactionRead]
    total: int  # nombre total d'opérations correspondant aux filtres (toutes pages confondues)
    limit: int
    offset: int


class SummaryRead(BaseModel):
    date_from: date | None
    date_to: date | None
    income_confirmed: Decimal
    income_expected: Decimal
    expense: Decimal
    net: Decimal  # revenus confirmés - dépenses
    count: int


class BalanceRead(BaseModel):
    currency: str
    opening_balance: Decimal
    opening_balance_date: date | None
    income_confirmed: Decimal
    expense: Decimal
    # Effet net des dettes et créances : + emprunté - prêté - remboursements versés + remboursements reçus.
    # Ni un revenu ni une dépense : il n'apparaît pas dans les totaux du mois ni dans les catégories.
    debt_flow: Decimal = Decimal("0")
    balance: Decimal  # solde de départ + revenus confirmés - dépenses + flux des dettes
    income_expected: Decimal  # revenus attendus : affichés à part, JAMAIS comptés dans le solde
