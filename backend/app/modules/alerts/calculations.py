"""Règles des alertes : fonctions pures, sans base de données.

Chaque alerte porte ses « facteurs » : les chiffres exacts qui la déclenchent (cahier §10, explicabilité).
Le serveur n'envoie AUCUN texte : il envoie un type et des valeurs, et l'application compose le message dans
la langue de l'utilisateur.
"""
import uuid
from dataclasses import dataclass
from datetime import date
from decimal import Decimal

# AlertItem possède un champ nommé « date ». Dans le corps d'une classe, `date: date | None = None` affecte
# d'abord la valeur par défaut (None) puis évalue l'annotation : « date » vaut alors None et Python 3.12 lève
# « unsupported operand type(s) for |: 'NoneType' and 'NoneType' » à l'import. D'où cet alias du type.
Date = date

# --- Types ---
BUDGET_EXHAUSTED = "BUDGET_EXHAUSTED"
BUDGET_LOW = "BUDGET_LOW"
CHARGE_OVERDUE = "CHARGE_OVERDUE"
CHARGE_DUE_SOON = "CHARGE_DUE_SOON"
GOAL_OVERDUE = "GOAL_OVERDUE"
GOAL_AT_RISK = "GOAL_AT_RISK"

# --- Gravité ---
HIGH = "HIGH"
MEDIUM = "MEDIUM"
_SEVERITY_RANK = {HIGH: 0, MEDIUM: 1}

# --- Seuils (règles à valider avec le client : le cahier §14 demande de les définir précisément) ---
DUE_SOON_DAYS = 3  # une charge est « proche » jusqu'à 3 jours avant son échéance
LOW_BUDGET_RATIO = Decimal("0.5")  # budget du jour < 50 % de la dépense quotidienne moyenne
AVERAGE_WINDOW_DAYS = 30  # la dépense moyenne se mesure sur les 30 derniers jours
GOAL_RISK_DAYS = 14  # un objectif est « à risque » s'il reste 14 jours ou moins...
GOAL_RISK_PROGRESS = 50.0  # ...et que moins de 50 % de la cible est atteint

# --- Types de valeur des facteurs (pour que l'application les formate correctement) ---
MONEY = "money"
NUMBER = "number"
DATE = "date"
PERCENT = "percent"


@dataclass(frozen=True)
class Factor:
    code: str
    value: str
    kind: str


@dataclass(frozen=True)
class AlertItem:
    key: str
    type: str
    severity: str
    factors: tuple[Factor, ...]
    subject_id: uuid.UUID | None = None
    subject_name: str | None = None
    amount: Decimal | None = None
    days: int | None = None
    date: Date | None = None


@dataclass(frozen=True)
class BudgetFacts:
    balance: Decimal
    charges_due: Decimal
    reserved: Decimal
    available: Decimal
    status: str  # OK | EXHAUSTED | NO_DATE | DATE_PASSED
    per_day: Decimal | None
    days_left: int | None
    next_income_date: date | None


@dataclass(frozen=True)
class ChargeFacts:
    id: uuid.UUID
    name: str
    amount: Decimal
    next_due_date: date


@dataclass(frozen=True)
class GoalFacts:
    id: uuid.UUID
    name: str
    target: Decimal
    saved: Decimal
    remaining: Decimal
    deadline: date | None
    progress_pct: float
    state: str  # IN_PROGRESS | REACHED | OVERDUE
    days_left: int | None


def _money(code: str, value: Decimal) -> Factor:
    return Factor(code, str(value), MONEY)


def _number(code: str, value: int) -> Factor:
    return Factor(code, str(value), NUMBER)


def _date(code: str, value: date) -> Factor:
    return Factor(code, value.isoformat(), DATE)


def _percent(code: str, value: float) -> Factor:
    return Factor(code, str(value), PERCENT)


def _budget_alerts(budget: BudgetFacts, average_daily_expense: Decimal) -> list[AlertItem]:
    cycle = budget.next_income_date.isoformat() if budget.next_income_date else "none"

    # Rien à signaler pour quelqu'un qui n'a encore aucune donnée (solde, charges, objectifs : tout à zéro).
    committed = budget.balance > 0 or budget.charges_due > 0 or budget.reserved > 0
    if budget.available < 0 or (budget.available == 0 and committed):
        factors = [
            _money("balance", budget.balance),
            _money("charges_due", budget.charges_due),
            _money("reserved", budget.reserved),
            _money("available", budget.available),
        ]
        if budget.days_left is not None:
            factors.append(_number("days_left", budget.days_left))
        return [
            AlertItem(
                key=f"budget_exhausted:{cycle}",  # revient avec chaque nouveau cycle de revenu
                type=BUDGET_EXHAUSTED,
                severity=HIGH,
                factors=tuple(factors),
                amount=budget.available,
                days=budget.days_left,
            )
        ]

    tight = (
        budget.status == "OK"
        and budget.per_day is not None
        and average_daily_expense > 0
        and budget.per_day < average_daily_expense * LOW_BUDGET_RATIO
    )
    if tight:
        return [
            AlertItem(
                key=f"budget_low:{cycle}",
                type=BUDGET_LOW,
                severity=MEDIUM,
                factors=(
                    _money("per_day", budget.per_day),
                    _money("average_daily_expense", average_daily_expense.quantize(Decimal("1"))),
                    _money("available", budget.available),
                    _number("days_left", budget.days_left or 0),
                ),
                amount=budget.per_day,
                days=budget.days_left,
            )
        ]
    return []


def _charge_alerts(charges: list[ChargeFacts], as_of: date) -> list[AlertItem]:
    items: list[AlertItem] = []
    for charge in charges:
        delta = (charge.next_due_date - as_of).days
        base = {
            "subject_id": charge.id,
            "subject_name": charge.name,
            "amount": charge.amount,
            "date": charge.next_due_date,
        }
        if delta < 0:
            items.append(
                AlertItem(
                    key=f"charge_overdue:{charge.id}:{charge.next_due_date.isoformat()}",
                    type=CHARGE_OVERDUE,
                    severity=HIGH,
                    days=-delta,
                    factors=(
                        _money("amount", charge.amount),
                        _date("due_date", charge.next_due_date),
                        _number("days_overdue", -delta),
                    ),
                    **base,
                )
            )
        elif delta <= DUE_SOON_DAYS:
            items.append(
                AlertItem(
                    key=f"charge_due:{charge.id}:{charge.next_due_date.isoformat()}",
                    type=CHARGE_DUE_SOON,
                    severity=MEDIUM,
                    days=delta,
                    factors=(
                        _money("amount", charge.amount),
                        _date("due_date", charge.next_due_date),
                        _number("days_until", delta),
                    ),
                    **base,
                )
            )
    return items


def _goal_alerts(goals: list[GoalFacts]) -> list[AlertItem]:
    items: list[AlertItem] = []
    for goal in goals:
        if goal.deadline is None or goal.state == "REACHED":
            continue
        factors = (
            _money("target", goal.target),
            _money("saved", goal.saved),
            _money("remaining", goal.remaining),
            _date("deadline", goal.deadline),
            _percent("progress", goal.progress_pct),
        )
        base = {
            "subject_id": goal.id,
            "subject_name": goal.name,
            "amount": goal.remaining,
            "date": goal.deadline,
        }
        if goal.state == "OVERDUE":
            items.append(
                AlertItem(
                    key=f"goal_overdue:{goal.id}:{goal.deadline.isoformat()}",
                    type=GOAL_OVERDUE,
                    severity=HIGH,
                    days=-(goal.days_left or 0),
                    factors=factors,
                    **base,
                )
            )
        elif (
            goal.days_left is not None
            and goal.days_left <= GOAL_RISK_DAYS
            and goal.progress_pct < GOAL_RISK_PROGRESS
        ):
            items.append(
                AlertItem(
                    key=f"goal_risk:{goal.id}:{goal.deadline.isoformat()}",
                    type=GOAL_AT_RISK,
                    severity=MEDIUM,
                    days=goal.days_left,
                    factors=factors + (_number("days_left", goal.days_left),),
                    **base,
                )
            )
    return items


def compute_alerts(
    *,
    as_of: date,
    budget: BudgetFacts,
    average_daily_expense: Decimal,
    charges: list[ChargeFacts],
    goals: list[GoalFacts],
) -> list[AlertItem]:
    """Toutes les alertes actuelles, les plus graves d'abord, puis les plus proches dans le temps."""
    items = _budget_alerts(budget, average_daily_expense) + _charge_alerts(charges, as_of) + _goal_alerts(goals)
    return sorted(
        items,
        key=lambda item: (
            _SEVERITY_RANK[item.severity],
            item.date is None,
            item.date or date.max,
            item.subject_name or "",
        ),
    )
