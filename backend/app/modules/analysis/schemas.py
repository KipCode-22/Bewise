import uuid
from datetime import date
from decimal import Decimal

from pydantic import BaseModel


class CategorySpendRead(BaseModel):
    category_id: uuid.UUID | None
    code: str | None
    name: str | None
    amount: Decimal
    share_pct: float
    monthly: Decimal
    essential: bool


class AveragesRead(BaseModel):
    daily: Decimal
    weekly: Decimal
    monthly: Decimal


class MonthBlockRead(BaseModel):
    date_from: date
    date_to: date
    income: Decimal
    expense: Decimal


class RecurringPatternRead(BaseModel):
    """Dépense qui revient, pas encore déclarée comme charge récurrente."""

    label: str
    category_id: uuid.UUID | None
    code: str | None
    name: str | None
    typical_amount: Decimal
    frequency: str  # WEEKLY | MONTHLY
    count: int
    monthly_cost: Decimal
    last_date: date


class SmallPurchasesRead(BaseModel):
    category_id: uuid.UUID | None
    code: str | None
    name: str | None
    threshold: Decimal
    per_month: Decimal
    monthly_total: Decimal
    typical_amount: Decimal


class UnusualExpenseRead(BaseModel):
    day: date
    amount: Decimal
    category_id: uuid.UUID | None
    code: str | None
    name: str | None
    description: str | None
    usual_amount: Decimal
    times: float


class TrendRead(BaseModel):
    category_id: uuid.UUID | None
    code: str | None
    name: str | None
    recent_monthly: Decimal
    previous_monthly: Decimal
    change_pct: float | None


class SavingOpportunityRead(BaseModel):
    category_id: uuid.UUID | None
    code: str | None
    name: str | None
    monthly: Decimal
    reduction_pct: int
    estimated_saving: Decimal


class HypothesisRead(BaseModel):
    code: str
    value: str | None = None
    kind: str | None = None


class AnalysisRead(BaseModel):
    """Constats sur les habitudes (cahier §5.3) : compréhensibles, concrets, non culpabilisants."""

    currency: str
    as_of: date
    sufficient_history: bool
    history_days: int
    window_days: int
    total_spent: Decimal | None
    averages: AveragesRead | None
    top_categories: list[CategorySpendRead]
    evolution: list[MonthBlockRead]
    expense_change_pct: float | None  # dernier bloc de 30 jours contre le précédent
    rising_categories: list[TrendRead]
    recurring_patterns: list[RecurringPatternRead]
    small_purchases: list[SmallPurchasesRead]
    unusual_expenses: list[UnusualExpenseRead]
    saving_opportunities: list[SavingOpportunityRead]
    hypotheses: list[HypothesisRead]
