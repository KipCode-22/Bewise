import uuid
from datetime import date
from decimal import Decimal
from typing import Annotated, Literal

from pydantic import BaseModel, ConfigDict, Field, StringConstraints

from app.modules.debts.schemas import Rate
from app.modules.transactions.schemas import Amount, CategoryBrief

# Un champ s'appelle « date » (SuggestionRead) : avec `date: date | None = None`, Python affecte d'abord la valeur
# par défaut puis évalue l'annotation, où « date » vaut alors None (échec à l'import). D'où cet alias du type.
Date = date

PurchaseName = Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=60)]


# ---------- Entrées ----------
class PurchaseOptionIn(BaseModel):
    """Une façon de payer. CASH : comptant. INSTALLMENTS : `count` échéances (2 à 60), taux facultatif.
    GOAL : avec l'argent mis de côté pour l'objectif `goal_id` (le reste éventuel, comptant)."""

    model_config = ConfigDict(extra="forbid")

    kind: Literal["CASH", "INSTALLMENTS", "GOAL"] = "CASH"
    count: int | None = Field(default=None, ge=2, le=60)
    frequency: Literal["MONTHLY", "WEEKLY"] = "MONTHLY"
    interest_rate_pct: Rate | None = None
    goal_id: uuid.UUID | None = None


class PurchaseRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")

    name: PurchaseName
    amount: Amount
    purchase_date: date | None = None  # aujourd'hui par défaut
    # Achat différé : après le prochain revenu par défaut (ou dans 30 jours s'il est inconnu), modifiable.
    deferred_date: date | None = None
    category_id: uuid.UUID | None = None
    # Essentiel ou facultatif. Absent : déduit de la catégorie (alimentation, logement, santé... sont essentielles).
    essential: bool | None = None
    options: list[PurchaseOptionIn] = Field(default_factory=lambda: [PurchaseOptionIn()], min_length=1, max_length=3)


class SavingsRequest(BaseModel):
    """« Et si je réduisais de X % mes dépenses de cette catégorie ? »"""

    model_config = ConfigDict(extra="forbid")

    category_id: uuid.UUID
    reduction_pct: int = Field(ge=1, le=90)
    purchase_amount: Amount | None = None  # facultatif : en combien de mois l'économie paierait cet achat


# ---------- Sorties ----------
class FactorRead(BaseModel):
    code: str
    value: str | None = None
    kind: str | None = None  # money | number | date | percent


class BaselineRead(BaseModel):
    """Le budget du jour actuel, SANS l'achat (mêmes chiffres que l'accueil)."""

    balance: Decimal
    charges_due: Decimal
    debts_due: Decimal
    reserved: Decimal
    available: Decimal
    per_day: Decimal
    days_left: int
    projected_balance: Decimal  # solde prévu à l'horizon, sans revenu attendu


class GoalImpactRead(BaseModel):
    goal_id: uuid.UUID
    name: str
    effort_before_horizon: Decimal
    fits_before: bool
    fits_after: bool


class ScenarioRead(BaseModel):
    timing: str  # IMMEDIATE | DEFERRED
    purchase_date: date
    paid_before_horizon: Decimal
    paid_after_horizon: Decimal
    available_after: Decimal
    per_day_after: Decimal
    projected_balance: Decimal
    assessment: str  # COMFORTABLE | TIGHT | DIFFICULT | TO_PLAN | IMPOSSIBLE
    factors: list[FactorRead]
    goals: list[GoalImpactRead]
    prepare_per_day: Decimal | None
    per_day_if_preparing: Decimal | None
    first_payment_after: date | None


class OptionResultRead(BaseModel):
    kind: str
    count: int
    frequency: str
    interest_rate_pct: Decimal | None
    total_cost: Decimal
    interest: Decimal
    installment_amount: Decimal | None
    goal_id: uuid.UUID | None
    goal_name: str | None
    goal_used: Decimal
    goal_progress_after: float | None  # progression de l'objectif après l'achat
    immediate: ScenarioRead
    deferred: ScenarioRead


class SuggestionRead(BaseModel):
    """Piste à envisager. Le serveur envoie un code et des valeurs, l'application rédige le texte."""

    code: str  # DEFER | SPREAD | USE_GOAL | CREATE_GOAL
    date: Date | None = None
    count: int | None = None
    amount: Decimal | None = None
    goal_id: uuid.UUID | None = None
    goal_name: str | None = None
    weekly: Decimal | None = None
    monthly: Decimal | None = None


class SimulationRead(BaseModel):
    currency: str
    as_of: date
    horizon: date
    horizon_is_next_income: bool
    name: str
    amount: Decimal
    essential: bool
    category: CategoryBrief | None
    deferred_date: date
    baseline: BaselineRead
    average_daily_expense: Decimal
    options: list[OptionResultRead]
    suggestions: list[SuggestionRead]
    hypotheses: list[FactorRead]


class GoalMonthsRead(BaseModel):
    goal_id: uuid.UUID
    name: str
    remaining: Decimal
    months: int  # mois nécessaires si l'économie estimée est mise de côté chaque mois


class SavingsRead(BaseModel):
    currency: str
    as_of: date
    category: CategoryBrief
    essential: bool
    reduction_pct: int
    sufficient_history: bool
    history_days: int
    window_days: int
    category_spent: Decimal
    monthly_average: Decimal
    monthly_saving: Decimal
    goals: list[GoalMonthsRead]
    purchase_amount: Decimal | None
    purchase_months: int | None
    hypotheses: list[FactorRead]
