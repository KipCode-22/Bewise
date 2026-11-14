from datetime import date
from decimal import Decimal

from app.modules.dashboard import calculations as calc


def _budget(balance="100000", next_income=None, as_of=date(2026, 11, 13), charges="0", reserved="0"):
    return calc.compute_budget(
        balance=Decimal(balance),
        charges_due=Decimal(charges),
        reserved=Decimal(reserved),
        next_income_date=next_income,
        as_of=as_of,
    )


def test_month_bounds_handle_leap_years_and_december() -> None:
    assert calc.month_bounds(2024, 2) == (date(2024, 2, 1), date(2024, 2, 29))
    assert calc.month_bounds(2026, 2) == (date(2026, 2, 1), date(2026, 2, 28))
    assert calc.month_bounds(2026, 12) == (date(2026, 12, 1), date(2026, 12, 31))


def test_previous_month_wraps_around_january() -> None:
    assert calc.previous_month(2026, 1) == (2025, 12)
    assert calc.previous_month(2026, 11) == (2026, 10)


def test_change_pct() -> None:
    assert calc.change_pct(Decimal("3000"), Decimal("2000")) == 50.0
    assert calc.change_pct(Decimal("1000"), Decimal("2000")) == -50.0
    assert calc.change_pct(Decimal("1000"), Decimal("0")) is None  # pas de base de comparaison


def test_share_pct_is_zero_without_total() -> None:
    assert calc.share_pct(Decimal("4000"), Decimal("5000")) == 80.0
    assert calc.share_pct(Decimal("0"), Decimal("0")) == 0.0


def test_budget_splits_available_money_over_remaining_days() -> None:
    result = _budget(balance="100000", next_income=date(2026, 11, 23))  # 10 jours
    assert result.status == calc.OK
    assert result.days_left == 10
    assert result.per_day == Decimal("10000")


def test_budget_rounds_down_to_stay_prudent() -> None:
    result = _budget(balance="100000", next_income=date(2026, 11, 16))  # 3 jours
    assert result.per_day == Decimal("33333")  # 33 333,33 arrondi à l'unité inférieure


def test_budget_subtracts_charges_and_reserved_money() -> None:
    result = _budget(balance="100000", charges="30000", reserved="10000", next_income=date(2026, 11, 23))
    assert result.available == Decimal("60000")
    assert result.per_day == Decimal("6000")


def test_budget_income_today_counts_as_one_day() -> None:
    result = _budget(balance="5000", next_income=date(2026, 11, 13))
    assert result.days_left == 1
    assert result.per_day == Decimal("5000")


def test_budget_is_exhausted_when_nothing_is_left() -> None:
    result = _budget(balance="-1000", next_income=date(2026, 11, 23))
    assert result.status == calc.EXHAUSTED
    assert result.per_day == Decimal("0")


def test_budget_without_known_or_with_past_income_date() -> None:
    assert _budget(next_income=None).status == calc.NO_DATE
    assert _budget(next_income=None).per_day is None
    assert _budget(next_income=date(2026, 11, 1)).status == calc.DATE_PASSED
