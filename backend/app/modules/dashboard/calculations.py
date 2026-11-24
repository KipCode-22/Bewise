"""Calculs du tableau de bord : fonctions pures (sans base de données), faciles à tester.

Les règles de calcul sont écrites ici, à un seul endroit, pour éviter tout double comptage (cahier §5.1).
"""
from calendar import monthrange
from dataclasses import dataclass
from datetime import date
from decimal import ROUND_FLOOR, Decimal

# États possibles du budget quotidien.
NO_DATE = "NO_DATE"  # le prochain revenu n'est pas connu : impossible de répartir par jour
DATE_PASSED = "DATE_PASSED"  # la date renseignée est déjà passée : l'information est périmée
OK = "OK"
EXHAUSTED = "EXHAUSTED"  # plus rien de disponible avant le prochain revenu

AVERAGE_WINDOW_DAYS = 30  # la dépense quotidienne moyenne se mesure sur les 30 derniers jours


def next_payday(reference: date, payday: int) -> date:
    """Prochain jour de paie à partir de `reference` (inclus). Le 31 donne le dernier jour d'un mois plus court."""
    year, month = reference.year, reference.month
    for _ in range(2):
        candidate = date(year, month, min(payday, monthrange(year, month)[1]))
        if candidate >= reference:
            return candidate
        year, month = (year + 1, 1) if month == 12 else (year, month + 1)
    return candidate


def month_bounds(year: int, month: int) -> tuple[date, date]:
    """Premier et dernier jour d'un mois (gère les années bissextiles)."""
    return date(year, month, 1), date(year, month, monthrange(year, month)[1])


def previous_month(year: int, month: int) -> tuple[int, int]:
    return (year - 1, 12) if month == 1 else (year, month - 1)


def change_pct(current: Decimal, previous: Decimal) -> float | None:
    """Variation en % par rapport à la période précédente. None si elle n'a pas de sens (base nulle)."""
    if previous == 0:
        return None
    return round(float((current - previous) / previous * 100), 1)


def share_pct(part: Decimal, total: Decimal) -> float:
    return round(float(part / total * 100), 1) if total > 0 else 0.0


@dataclass(frozen=True)
class BudgetResult:
    status: str
    available: Decimal  # ce qui peut être dépensé d'ici le prochain revenu
    per_day: Decimal | None
    days_left: int | None


def compute_budget(
    *,
    balance: Decimal,
    charges_due: Decimal,
    reserved: Decimal,
    next_income_date: date | None,
    as_of: date,
    debts_due: Decimal = Decimal("0"),
) -> BudgetResult:
    """Budget disponible et recommandation indicative de dépense par jour.

    disponible = solde calculé - charges dues avant le prochain revenu - échéances de dettes dues d'ici là
                 - sommes réservées
    par jour   = disponible / jours restants, arrondi à l'unité INFÉRIEURE (par prudence).

    Jours restants : du jour même jusqu'à la veille du prochain revenu, au minimum 1.
    Seuls des montants RÉELLEMENT reçus entrent dans le solde : un revenu attendu n'est jamais compté.
    Les créances (argent prêté) n'y entrent jamais : on ne dépense pas l'argent qu'on n'a pas encore récupéré.
    """
    available = balance - charges_due - debts_due - reserved

    if next_income_date is None:
        return BudgetResult(NO_DATE, available, None, None)
    if next_income_date < as_of:
        return BudgetResult(DATE_PASSED, available, None, None)

    days_left = max((next_income_date - as_of).days, 1)
    if available <= 0:
        return BudgetResult(EXHAUSTED, available, Decimal("0"), days_left)

    per_day = (available / days_left).quantize(Decimal("1"), rounding=ROUND_FLOOR)
    return BudgetResult(OK, available, per_day, days_left)
