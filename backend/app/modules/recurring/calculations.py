"""Calcul des échéances : fonctions pures, sans base de données."""
from calendar import monthrange
from datetime import date, timedelta
from decimal import Decimal

from app.modules.recurring.models import ChargeFrequency

_MONTHS = {ChargeFrequency.MONTHLY: 1, ChargeFrequency.QUARTERLY: 3, ChargeFrequency.YEARLY: 12}
_MAX_STEPS = 2000  # garde-fou contre une boucle trop longue (données anormales)


def add_months(base: date, months: int, anchor_day: int) -> date:
    """Ajoute des mois en revenant sur le jour voulu quand le mois le permet."""
    index = base.year * 12 + (base.month - 1) + months
    year, month_zero = divmod(index, 12)
    month = month_zero + 1
    return date(year, month, min(anchor_day, monthrange(year, month)[1]))


def next_occurrence(current: date, frequency: ChargeFrequency, anchor_day: int) -> date | None:
    """Échéance suivante ; None pour une charge à échéance unique."""
    if frequency == ChargeFrequency.ONCE:
        return None
    if frequency == ChargeFrequency.WEEKLY:
        return current + timedelta(days=7)
    return add_months(current, _MONTHS[frequency], anchor_day)


def occurrences_before(
    *,
    next_due: date,
    frequency: ChargeFrequency,
    anchor_day: int,
    as_of: date,
    horizon: date,
    max_count: int = 120,
) -> list[date]:
    """Échéances restant à payer AVANT `horizon` (exclu), à partir de la prochaine échéance non traitée.

    Une échéance dépassée mais non traitée est comptée UNE seule fois (c'est une dette, pas
    plusieurs), puis on reprend aux échéances à venir.
    """
    result: list[date] = []
    overdue_counted = False
    current: date | None = next_due
    steps = 0
    while current is not None and current < horizon and len(result) < max_count and steps < _MAX_STEPS:
        steps += 1
        if current < as_of:
            if not overdue_counted:
                result.append(current)
                overdue_counted = True
        else:
            result.append(current)
        current = next_occurrence(current, frequency, anchor_day)
    return result


def total_due(charges, *, as_of: date, horizon: date) -> Decimal:
    """Somme des charges actives à payer avant `horizon`."""
    total = Decimal("0")
    for charge in charges:
        count = len(
            occurrences_before(
                next_due=charge.next_due_date,
                frequency=charge.frequency,
                anchor_day=charge.anchor_day,
                as_of=as_of,
                horizon=horizon,
            )
        )
        total += charge.amount * count
    return total
