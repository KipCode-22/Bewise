import uuid
from datetime import date
from decimal import Decimal

from pydantic import BaseModel

from app.modules.debts.schemas import DebtsSummary
from app.modules.transactions.schemas import BalanceRead


class PeriodRead(BaseModel):
    month: str  # "2026-11"
    date_from: date
    date_to: date


class MonthTotals(BaseModel):
    """Activité du mois (opérations confirmées). Le revenu attendu est une prévision, présentée à part."""

    income_confirmed: Decimal
    income_expected: Decimal
    expense: Decimal
    net: Decimal  # revenus confirmés - dépenses
    count: int


class PreviousMonth(BaseModel):
    month: str
    income_confirmed: Decimal
    expense: Decimal


class Comparison(BaseModel):
    previous: PreviousMonth
    expense_change_pct: float | None  # None si le mois précédent n'a aucune dépense
    income_change_pct: float | None


class CategoryShare(BaseModel):
    category_id: uuid.UUID | None
    code: str | None
    name: str | None
    is_common: bool
    amount: Decimal
    share_pct: float


class DailyPoint(BaseModel):
    date: date
    income: Decimal
    expense: Decimal


class BudgetAssumptions(BaseModel):
    """Ce qui a servi au calcul : l'utilisateur peut voir pourquoi on lui recommande ce montant."""

    balance: Decimal
    charges_due: Decimal
    charges_until: date  # les charges sont comptées jusqu'à cette date (exclue) : prochain revenu, ou 30 jours
    reserved: Decimal
    # Échéances de DETTES à verser avant `charges_until` (retards compris). Les créances ne sont jamais comptées.
    debts_due: Decimal = Decimal("0")
    charges_included: bool
    reserved_included: bool  # somme mise de côté pour les objectifs actifs : déjà retranchée de `available`
    debts_included: bool = True
    # La date du prochain revenu vient du jour de paie du profil (la date saisie était passée ou absente).
    next_income_from_payday: bool = False


class BudgetRead(BaseModel):
    """Estimation indicative, distincte des opérations réellement enregistrées."""

    status: str  # OK | EXHAUSTED | NO_DATE | DATE_PASSED
    available: Decimal
    per_day: Decimal | None
    days_left: int | None
    next_income_date: date | None
    assumptions: BudgetAssumptions


class DashboardRead(BaseModel):
    currency: str
    period: PeriodRead
    balance: BalanceRead
    month: MonthTotals
    comparison: Comparison
    expense_by_category: list[CategoryShare]
    daily: list[DailyPoint]
    budget: BudgetRead
    debts: DebtsSummary  # à rembourser / à recevoir (le « à recevoir » n'est jamais compté comme disponible)
