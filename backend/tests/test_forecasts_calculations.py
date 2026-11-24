"""Prévisions : fonctions pures, chiffres vérifiés à la main."""
from datetime import date, timedelta
from decimal import Decimal

from app.modules.forecasts import calculations as calc
from app.modules.forecasts.calculations import Flow, MonthBlock

D = Decimal
TODAY = date(2026, 11, 23)


def _days_back(n: int) -> list[date]:
    return [TODAY - timedelta(days=i) for i in range(n)]


def _steady(per_day="1000", history_start=date(2026, 8, 1)):
    daily = {day: D(per_day) for day in _days_back(90)}
    return calc.spending_pace(as_of=TODAY, first_expense=history_start, daily=daily)


def _alternating():
    """12 semaines complètes, alternativement 10 000 et 20 000 (dépensés le premier jour de chaque semaine)."""
    daily = {}
    for index in range(12):
        start = TODAY - timedelta(days=7 * index + 6)
        daily[start] = D("20000") if index % 2 == 0 else D("10000")
    return calc.spending_pace(as_of=TODAY, first_expense=date(2026, 8, 1), daily=daily)


# ---------- Rythme des dépenses ----------
def test_steady_spending_is_certain() -> None:
    pace = _steady()
    assert pace.window_days == 90  # 115 jours d'historique : fenêtre plafonnée à 90
    assert pace.daily_average == 1000
    assert pace.weekly_totals == tuple([D("7000")] * 12)
    assert pace.weekly_stdev == 0
    assert pace.uncertainty == calc.LOW
    week = calc.variable_range(pace, 7)
    assert (week.low, week.mid, week.high) == (D("7000"), D("7000"), D("7000"))


def test_irregular_spending_widens_the_range() -> None:
    pace = _alternating()
    # 180 000 sur 90 jours = 2 000 par jour ; écart des semaines = √(12 × 5 000² / 11) ≈ 5 222,33
    assert pace.daily_average == 2000
    assert round(pace.weekly_stdev, 2) == D("5222.33")
    assert pace.uncertainty == calc.MEDIUM  # écart / moyenne ≈ 0,35
    week = calc.variable_range(pace, 7)
    assert (week.low, week.mid, week.high) == (D("8777"), D("14000"), D("19223"))
    month = calc.variable_range(pace, 28)  # 4 semaines : écart × √4
    assert (month.low, month.mid, month.high) == (D("45555"), D("56000"), D("66445"))


def test_short_history_means_high_uncertainty_or_no_figure() -> None:
    assert _steady(history_start=TODAY - timedelta(days=39)).uncertainty == calc.HIGH  # 40 jours
    short = _steady(history_start=TODAY - timedelta(days=19))  # 20 jours
    assert not short.sufficient
    assert short.uncertainty is None
    assert calc.spending_pace(as_of=TODAY, first_expense=None, daily={}).history_days == 0


def test_with_fewer_than_two_weeks_the_range_is_plus_or_minus_half() -> None:
    pace = calc.SpendingPace(30, 30, D("1000"), (D("7000"),), D("0"), D("0"), calc.HIGH)
    week = calc.variable_range(pace, 7)
    assert (week.low, week.mid, week.high) == (D("3500"), D("7000"), D("10500"))
    assert calc.variable_range(pace, 0) == calc.Range(D("0"), D("0"), D("0"))


def test_period_total_adds_what_is_known() -> None:
    period = calc.PeriodForecast(
        TODAY, TODAY, D("40000"), calc.Range(D("8000"), D("10000"), D("12000")), D("50000")
    )
    assert period.total == calc.Range(D("98000"), D("100000"), D("102000"))


# ---------- Courbe du solde ----------
def test_balance_curve_places_charges_at_their_date() -> None:
    curve = calc.balance_curve(
        as_of=TODAY,
        balance=D("100000"),
        pace=_steady(),
        outflows=[
            Flow(TODAY + timedelta(days=3), D("-30000")),  # loyer dans 3 jours
            Flow(TODAY - timedelta(days=2), D("-5000")),  # en retard : placé demain
        ],
        expected_inflows=[Flow(TODAY + timedelta(days=5), D("50000"))],  # salaire attendu
    )
    by_day = {p.day: p for p in curve.points}
    assert len(curve.points) == 30
    assert by_day[TODAY + timedelta(days=1)].mid == 94000  # 100 000 − 5 000 − 1 000
    assert by_day[TODAY + timedelta(days=3)].mid == 62000  # − 30 000 − 3 × 1 000
    assert by_day[TODAY + timedelta(days=5)].mid == 60000  # le revenu attendu n'est PAS dans la courbe principale
    assert by_day[TODAY + timedelta(days=5)].with_expected == 110000
    assert curve.lowest == 35000 and curve.lowest_day == TODAY + timedelta(days=30)
    assert curve.risk == calc.RISK_NONE


def test_balance_curve_warns_before_going_negative() -> None:
    likely = calc.balance_curve(
        as_of=TODAY,
        balance=D("20000"),
        pace=_steady(),
        outflows=[Flow(TODAY + timedelta(days=3), D("-30000"))],
        expected_inflows=[],
    )
    assert likely.risk == calc.RISK_LIKELY
    assert likely.risk_day == TODAY + timedelta(days=3)

    possible = calc.balance_curve(
        as_of=TODAY, balance=D("65000"), pace=_alternating(), outflows=[], expected_inflows=[]
    )
    # Au centre, 65 000 − 2 000 × 30 = 5 000 au bout de 30 jours ; la fourchette basse
    # (écart × √(30/7) ≈ 10 811 de plus) passe, elle, sous zéro : le risque est seulement « possible ».
    assert possible.risk == calc.RISK_POSSIBLE
    assert all(p.mid >= 0 for p in possible.points)
    assert possible.points[-1].mid == 5000
    assert possible.points[-1].low < 0


# ---------- Catégories en hausse ----------
def test_rising_and_new_categories() -> None:
    recent = {
        "food": ("food", "Alimentation", D("30000")),
        "transport": ("transport", "Transport", D("10000")),
        "leisure": ("leisure", "Loisirs", D("1000")),  # moins de 5 % : ignorée
        "health": ("health", "Santé", D("5000")),  # rien avant : nouvelle
    }
    previous = {"food": D("40000"), "transport": D("30000"), "leisure": D("100")}  # sur 60 jours
    trends = calc.rising_categories(history=100, recent=recent, previous=previous)
    assert [(t.category_id, t.change_pct) for t in trends] == [("food", 50.0), ("health", None)]
    food = trends[0]
    assert (food.recent_monthly, food.previous_monthly) == (D("30000"), D("20000"))


def test_no_trend_without_two_comparable_periods() -> None:
    recent = {"food": ("food", "Alimentation", D("30000"))}
    assert calc.rising_categories(history=50, recent=recent, previous={"food": D("1")}) == []


# ---------- Capacité d'épargne ----------
def test_savings_capacity_from_three_months() -> None:
    blocks = [
        MonthBlock(D("200000"), D("150000"), D("20000")),  # reste 30 000
        MonthBlock(D("200000"), D("170000"), D("20000")),  # reste 10 000
        MonthBlock(D("180000"), D("140000"), D("20000")),  # reste 20 000
    ]
    capacity = calc.savings_capacity(blocks, goals_monthly_effort=D("25000"))
    assert (capacity.monthly.low, capacity.monthly.mid, capacity.monthly.high) == (D("10000"), D("20000"), D("30000"))
    assert capacity.income == 193333
    assert capacity.covers_goals is False  # 20 000 par mois ne suffit pas pour 25 000 d'effort


def test_savings_capacity_from_one_month_is_wide() -> None:
    capacity = calc.savings_capacity([MonthBlock(D("100000"), D("70000"), D("0"))], goals_monthly_effort=D("0"))
    assert (capacity.monthly.low, capacity.monthly.mid, capacity.monthly.high) == (D("15000"), D("30000"), D("45000"))
    assert capacity.covers_goals is None  # aucun objectif à échéance
