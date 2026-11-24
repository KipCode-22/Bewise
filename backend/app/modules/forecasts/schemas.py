import uuid
from datetime import date
from decimal import Decimal

from pydantic import BaseModel


class RangeRead(BaseModel):
    """Une estimation n'est jamais un chiffre unique : basse, centrale, haute."""

    low: Decimal
    mid: Decimal
    high: Decimal


class PeriodForecastRead(BaseModel):
    date_from: date
    date_to: date
    already_spent: Decimal  # déjà dépensé sur la période (opérations réelles)
    variable: RangeRead  # dépenses courantes estimées pour les jours restants
    scheduled: Decimal  # charges et échéances de dettes déjà prévues (retards compris)
    total: RangeRead


class CurvePointRead(BaseModel):
    date: date
    low: Decimal
    mid: Decimal
    high: Decimal
    with_expected: Decimal  # si les revenus attendus et l'argent qu'on vous doit arrivent


class BalanceForecastRead(BaseModel):
    start: Decimal  # solde actuel (calculé à partir des opérations)
    points: list[CurvePointRead]
    lowest_date: date
    lowest: Decimal
    risk: str  # NONE | POSSIBLE | LIKELY : risque que le solde passe sous zéro
    risk_date: date | None


class CategoryTrendRead(BaseModel):
    category_id: uuid.UUID | None
    code: str | None
    name: str | None
    recent_monthly: Decimal
    previous_monthly: Decimal
    change_pct: float | None  # None : catégorie nouvelle


class SavingsCapacityRead(BaseModel):
    income: Decimal  # revenus reçus par mois, en moyenne
    expense: Decimal
    debt_paid: Decimal
    monthly: RangeRead  # ce qui reste habituellement chaque mois (peut être négatif)
    goals_monthly_effort: Decimal  # effort mensuel conseillé par vos objectifs à échéance
    covers_goals: bool | None


class HypothesisRead(BaseModel):
    code: str
    value: str | None = None
    kind: str | None = None  # money | number | date | percent


class ForecastRead(BaseModel):
    """Prévisions indicatives : elles affichent leur période, leurs hypothèses et leur incertitude (cahier §5.4)."""

    currency: str
    as_of: date
    sufficient_history: bool
    history_days: int
    window_days: int
    uncertainty: str | None  # LOW | MEDIUM | HIGH ; None sans historique suffisant
    variability_pct: float | None
    daily_average: Decimal | None  # dépense courante moyenne par jour
    week: PeriodForecastRead | None
    month: PeriodForecastRead | None
    balance: BalanceForecastRead | None
    rising_categories: list[CategoryTrendRead]
    savings_capacity: SavingsCapacityRead | None
    hypotheses: list[HypothesisRead]
