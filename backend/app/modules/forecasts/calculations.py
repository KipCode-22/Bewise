"""Prévisions (cahier §5.4) : statistiques simples et explicables, fonctions pures sans base de données.

Principes :
- Les dépenses COURANTES (celles qui ne viennent pas d'une charge récurrente) sont estimées à partir de leur moyenne
  par jour sur les 90 derniers jours (ou l'historique réel s'il est plus court). Les charges récurrentes et les échéances
  de dettes ne sont PAS estimées : leurs dates et montants futurs sont déjà connus, on les place à leur date.
- Une prévision n'est jamais un chiffre unique : elle a une fourchette basse / haute, tirée de l'écart habituel d'une
  semaine à l'autre, et un niveau d'incertitude.
- Moins de 30 jours d'historique : aucun chiffre (cahier §5.4 : « éviter de produire une prédiction présentée comme
  fiable »).
"""
from dataclasses import dataclass
from datetime import date, timedelta
from decimal import ROUND_CEILING, ROUND_FLOOR, ROUND_HALF_UP, Decimal

ZERO = Decimal("0")
UNIT = Decimal("1")

WINDOW_DAYS = 90  # fenêtre d'observation
MIN_HISTORY_DAYS = 30  # en dessous : pas de prévision chiffrée
SHORT_HISTORY_DAYS = 60  # en dessous : incertitude forte quoi qu'il arrive
CURVE_DAYS = 30  # le solde est prévu jour par jour sur 30 jours

# Incertitude selon la régularité des dépenses (coefficient de variation des semaines : écart / moyenne).
LOW = "LOW"
MEDIUM = "MEDIUM"
HIGH = "HIGH"
CV_LOW = Decimal("0.3")
CV_MEDIUM = Decimal("0.6")
FALLBACK_SPREAD = Decimal("0.5")  # moins de 2 semaines observées : fourchette de ±50 %

# Catégories en hausse : +25 % au moins sur les 30 derniers jours par rapport aux 60 précédents, et une part
# significative (5 % au moins des dépenses courantes récentes) pour ne pas signaler des miettes.
RISE_RATIO = Decimal("1.25")
RISE_MIN_SHARE = Decimal("0.05")
RECENT_DAYS = 30

# Risque de solde négatif sur la courbe.
RISK_NONE = "NONE"
RISK_POSSIBLE = "POSSIBLE"  # seulement dans la fourchette basse
RISK_LIKELY = "LIKELY"  # dans l'estimation centrale


def round_unit(value: Decimal) -> Decimal:
    return value.quantize(UNIT, rounding=ROUND_HALF_UP)


def floor_unit(value: Decimal) -> Decimal:
    return value.quantize(UNIT, rounding=ROUND_FLOOR)


def ceil_unit(value: Decimal) -> Decimal:
    return value.quantize(UNIT, rounding=ROUND_CEILING)


# ---------------------------------------------------------------------------------------------------------
# Rythme des dépenses courantes
# ---------------------------------------------------------------------------------------------------------
@dataclass(frozen=True)
class SpendingPace:
    history_days: int
    window_days: int
    daily_average: Decimal  # dépense courante moyenne par jour
    weekly_totals: tuple[Decimal, ...]  # semaines complètes observées, de la plus ancienne à la plus récente
    weekly_stdev: Decimal  # écart habituel d'une semaine à l'autre
    variability: Decimal  # écart / moyenne des semaines (0 = parfaitement régulier)
    uncertainty: str | None  # LOW | MEDIUM | HIGH, None sans historique suffisant

    @property
    def sufficient(self) -> bool:
        return self.history_days >= MIN_HISTORY_DAYS


def history_days(as_of: date, first_expense: date | None) -> int:
    return (as_of - first_expense).days + 1 if first_expense is not None else 0


def _stdev(values: list[Decimal]) -> Decimal:
    """Écart type « échantillon » (n − 1). 0 avec moins de 2 valeurs."""
    if len(values) < 2:
        return ZERO
    mean = sum(values, ZERO) / len(values)
    variance = sum(((v - mean) ** 2 for v in values), ZERO) / (len(values) - 1)
    return variance.sqrt()


def spending_pace(*, as_of: date, first_expense: date | None, daily: dict[date, Decimal]) -> SpendingPace:
    """Rythme des dépenses courantes à partir des montants par jour (jours sans dépense = 0)."""
    history = history_days(as_of, first_expense)
    window = min(WINDOW_DAYS, max(history, 1))
    days = [as_of - timedelta(days=offset) for offset in range(window)]
    total = sum((daily.get(day, ZERO) for day in days), ZERO)
    average = total / window

    # Semaines complètes, en remontant depuis aujourd'hui.
    weeks: list[Decimal] = []
    for index in range(window // 7):
        start = as_of - timedelta(days=7 * index + 6)
        weeks.append(sum((daily.get(start + timedelta(days=i), ZERO) for i in range(7)), ZERO))
    weeks.reverse()
    stdev = _stdev(weeks)
    mean_week = sum(weeks, ZERO) / len(weeks) if weeks else ZERO
    variability = (stdev / mean_week) if mean_week > 0 else ZERO

    if history < MIN_HISTORY_DAYS:
        uncertainty = None
    elif history < SHORT_HISTORY_DAYS or len(weeks) < 2 or variability >= CV_MEDIUM:
        uncertainty = HIGH
    elif variability >= CV_LOW:
        uncertainty = MEDIUM
    else:
        uncertainty = LOW
    return SpendingPace(history, window, average, tuple(weeks), stdev, variability, uncertainty)


@dataclass(frozen=True)
class Range:
    low: Decimal
    mid: Decimal
    high: Decimal


def variable_range(pace: SpendingPace, days: int) -> Range:
    """Dépenses courantes attendues sur `days` jours, avec fourchette.

    centre = moyenne par jour × jours ; écart = écart habituel d'une semaine × √(jours / 7) (les écarts d'une semaine
    à l'autre se compensent en partie sur une longue période, d'où la racine carrée).
    """
    if days <= 0:
        return Range(ZERO, ZERO, ZERO)
    mid = pace.daily_average * days
    if len(pace.weekly_totals) >= 2:
        spread = pace.weekly_stdev * (Decimal(days) / Decimal(7)).sqrt()
    else:
        spread = mid * FALLBACK_SPREAD
    return Range(floor_unit(max(mid - spread, ZERO)), round_unit(mid), ceil_unit(mid + spread))


# ---------------------------------------------------------------------------------------------------------
# Dépenses d'une période (semaine, fin du mois)
# ---------------------------------------------------------------------------------------------------------
@dataclass(frozen=True)
class PeriodForecast:
    date_from: date
    date_to: date
    already_spent: Decimal  # déjà dépensé sur la période (0 pour une période qui commence demain)
    variable: Range  # dépenses courantes estimées pour les jours restants
    scheduled: Decimal  # charges récurrentes et échéances de dettes prévues (retards compris)

    @property
    def total(self) -> Range:
        base = self.already_spent + self.scheduled
        # Une estimation s'affiche à l'unité, comme ses composantes (le déjà-dépensé réel peut avoir des centimes).
        return Range(
            floor_unit(base + self.variable.low), round_unit(base + self.variable.mid), ceil_unit(base + self.variable.high)
        )


# ---------------------------------------------------------------------------------------------------------
# Courbe du solde
# ---------------------------------------------------------------------------------------------------------
@dataclass(frozen=True)
class Flow:
    """Mouvement daté connu à l'avance. Négatif : sortie (charge, échéance de dette). Positif : entrée possible."""

    day: date
    amount: Decimal


@dataclass(frozen=True)
class CurvePoint:
    day: date
    low: Decimal
    mid: Decimal
    high: Decimal
    with_expected: Decimal  # si les revenus attendus et les remboursements qu'on vous doit arrivent


@dataclass(frozen=True)
class BalanceCurve:
    start: Decimal
    points: tuple[CurvePoint, ...]
    lowest_day: date
    lowest: Decimal
    risk: str  # NONE | POSSIBLE | LIKELY
    risk_day: date | None


def place_overdue(day: date, as_of: date) -> date:
    """Un mouvement en retard (daté avant aujourd'hui) est placé demain : il reste à régler."""
    return max(day, as_of + timedelta(days=1))


def balance_curve(
    *,
    as_of: date,
    balance: Decimal,
    pace: SpendingPace,
    outflows: list[Flow],
    expected_inflows: list[Flow],
    days: int = CURVE_DAYS,
) -> BalanceCurve:
    """Solde prévu jour par jour : solde actuel − dépenses courantes estimées − charges et échéances à leur date.

    La courbe principale reste prudente : AUCUN revenu attendu n'y est ajouté (cahier §11). Une seconde valeur,
    `with_expected`, montre ce que deviendrait le solde si les revenus attendus et l'argent qu'on vous doit arrivaient.
    """
    points: list[CurvePoint] = []
    scheduled = ZERO
    expected = ZERO
    for offset in range(1, days + 1):
        day = as_of + timedelta(days=offset)
        scheduled += sum((f.amount for f in outflows if place_overdue(f.day, as_of) == day), ZERO)
        expected += sum((f.amount for f in expected_inflows if place_overdue(f.day, as_of) == day), ZERO)
        spend = variable_range(pace, offset)
        base = balance + scheduled
        points.append(
            CurvePoint(
                day=day,
                low=floor_unit(base - spend.high),
                mid=round_unit(base - spend.mid),
                high=ceil_unit(base - spend.low),
                with_expected=round_unit(base - spend.mid + expected),
            )
        )
    lowest = min(points, key=lambda p: (p.mid, p.day))
    likely = next((p for p in points if p.mid < 0), None)
    possible = next((p for p in points if p.low < 0), None)
    if likely is not None:
        risk, risk_day = RISK_LIKELY, likely.day
    elif possible is not None:
        risk, risk_day = RISK_POSSIBLE, possible.day
    else:
        risk, risk_day = RISK_NONE, None
    return BalanceCurve(round_unit(balance), tuple(points), lowest.day, lowest.mid, risk, risk_day)


# ---------------------------------------------------------------------------------------------------------
# Catégories en hausse
# ---------------------------------------------------------------------------------------------------------
@dataclass(frozen=True)
class CategoryTrend:
    category_id: object
    code: str | None
    name: str | None
    recent_monthly: Decimal  # dépenses courantes des 30 derniers jours
    previous_monthly: Decimal  # moyenne mensuelle des 60 jours précédents
    change_pct: float | None  # None pour une catégorie nouvelle (rien avant)


def rising_categories(
    *,
    history: int,
    recent: dict[object, tuple[str | None, str | None, Decimal]],
    previous: dict[object, Decimal],
) -> list[CategoryTrend]:
    """Compare les 30 derniers jours (`recent`) aux 60 jours précédents (`previous`, ramenés à 30 jours).

    Il faut au moins 60 jours d'historique pour comparer deux périodes.
    """
    if history < SHORT_HISTORY_DAYS:
        return []
    previous_days = min(history - RECENT_DAYS, WINDOW_DAYS - RECENT_DAYS)
    total_recent = sum((amount for _, _, amount in recent.values()), ZERO)
    trends = []
    for category_id, (code, name, amount) in recent.items():
        if total_recent <= 0 or amount < total_recent * RISE_MIN_SHARE:
            continue
        before = previous.get(category_id, ZERO) / previous_days * RECENT_DAYS
        if before <= 0:
            trends.append(CategoryTrend(category_id, code, name, round_unit(amount), ZERO, None))
        elif amount >= before * RISE_RATIO:
            change = round(float((amount - before) / before * 100), 1)
            trends.append(CategoryTrend(category_id, code, name, round_unit(amount), round_unit(before), change))
    return sorted(trends, key=lambda t: t.recent_monthly - t.previous_monthly, reverse=True)


# ---------------------------------------------------------------------------------------------------------
# Capacité d'épargne
# ---------------------------------------------------------------------------------------------------------
@dataclass(frozen=True)
class MonthBlock:
    """Un bloc de 30 jours observé : revenus reçus, dépenses, remboursements de dettes versés."""

    income: Decimal
    expense: Decimal
    debt_paid: Decimal

    @property
    def margin(self) -> Decimal:
        return self.income - self.expense - self.debt_paid


@dataclass(frozen=True)
class SavingsCapacity:
    income: Decimal
    expense: Decimal
    debt_paid: Decimal
    monthly: Range  # ce qui reste habituellement chaque mois (peut être négatif)
    goals_monthly_effort: Decimal
    covers_goals: bool | None  # None sans objectif à échéance


def savings_capacity(blocks: list[MonthBlock], goals_monthly_effort: Decimal) -> SavingsCapacity:
    """Moyenne des blocs de 30 jours observés ; la fourchette va du plus mauvais au meilleur mois.

    Avec un seul bloc, la fourchette est ±50 % de la marge (incertitude forte).
    """
    count = len(blocks)
    income = sum((b.income for b in blocks), ZERO) / count
    expense = sum((b.expense for b in blocks), ZERO) / count
    debt_paid = sum((b.debt_paid for b in blocks), ZERO) / count
    mid = income - expense - debt_paid
    if count >= 2:
        margins = [b.margin for b in blocks]
        low, high = min(margins), max(margins)
    else:
        spread = abs(mid) * FALLBACK_SPREAD
        low, high = mid - spread, mid + spread
    monthly = Range(floor_unit(low), round_unit(mid), ceil_unit(high))
    covers = None if goals_monthly_effort <= 0 else monthly.mid >= goals_monthly_effort
    return SavingsCapacity(
        round_unit(income), round_unit(expense), round_unit(debt_paid), monthly, goals_monthly_effort, covers
    )
