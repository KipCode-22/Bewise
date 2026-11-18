from datetime import date
from decimal import Decimal
from types import SimpleNamespace

from app.modules.recurring import calculations as calc
from app.modules.recurring.models import ChargeFrequency as F


def test_add_months_returns_to_the_wanted_day_after_a_short_month() -> None:
    assert calc.add_months(date(2026, 1, 31), 1, 31) == date(2026, 2, 28)
    assert calc.add_months(date(2026, 2, 28), 1, 31) == date(2026, 3, 31)  # revient au 31
    assert calc.add_months(date(2024, 1, 31), 1, 31) == date(2024, 2, 29)  # année bissextile


def test_add_months_crosses_the_end_of_the_year() -> None:
    assert calc.add_months(date(2026, 12, 15), 1, 15) == date(2027, 1, 15)
    assert calc.add_months(date(2026, 11, 5), 3, 5) == date(2027, 2, 5)


def test_next_occurrence_for_each_frequency() -> None:
    start = date(2026, 3, 10)
    assert calc.next_occurrence(start, F.WEEKLY, 10) == date(2026, 3, 17)
    assert calc.next_occurrence(start, F.MONTHLY, 10) == date(2026, 4, 10)
    assert calc.next_occurrence(start, F.QUARTERLY, 10) == date(2026, 6, 10)
    assert calc.next_occurrence(start, F.YEARLY, 10) == date(2027, 3, 10)
    assert calc.next_occurrence(start, F.ONCE, 10) is None


def test_yearly_charge_on_29_february_survives_non_leap_years() -> None:
    current = date(2024, 2, 29)
    seen = []
    for _ in range(4):
        current = calc.next_occurrence(current, F.YEARLY, 29)
        seen.append(current)
    assert seen == [date(2025, 2, 28), date(2026, 2, 28), date(2027, 2, 28), date(2028, 2, 29)]


def _occurrences(next_due, frequency, as_of, horizon, anchor=None):
    return calc.occurrences_before(
        next_due=next_due,
        frequency=frequency,
        anchor_day=anchor or next_due.day,
        as_of=as_of,
        horizon=horizon,
    )


def test_occurrences_before_counts_every_due_date_until_the_horizon() -> None:
    result = _occurrences(date(2026, 11, 15), F.WEEKLY, date(2026, 11, 13), date(2026, 12, 1))
    assert result == [date(2026, 11, 15), date(2026, 11, 22), date(2026, 11, 29)]


def test_the_horizon_is_excluded() -> None:
    # une charge due le jour même du prochain revenu n'est pas retranchée du budget d'avant
    assert _occurrences(date(2026, 11, 23), F.MONTHLY, date(2026, 11, 13), date(2026, 11, 23)) == []
    assert _occurrences(date(2026, 11, 22), F.MONTHLY, date(2026, 11, 13), date(2026, 11, 23)) == [date(2026, 11, 22)]


def test_an_overdue_charge_is_counted_once_not_for_every_missed_period() -> None:
    # hebdomadaire, en retard de 20 jours : 1 dette + les échéances à venir
    result = _occurrences(date(2026, 10, 24), F.WEEKLY, date(2026, 11, 13), date(2026, 11, 23))
    assert result == [date(2026, 10, 24), date(2026, 11, 14), date(2026, 11, 21)]


def test_a_one_time_charge_is_counted_once() -> None:
    assert _occurrences(date(2026, 11, 18), F.ONCE, date(2026, 11, 13), date(2026, 12, 31)) == [date(2026, 11, 18)]
    assert _occurrences(date(2027, 3, 1), F.ONCE, date(2026, 11, 13), date(2026, 12, 31)) == []


def test_total_due_adds_every_occurrence_of_every_charge() -> None:
    rent = SimpleNamespace(
        next_due_date=date(2026, 11, 20), frequency=F.MONTHLY, anchor_day=20, amount=Decimal("50000")
    )
    transport = SimpleNamespace(
        next_due_date=date(2026, 11, 14), frequency=F.WEEKLY, anchor_day=14, amount=Decimal("1000")
    )
    total = calc.total_due([rent, transport], as_of=date(2026, 11, 13), horizon=date(2026, 11, 30))
    # 50 000 (le loyer du 20) + 3 x 1 000 (transport les 14, 21 et 28 novembre)
    assert total == Decimal("53000")
