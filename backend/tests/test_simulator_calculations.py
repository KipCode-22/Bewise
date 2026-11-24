"""Simulateur : fonctions pures, chiffres vérifiés à la main.

Situation type : le 23 novembre 2026, prochain revenu le 3 décembre (10 jours), solde 100 000, charges dues 20 000,
10 000 mis de côté pour un objectif -> disponible 70 000, soit 7 000 par jour.
"""
from datetime import date
from decimal import Decimal

from app.modules.simulator import calculations as calc
from app.modules.simulator.calculations import Baseline, GoalFacts, Option

D = Decimal
TODAY = date(2026, 11, 23)
BASE = Baseline(
    as_of=TODAY,
    horizon=date(2026, 12, 3),
    balance=D("100000"),
    charges_due=D("20000"),
    debts_due=D("0"),
    reserved=D("10000"),
)


def _run(amount, *, option=Option(calc.CASH), when=TODAY, average="5000", essential=False, efforts=None):
    return calc.simulate(
        baseline=BASE,
        amount=D(amount),
        purchase_date=when,
        option=option,
        timing=calc.IMMEDIATE,
        essential=essential,
        average_daily_expense=D(average),
        goal_efforts_list=efforts or [],
    )


def test_baseline_is_the_daily_budget() -> None:
    assert BASE.available == 70000
    assert BASE.days_left == 10
    assert calc.per_day(BASE.available, BASE.days_left) == 7000
    assert BASE.projected_balance == 80000  # les sommes réservées restent dans le solde


def test_a_purchase_that_leaves_enough_is_comfortable() -> None:
    result = _run("30000")
    assert result.available_after == 40000
    assert result.per_day_after == 4000
    assert result.projected_balance == 50000
    assert result.assessment == calc.COMFORTABLE


def test_below_half_of_the_usual_daily_spending_is_tight() -> None:
    result = _run("30000", average="10000")  # 4 000 par jour < moitié de 10 000
    assert result.assessment == calc.TIGHT
    assert "average_daily_expense" in {f.code for f in result.factors}


def test_a_negative_budget_is_difficult_or_to_plan_when_essential() -> None:
    assert _run("80000").assessment == calc.DIFFICULT
    # Un achat essentiel n'est jamais « déconseillé » : il est à prévoir (cahier §5.3).
    assert _run("80000", essential=True).assessment == calc.TO_PLAN


def test_paying_more_than_the_balance_is_impossible() -> None:
    result = _run("120000")
    assert result.assessment == calc.IMPOSSIBLE
    assert "balance" in {f.code for f in result.factors}


def test_a_purchase_after_the_next_income_leaves_the_current_budget_and_asks_to_prepare() -> None:
    result = _run("30000", when=date(2026, 12, 3))
    assert result.paid_before_horizon == 0
    assert result.available_after == 70000  # le budget actuel n'est pas touché
    assert result.prepare_per_day == 3000  # 30 000 sur 10 jours
    assert result.per_day_if_preparing == 4000
    assert result.assessment == calc.COMFORTABLE
    assert _run("30000", when=date(2026, 12, 3), average="10000").assessment == calc.TIGHT


def test_installments_split_between_this_period_and_later() -> None:
    result = _run("30000", option=Option(calc.INSTALLMENTS, count=3))
    assert [amount for _, amount in result.plan.payments] == [D("10000")] * 3
    assert [d for d, _ in result.plan.payments] == [date(2026, 11, 23), date(2026, 12, 23), date(2027, 1, 23)]
    assert result.paid_before_horizon == 10000
    assert result.paid_after_horizon == 20000
    assert result.available_after == 60000
    assert result.first_payment_after == date(2026, 12, 23)
    assert result.prepare_per_day == 334  # 10 000 sur 30 jours, arrondi au-dessus
    assert result.per_day_if_preparing == 5666  # (60 000 - 334 × 10) / 10
    assert result.plan.total_cost == 30000
    assert result.plan.installment_amount == 10000


def test_interest_raises_the_total_cost() -> None:
    plan = calc.plan_for(Option(calc.INSTALLMENTS, count=2, rate_pct=D("12")), D("10000"), date(2026, 1, 1))
    # 31 jours d'intérêt simple à 12 % : 10 000 × 0,12 × 31 / 365 = 101,92
    assert plan.interest == D("101.92")
    assert [a for _, a in plan.payments] == [D("5051"), D("5050.92")]
    assert plan.total_cost == D("10101.92")


def test_money_set_aside_for_a_goal_is_not_counted_twice() -> None:
    result = _run("30000", option=Option(calc.GOAL, goal_saved=D("25000")))
    # Le prix baisse le solde ; les 25 000 de l'objectif cessent d'être réservés : effet net −5 000.
    assert result.plan.goal_used == 25000
    assert result.available_after == 65000
    assert result.projected_balance == 50000
    assert result.assessment == calc.COMFORTABLE


def test_goal_efforts_until_the_next_income() -> None:
    goals = [
        GoalFacts("g1", "Ordinateur", D("30000"), 30),  # 10 jours sur 30 -> un tiers
        GoalFacts("g2", "Voyage", D("50000"), None),  # sans échéance : rien d'imposé
        GoalFacts("g3", "Scolarité", D("8000"), -2),  # en retard : tout le reste
    ]
    efforts = calc.goal_efforts(goals, BASE)
    assert [(g.id, e) for g, e in efforts] == [("g1", D("10000")), ("g3", D("8000"))]


def test_a_purchase_that_breaks_a_goal_plan_is_tight() -> None:
    efforts = calc.goal_efforts([GoalFacts("g1", "Ordinateur", D("30000"), 30)], BASE)
    result = _run("65000", average="0", efforts=efforts)  # il reste 5 000 : l'effort de 10 000 ne tient plus
    assert result.assessment == calc.TIGHT
    impact = result.goals[0]
    assert impact.fits_before and not impact.fits_after
    assert impact.effort_before_horizon == 10000


def test_smallest_comfortable_spread() -> None:
    spread = calc.smallest_comfortable_spread(
        baseline=BASE,
        amount=D("80000"),
        purchase_date=TODAY,
        essential=False,
        average_daily_expense=D("5000"),
        goal_efforts_list=[],
    )
    # En 2 fois, préparer la 2ᵉ échéance rendrait le budget serré ; en 3 fois (26 667) c'est confortable.
    assert spread == (3, D("26667"))


def test_rank_orders_the_assessments() -> None:
    assert calc.worse(calc.IMPOSSIBLE, calc.DIFFICULT)
    assert calc.worse(calc.TIGHT, calc.COMFORTABLE)
    assert not calc.worse(calc.TO_PLAN, calc.DIFFICULT)


# ---------- Scénario d'économie ----------
def test_savings_estimate_from_three_months() -> None:
    estimate = calc.estimate_savings(
        as_of=TODAY,
        first_expense_date=date(2026, 8, 1),  # 115 jours d'historique : fenêtre de 90 jours
        category_spent=D("90000"),
        reduction_pct=15,
        goals=[("g1", "Ordinateur", D("20000"))],
        purchase_amount=D("45000"),
    )
    assert estimate.sufficient_history
    assert estimate.window_days == 90
    assert estimate.monthly_average == 30000
    assert estimate.monthly_saving == 4500  # 15 % de 30 000
    assert estimate.goals_months == [("g1", "Ordinateur", D("20000"), 5)]
    assert estimate.purchase_months == 10


def test_a_short_history_uses_its_own_length() -> None:
    estimate = calc.estimate_savings(
        as_of=TODAY,
        first_expense_date=date(2026, 10, 10),  # 45 jours
        category_spent=D("45000"),
        reduction_pct=10,
        goals=[],
        purchase_amount=None,
    )
    assert estimate.window_days == 45
    assert estimate.monthly_average == 30000  # 45 000 sur 45 jours, ramenés à 30


def test_less_than_a_month_of_history_gives_no_figure() -> None:
    estimate = calc.estimate_savings(
        as_of=TODAY,
        first_expense_date=date(2026, 11, 10),
        category_spent=D("10000"),
        reduction_pct=15,
        goals=[("g1", "Ordinateur", D("20000"))],
        purchase_amount=D("45000"),
    )
    assert not estimate.sufficient_history
    assert estimate.history_days == 14
    assert estimate.monthly_saving == 0
    assert estimate.goals_months == []
    assert calc.estimate_savings(
        as_of=TODAY, first_expense_date=None, category_spent=D("0"), reduction_pct=15, goals=[], purchase_amount=None
    ).history_days == 0
