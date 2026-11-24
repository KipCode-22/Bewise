import uuid
from datetime import date
from decimal import Decimal

from pydantic import BaseModel


class IncomeMonthRead(BaseModel):
    date_from: date
    date_to: date
    total: Decimal
    entries: int


class EssentialItemRead(BaseModel):
    kind: str  # CHARGE | DEBT | SPENDING
    label: str
    code: str | None
    monthly: Decimal
    covered: bool


class ReserveRead(BaseModel):
    target: Decimal
    months: int
    current: Decimal
    surplus_last_month: Decimal
    suggested_monthly: Decimal
    goal_id: uuid.UUID | None  # objectif « réserve de sécurité » existant, s'il y en a un


class GoalProposalRead(BaseModel):
    goal_id: uuid.UUID
    name: str
    current_deadline: date | None
    current_monthly: Decimal | None
    proposed_deadline: date
    proposed_monthly: Decimal


class GoalPlanRead(BaseModel):
    capacity: Decimal
    required: Decimal
    fits: bool
    proposals: list[GoalProposalRead]  # appliquées seulement si l'utilisateur les accepte


class HypothesisRead(BaseModel):
    code: str
    value: str | None = None
    kind: str | None = None


class IncomeInsightsRead(BaseModel):
    """Revenus irréguliers (cahier §5.5) et plan d'épargne compatible (cahier §5.6)."""

    currency: str
    as_of: date
    # Réponses du profil (cahier §3.2)
    situation: str | None
    income_frequency: str | None
    usual_income: Decimal | None
    payday: int | None
    income_sources: list[str]
    # Observé
    sufficient_history: bool
    reference_from_declared: bool  # pas assez d'historique : le revenu habituel déclaré sert de référence
    months: list[IncomeMonthRead]
    average: Decimal | None
    reference: Decimal | None  # revenu de référence prudent, par mois
    lowest: Decimal | None
    highest: Decimal | None
    regularity: str | None  # STABLE | VARIABLE | VERY_VARIABLE
    variability_pct: float | None
    entries_per_month: Decimal | None
    low_income_period: bool
    essentials: list[EssentialItemRead]
    essential_monthly: Decimal
    reference_daily_budget: Decimal | None  # ce qui reste par jour avec le revenu prudent, après l'essentiel
    reserve: ReserveRead | None
    goal_plan: GoalPlanRead | None
    hypotheses: list[HypothesisRead]
