import uuid
from datetime import date, timedelta
from decimal import Decimal

from app.modules.alerts import calculations as calc

AS_OF = date(2026, 11, 16)


def _budget(
    balance="100000", charges="0", reserved="0", status="OK", per_day="10000", days_left=10, next_income=None
):
    balance_d, charges_d, reserved_d = Decimal(balance), Decimal(charges), Decimal(reserved)
    return calc.BudgetFacts(
        balance=balance_d,
        charges_due=charges_d,
        reserved=reserved_d,
        available=balance_d - charges_d - reserved_d,
        status=status,
        per_day=Decimal(per_day) if per_day is not None else None,
        days_left=days_left,
        next_income_date=next_income or AS_OF + timedelta(days=days_left or 0),
    )


def _charge(name="Loyer", amount="50000", days=2):
    return calc.ChargeFacts(
        id=uuid.uuid4(), name=name, amount=Decimal(amount), next_due_date=AS_OF + timedelta(days=days)
    )


def _goal(name="Ordinateur", target="100000", saved="0", days_left=10, state="IN_PROGRESS"):
    progress = round(float(Decimal(saved) / Decimal(target) * 100), 1)
    return calc.GoalFacts(
        id=uuid.uuid4(),
        name=name,
        target=Decimal(target),
        saved=Decimal(saved),
        remaining=Decimal(target) - Decimal(saved),
        deadline=AS_OF + timedelta(days=days_left),
        progress_pct=progress,
        state=state,
        days_left=days_left,
    )


def _run(budget=None, average="0", charges=(), goals=()):
    return calc.compute_alerts(
        as_of=AS_OF,
        budget=budget or _budget(),
        average_daily_expense=Decimal(average),
        charges=list(charges),
        goals=list(goals),
    )


def _types(items):
    return [item.type for item in items]


def test_nothing_to_report_when_everything_is_fine() -> None:
    assert _run() == []


def test_a_user_without_any_data_gets_no_alert() -> None:
    empty = _budget(balance="0", per_day=None, days_left=None, status="NO_DATE")
    assert _run(empty) == []


def test_overspent_budget_is_exhausted_with_its_factors() -> None:
    items = _run(_budget(balance="-1000", status="EXHAUSTED", per_day="0"))
    assert _types(items) == [calc.BUDGET_EXHAUSTED]
    assert items[0].severity == calc.HIGH
    assert items[0].amount == Decimal("-1000")
    assert {factor.code for factor in items[0].factors} >= {"balance", "charges_due", "reserved", "available"}


def test_budget_fully_committed_by_charges_is_exhausted() -> None:
    items = _run(_budget(balance="50000", charges="50000", status="EXHAUSTED", per_day="0"))
    assert _types(items) == [calc.BUDGET_EXHAUSTED]  # de l'argent existe, mais tout est déjà engagé


def test_tight_budget_compares_with_the_usual_daily_spending() -> None:
    tight = _budget(per_day="400")
    assert _types(_run(tight, average="1000")) == [calc.BUDGET_LOW]  # 400 < 50 % de 1000
    assert _run(_budget(per_day="500"), average="1000") == []  # exactement 50 % : pas d'alerte
    assert _run(tight, average="0") == []  # aucune dépense passée : rien à comparer


def test_exhausted_and_low_are_never_reported_together() -> None:
    items = _run(_budget(balance="-5", status="EXHAUSTED", per_day="0"), average="1000")
    assert _types(items) == [calc.BUDGET_EXHAUSTED]


def test_budget_alert_keys_change_with_each_income_cycle() -> None:
    first = _run(_budget(balance="-5", next_income=date(2026, 11, 30)))[0].key
    second = _run(_budget(balance="-5", next_income=date(2026, 12, 30)))[0].key
    assert first != second  # masquée ce cycle-ci, l'alerte peut revenir au suivant


def test_charge_alerts_overdue_soon_and_far() -> None:
    items = _run(charges=[_charge("Retard", days=-3), _charge("Bientôt", days=3), _charge("Loin", days=4)])
    assert [(i.type, i.subject_name) for i in items] == [
        (calc.CHARGE_OVERDUE, "Retard"),
        (calc.CHARGE_DUE_SOON, "Bientôt"),
    ]
    assert items[0].days == 3 and items[0].severity == calc.HIGH
    assert items[1].days == 3 and items[1].severity == calc.MEDIUM


def test_charge_due_today_is_flagged_as_due_soon() -> None:
    items = _run(charges=[_charge(days=0)])
    assert _types(items) == [calc.CHARGE_DUE_SOON]
    assert items[0].days == 0


def test_charge_key_follows_the_due_date() -> None:
    before = _run(charges=[_charge(days=2)])[0].key
    later = calc.ChargeFacts(
        id=uuid.uuid4(), name="Loyer", amount=Decimal("1"), next_due_date=AS_OF + timedelta(days=3)
    )
    assert before != _run(charges=[later])[0].key  # une nouvelle échéance = une nouvelle alerte


def test_goal_alerts_overdue_at_risk_fine_and_reached() -> None:
    items = _run(
        goals=[
            _goal("Dépassé", days_left=-2, state="OVERDUE", saved="20000"),
            _goal("Risque", days_left=10, saved="30000"),
            _goal("Sur la bonne voie", days_left=10, saved="60000"),
            _goal("Loin", days_left=40, saved="0"),
            _goal("Atteint", days_left=5, saved="100000", state="REACHED"),
        ]
    )
    assert [(i.type, i.subject_name) for i in items] == [
        (calc.GOAL_OVERDUE, "Dépassé"),
        (calc.GOAL_AT_RISK, "Risque"),
    ]
    assert items[0].days == 2
    assert Decimal(next(f.value for f in items[1].factors if f.code == "remaining")) == Decimal("70000")


def test_goal_without_deadline_never_raises_an_alert() -> None:
    goal = calc.GoalFacts(
        id=uuid.uuid4(),
        name="Sans échéance",
        target=Decimal("100"),
        saved=Decimal("0"),
        remaining=Decimal("100"),
        deadline=None,
        progress_pct=0.0,
        state="IN_PROGRESS",
        days_left=None,
    )
    assert _run(goals=[goal]) == []


def test_alerts_are_sorted_by_severity_then_date() -> None:
    items = _run(
        budget=_budget(per_day="100"),
        average="1000",
        charges=[_charge("Proche", days=1), _charge("Retard", days=-1)],
        goals=[_goal("Risque", days_left=5, saved="0")],
    )
    assert _types(items) == [
        calc.CHARGE_OVERDUE,  # grave d'abord
        calc.CHARGE_DUE_SOON,  # puis les moyennes, de la plus proche à la plus lointaine
        calc.GOAL_AT_RISK,
        calc.BUDGET_LOW,  # budget sans date : après celles qui en ont une
    ]


def test_every_alert_explains_itself_with_typed_factors() -> None:
    items = _run(
        budget=_budget(per_day="100"),
        average="1000",
        charges=[_charge(days=1)],
        goals=[_goal(days_left=5)],
    )
    assert items and all(item.factors for item in items)
    assert {factor.kind for item in items for factor in item.factors} <= {
        calc.MONEY,
        calc.NUMBER,
        calc.DATE,
        calc.PERCENT,
    }
