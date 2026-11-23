import uuid
from datetime import date, datetime
from decimal import Decimal
from typing import Annotated, Literal

from pydantic import BaseModel, ConfigDict, Field, StringConstraints

from app.modules.debts.models import CounterpartyType, DebtDirection, RepaymentMode
from app.modules.transactions.schemas import Amount

Counterparty = Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=60)]
DebtText = Annotated[str, StringConstraints(strip_whitespace=True, max_length=255)]
# Taux annuel simple, en % : 0 à 300 (certains prêts informels dépassent 100 % par an).
Rate = Annotated[Decimal, Field(ge=0, le=300, max_digits=7, decimal_places=3)]
NonNegativeAmount = Annotated[Decimal, Field(ge=0, max_digits=16, decimal_places=2)]


# ---------- Échéancier ----------
class InstallmentInput(BaseModel):
    """Une échéance saisie à la main."""

    model_config = ConfigDict(extra="forbid")

    due_date: date
    amount: Amount


class GenerateSchedule(BaseModel):
    """Échéances égales générées par le serveur."""

    model_config = ConfigDict(extra="forbid")

    count: int = Field(ge=1, le=360)
    frequency: Literal["WEEKLY", "MONTHLY"] = "MONTHLY"
    first_due_date: date
    # Montant annoncé par le prêteur. Absent : capital + intérêts simples, répartis en parts égales.
    installment_amount: Amount | None = None


class ScheduleInput(BaseModel):
    """Exactement l'un des deux : `installments` (à la main) ou `generate` (parts égales)."""

    model_config = ConfigDict(extra="forbid")

    installments: list[InstallmentInput] | None = Field(default=None, max_length=360)
    generate: GenerateSchedule | None = None


class ScheduleReplace(BaseModel):
    """Changer de mode de remboursement ou d'échéancier."""

    model_config = ConfigDict(extra="forbid")

    repayment_mode: RepaymentMode
    due_date: date | None = None  # en une fois / souple
    schedule: ScheduleInput | None = None  # échéancier


# ---------- Dette ----------
class DebtCreate(BaseModel):
    model_config = ConfigDict(extra="forbid")

    direction: DebtDirection
    counterparty: Counterparty
    counterparty_type: CounterpartyType = CounterpartyType.INDIVIDUAL
    principal: Amount
    borrowed_on: date
    repayment_mode: RepaymentMode = RepaymentMode.LUMP_SUM
    due_date: date | None = None
    interest_rate_pct: Rate | None = None
    # Emprunt déjà en cours : capital remboursé avant de commencer le suivi (ne touche pas le solde).
    repaid_before_tracking: NonNegativeAmount = Decimal("0")
    schedule: ScheduleInput | None = None
    note: DebtText | None = None


class DebtUpdate(BaseModel):
    """Modification partielle. `interest_rate_pct: null`, `note: null` ou `due_date: null` effacent la valeur.

    Le sens (dette/créance) ne change pas ; le mode et l'échéancier se changent par PUT /debts/{id}/schedule.
    """

    model_config = ConfigDict(extra="forbid")

    counterparty: Counterparty | None = None
    counterparty_type: CounterpartyType | None = None
    principal: Amount | None = None
    borrowed_on: date | None = None
    due_date: date | None = None
    interest_rate_pct: Rate | None = None
    repaid_before_tracking: NonNegativeAmount | None = None
    note: DebtText | None = None


class InstallmentRead(BaseModel):
    seq: int
    due_date: date
    amount: Decimal
    paid: Decimal
    remaining: Decimal
    state: str  # PAID | PARTIAL | PENDING | LATE


class PaymentRead(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    capital: Decimal
    interest: Decimal
    paid_on: date
    note: str | None
    created_at: datetime


class SimilarCharge(BaseModel):
    """Charge récurrente « Remboursements » active : risque de compter deux fois la même mensualité."""

    id: uuid.UUID
    name: str
    amount: Decimal


class DebtRead(BaseModel):
    id: uuid.UUID
    direction: DebtDirection
    counterparty: str
    counterparty_type: CounterpartyType
    principal: Decimal
    borrowed_on: date
    due_date: date | None
    interest_rate_pct: Decimal | None
    repayment_mode: RepaymentMode
    repaid_before_tracking: Decimal
    note: str | None
    # --- Calculé ---
    status: str  # ACTIVE | OVERDUE | SETTLED
    remaining_capital: Decimal
    capital_paid: Decimal
    interest_paid: Decimal
    expected_interest: Decimal | None
    progress_pct: float
    overdue_amount: Decimal
    days_overdue: int | None
    next_due_date: date | None
    next_due_amount: Decimal | None
    # Le prêt (ou l'emprunt) a-t-il modifié le solde ? Non s'il est antérieur au solde de départ (déjà inclus).
    counted_in_balance: bool
    created_at: datetime


class DebtDetail(DebtRead):
    schedule: list[InstallmentRead]
    payments: list[PaymentRead]
    similar_charges: list[SimilarCharge]


class PaymentCreate(BaseModel):
    """Un remboursement : capital et intérêts séparés. Au moins l'un des deux est positif."""

    model_config = ConfigDict(extra="forbid")

    capital: NonNegativeAmount
    interest: NonNegativeAmount = Decimal("0")
    paid_on: date | None = None
    note: DebtText | None = None


# ---------- Synthèse (tableau de bord) ----------
class DebtSideSummary(BaseModel):
    count: int  # dettes (ou créances) non soldées
    remaining: Decimal  # capital restant
    overdue_count: int
    overdue_amount: Decimal
    next_due_date: date | None
    next_due_amount: Decimal | None
    interest_month: Decimal  # intérêts payés (ou reçus) pendant le mois demandé


class DebtsSummary(BaseModel):
    owed: DebtSideSummary  # à rembourser
    lent: DebtSideSummary  # à recevoir : JAMAIS compté comme argent disponible


# ---------- Stratégies ----------
class StrategyStep(BaseModel):
    debt_id: uuid.UUID
    counterparty: str
    remaining: Decimal
    interest_rate_pct: Decimal
    paid_off_month: int | None


class StrategyRead(BaseModel):
    strategy: str  # AVALANCHE | SNOWBALL
    order: list[StrategyStep]
    months: int | None
    total_interest: Decimal | None
    feasible: bool


class StrategyComparison(BaseModel):
    monthly_budget: Decimal | None
    minimum_monthly: Decimal  # somme des versements mensuels minimums des échéanciers
    avalanche: StrategyRead
    snowball: StrategyRead
    # Stratégie qui coûte le moins d'intérêts (AVALANCHE en cas d'égalité), None sans simulation.
    cheapest: str | None
    interest_saved: Decimal | None  # intérêts économisés par la moins chère par rapport à l'autre
