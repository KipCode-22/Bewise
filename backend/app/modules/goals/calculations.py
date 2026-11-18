"""Calculs des objectifs d'épargne : fonctions pures, sans base de données."""
from dataclasses import dataclass
from datetime import date
from decimal import ROUND_CEILING, Decimal
from math import ceil

REACHED = "REACHED"  # la somme mise de côté a atteint la cible
OVERDUE = "OVERDUE"  # l'échéance est passée et la cible n'est pas atteinte
IN_PROGRESS = "IN_PROGRESS"


@dataclass(frozen=True)
class GoalProgress:
    state: str
    remaining: Decimal
    progress_pct: float
    days_left: int | None
    weekly_effort: Decimal | None
    monthly_effort: Decimal | None


def _ceil_units(value: Decimal) -> Decimal:
    """Un effort d'épargne s'arrondit à l'unité SUPÉRIEURE : arrondir vers le bas ferait rater la cible."""
    return value.quantize(Decimal("1"), rounding=ROUND_CEILING)


def compute_progress(*, target: Decimal, saved: Decimal, deadline: date | None, as_of: date) -> GoalProgress:
    """Progression et effort d'épargne INDICATIF (hebdomadaire et mensuel) pour atteindre la cible à temps.

    effort = montant restant / nombre de semaines (ou de mois de 30 jours) jusqu'à l'échéance, au moins 1.
    """
    remaining = max(target - saved, Decimal("0"))
    progress = round(min(float(saved / target * 100), 100.0), 1) if target > 0 and saved > 0 else 0.0
    days_left = (deadline - as_of).days if deadline is not None else None

    if remaining == 0:
        return GoalProgress(REACHED, remaining, 100.0, days_left, None, None)
    if deadline is None:
        return GoalProgress(IN_PROGRESS, remaining, progress, None, None, None)
    if days_left is not None and days_left < 0:
        return GoalProgress(OVERDUE, remaining, progress, days_left, None, None)

    weeks = max(ceil(days_left / 7), 1)
    months = max(ceil(days_left / 30), 1)
    return GoalProgress(
        IN_PROGRESS,
        remaining,
        progress,
        days_left,
        _ceil_units(remaining / weeks),
        _ceil_units(remaining / months),
    )
