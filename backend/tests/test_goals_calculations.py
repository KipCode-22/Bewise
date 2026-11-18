from datetime import date
from decimal import Decimal

from app.modules.goals import calculations as calc

AS_OF = date(2026, 11, 16)


def _progress(target="100000", saved="0", deadline=None):
    return calc.compute_progress(
        target=Decimal(target), saved=Decimal(saved), deadline=deadline, as_of=AS_OF
    )


def test_effort_is_spread_over_the_remaining_weeks_and_months() -> None:
    result = _progress("120000", deadline=date(2027, 1, 15))  # 60 jours
    assert result.days_left == 60
    assert result.weekly_effort == Decimal("13334")  # 120 000 / 9 semaines, arrondi à l'unité SUPÉRIEURE
    assert result.monthly_effort == Decimal("60000")  # 120 000 / 2 mois


def test_effort_rounds_up_so_the_target_is_not_missed() -> None:
    result = _progress("100000", deadline=date(2026, 11, 30))  # 14 jours : 2 semaines, 1 mois
    assert result.weekly_effort == Decimal("50000")
    assert result.monthly_effort == Decimal("100000")
    result = _progress("100001", deadline=date(2026, 11, 30))
    assert result.weekly_effort == Decimal("50001")  # 50 000,5 arrondi vers le haut


def test_deadline_today_counts_as_a_single_period() -> None:
    result = _progress("100000", saved="20000", deadline=AS_OF)
    assert result.weekly_effort == Decimal("80000")
    assert result.monthly_effort == Decimal("80000")


def test_without_deadline_there_is_no_effort() -> None:
    result = _progress("100000", saved="30000")
    assert result.state == calc.IN_PROGRESS
    assert result.progress_pct == 30.0
    assert result.weekly_effort is None and result.monthly_effort is None


def test_reached_goal_has_nothing_left_to_save() -> None:
    result = _progress("100000", saved="100000", deadline=date(2027, 1, 1))
    assert result.state == calc.REACHED
    assert result.remaining == 0
    assert result.weekly_effort is None


def test_progress_is_capped_at_100_percent() -> None:
    result = _progress("100000", saved="150000")
    assert result.progress_pct == 100.0
    assert result.state == calc.REACHED


def test_missed_deadline_is_flagged_without_a_misleading_effort() -> None:
    result = _progress("100000", saved="20000", deadline=date(2026, 11, 1))
    assert result.state == calc.OVERDUE
    assert result.remaining == Decimal("80000")
    assert result.monthly_effort is None
