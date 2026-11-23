"""Calculs des dettes : fonctions pures, testées sans base de données."""
from datetime import date
from decimal import Decimal

from app.modules.debts import calculations as calc
from app.modules.debts.calculations import Installment, Payment, StrategyDebt

D = Decimal


def _state(installments, payments=(), *, principal="30000", repaid_before="0", as_of=date(2026, 3, 15)):
    return calc.compute_state(
        principal=D(principal),
        repaid_before_tracking=D(repaid_before),
        installments=list(installments),
        expected_interest=None,
        payments=list(payments),
        as_of=as_of,
    )


THREE = [
    Installment(1, date(2026, 2, 1), D("10000")),
    Installment(2, date(2026, 3, 1), D("10000")),
    Installment(3, date(2026, 4, 1), D("10000")),
]


# ---------- Intérêts et échéanciers ----------
def test_simple_interest_is_annual_and_prorated_by_days() -> None:
    assert calc.simple_interest(D("100000"), D("12"), date(2026, 1, 1), date(2027, 1, 1)) == D("12000.00")
    assert calc.simple_interest(D("100000"), D("12"), date(2026, 1, 1), date(2026, 4, 1)) == D("2958.90")  # 90 jours


def test_no_rate_or_no_duration_means_no_interest() -> None:
    assert calc.simple_interest(D("100000"), None, date(2026, 1, 1), date(2027, 1, 1)) == 0
    assert calc.simple_interest(D("100000"), D("0"), date(2026, 1, 1), date(2027, 1, 1)) == 0
    assert calc.simple_interest(D("100000"), D("12"), date(2026, 1, 1), date(2026, 1, 1)) == 0


def test_generated_schedule_rounds_up_and_the_last_installment_absorbs_the_gap() -> None:
    items = calc.generate_schedule(
        capital=D("100000"),
        rate_pct=D("12"),
        start=date(2026, 1, 1),
        first_due=date(2026, 2, 1),
        count=3,
        frequency=calc.MONTHLY,
    )
    # total = 100 000 + 2 958,90 d'intérêts (90 jours jusqu'au 1er avril) = 102 958,90
    assert [i.due_date for i in items] == [date(2026, 2, 1), date(2026, 3, 1), date(2026, 4, 1)]
    assert [i.amount for i in items] == [D("34320"), D("34320"), D("34318.90")]
    assert sum(i.amount for i in items) == D("102958.90")


def test_monthly_schedule_keeps_the_end_of_month() -> None:
    dates = calc.installment_dates(date(2026, 1, 31), 3, calc.MONTHLY)
    assert dates == [date(2026, 1, 31), date(2026, 2, 28), date(2026, 3, 31)]


def test_weekly_schedule_and_lender_announced_amount() -> None:
    items = calc.generate_schedule(
        capital=D("50000"),
        rate_pct=None,
        start=date(2026, 1, 1),
        first_due=date(2026, 1, 5),
        count=4,
        frequency=calc.WEEKLY,
        installment_amount=D("13000"),
    )
    assert [i.due_date for i in items] == [date(2026, 1, 5), date(2026, 1, 12), date(2026, 1, 19), date(2026, 1, 26)]
    assert all(i.amount == D("13000") for i in items)


def test_lump_sum_is_one_implicit_installment_with_its_interest() -> None:
    items = calc.implicit_installment(
        remaining_at_entry=D("100000"), rate_pct=D("12"), borrowed_on=date(2026, 1, 1), due_date=date(2027, 1, 1)
    )
    assert items == [Installment(1, date(2027, 1, 1), D("112000.00"))]
    assert calc.implicit_installment(
        remaining_at_entry=D("100000"), rate_pct=None, borrowed_on=date(2026, 1, 1), due_date=None
    ) == []


# ---------- État : imputation, retard, solde ----------
def test_payments_cover_the_oldest_installment_first() -> None:
    s = _state(THREE, [Payment(date(2026, 1, 20), D("15000"), D("0"))], as_of=date(2026, 2, 15))

    assert [r.state for r in s.schedule] == [calc.PAID, calc.PARTIAL, calc.PENDING]
    assert [r.remaining for r in s.schedule] == [D("0"), D("5000"), D("10000")]
    assert s.status == calc.ACTIVE
    assert s.remaining_capital == D("15000")
    assert s.next_due_date == date(2026, 3, 1)
    assert s.next_due_amount == D("5000")
    assert s.progress_pct == 50.0


def test_an_installment_past_its_date_and_not_covered_is_late() -> None:
    s = _state(THREE, [Payment(date(2026, 1, 20), D("15000"), D("0"))], as_of=date(2026, 3, 15))

    assert [r.state for r in s.schedule] == [calc.PAID, calc.LATE, calc.PENDING]
    assert s.status == calc.OVERDUE
    assert s.overdue_amount == D("5000")
    assert s.oldest_overdue_date == date(2026, 3, 1)
    assert s.days_overdue == 14


def test_interest_paid_also_covers_installments_but_not_the_capital() -> None:
    s = _state(THREE, [Payment(date(2026, 1, 20), D("8000"), D("2000"))], as_of=date(2026, 2, 15))

    assert s.schedule[0].state == calc.PAID  # 8 000 + 2 000 couvrent la première échéance
    assert s.capital_paid == D("8000")
    assert s.interest_paid == D("2000")
    assert s.remaining_capital == D("22000")  # seuls 8 000 de capital ont été remboursés


def test_a_debt_whose_capital_is_repaid_is_settled_even_with_unpaid_interest() -> None:
    with_interest = [Installment(1, date(2026, 2, 1), D("33000"))]
    s = _state(with_interest, [Payment(date(2026, 1, 20), D("30000"), D("0"))], as_of=date(2026, 3, 1))

    assert s.status == calc.SETTLED
    assert s.remaining_capital == 0
    assert all(r.state == calc.PAID for r in s.schedule)
    assert s.overdue_amount == 0
    assert calc.due_before(s, date(2026, 12, 31)) == 0


def test_capital_repaid_before_tracking_counts_in_progress_but_not_in_payments() -> None:
    s = _state([], principal="100000", repaid_before="40000")

    assert s.remaining_at_entry == D("60000")
    assert s.remaining_capital == D("60000")
    assert s.capital_paid == 0
    assert s.progress_pct == 40.0


def test_a_flexible_debt_without_deadline_is_never_overdue_nor_due() -> None:
    s = _state([], principal="50000", as_of=date(2030, 1, 1))

    assert s.status == calc.ACTIVE
    assert s.schedule == ()
    assert s.next_due_date is None
    assert calc.due_before(s, date(2030, 12, 31)) == 0


def test_every_late_installment_counts_in_the_amount_due() -> None:
    # Contrairement à une charge récurrente, chaque échéance manquée est un montant distinct réellement dû.
    s = _state(THREE, as_of=date(2026, 3, 15))

    assert s.overdue_amount == D("20000")
    assert calc.due_before(s, date(2026, 3, 20)) == D("20000")  # les deux retards
    assert calc.due_before(s, date(2026, 4, 2)) == D("30000")  # + l'échéance du 1er avril
    assert calc.due_before(s, date(2026, 4, 1)) == D("20000")  # horizon exclu


# ---------- Stratégies ----------
DEBTS = [
    StrategyDebt("a", "Banque", D("100000"), D("24"), D("0")),
    StrategyDebt("b", "Ami", D("20000"), D("5"), D("0")),
    StrategyDebt("c", "Microfinance", D("50000"), D("36"), D("0")),
]


def test_avalanche_orders_by_rate_and_snowball_by_size() -> None:
    assert [d.id for d in calc.order_debts(DEBTS, calc.AVALANCHE)] == ["c", "a", "b"]
    assert [d.id for d in calc.order_debts(DEBTS, calc.SNOWBALL)] == ["b", "c", "a"]


def test_simulation_of_a_single_debt_is_exact() -> None:
    # Mois 1 : 1 000 + 10 d'intérêts (12 %/12), on paie 1 000 -> reste 10. Mois 2 : 10 + 0,10, soldé.
    result = calc.simulate([StrategyDebt("x", "X", D("1000"), D("12"), D("0"))], calc.AVALANCHE, D("1000"))
    assert result.feasible
    assert result.months == 2
    assert result.total_interest == D("10.10")
    assert result.order[0].paid_off_month == 2


def test_avalanche_never_costs_more_interest_than_snowball() -> None:
    avalanche = calc.simulate(DEBTS, calc.AVALANCHE, D("30000"))
    snowball = calc.simulate(DEBTS, calc.SNOWBALL, D("30000"))

    assert avalanche.feasible and snowball.feasible
    assert avalanche.total_interest < snowball.total_interest
    # Boule de neige : la plus petite dette (l'ami) est soldée dès le premier mois.
    assert snowball.order[0].id == "b" and snowball.order[0].paid_off_month == 1


def test_a_budget_below_the_minimums_is_not_feasible() -> None:
    debts = [StrategyDebt("a", "Banque", D("100000"), D("24"), D("20000"))]
    result = calc.simulate(debts, calc.AVALANCHE, D("15000"))
    assert not result.feasible
    assert result.months is None


def test_a_budget_that_does_not_even_cover_interest_is_not_feasible() -> None:
    debts = [StrategyDebt("a", "Usurier", D("1000000"), D("120"), D("0"))]  # 100 000 d'intérêts par mois
    assert not calc.simulate(debts, calc.AVALANCHE, D("50000")).feasible


def test_without_budget_only_the_order_is_given() -> None:
    result = calc.simulate(DEBTS, calc.SNOWBALL, None)
    assert result.feasible and result.months is None and result.total_interest is None
    assert all(step.paid_off_month is None for step in result.order)


def test_monthly_minimum_from_the_schedule() -> None:
    monthly = [Installment(i + 1, date(2026, i + 1, 1), D("10000")) for i in range(3)]
    weekly = [Installment(i + 1, date(2026, 1, 1 + 7 * i), D("3000")) for i in range(4)]
    assert calc.monthly_minimum(monthly, D("30000")) == D("10000")
    assert calc.monthly_minimum(weekly, D("50000")) == D("13000")  # 3 000 × 52 / 12
    assert calc.monthly_minimum(monthly, D("4000")) == D("4000")  # jamais plus que le reste
    assert calc.monthly_minimum(monthly[:1], D("30000")) == 0
