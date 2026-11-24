"""Revenus irréguliers et plan d'épargne : fonctions pures, chiffres vérifiés à la main."""
from datetime import date, timedelta
from decimal import Decimal

from app.modules.dashboard.calculations import next_payday
from app.modules.income import calculations as calc
from app.modules.income.calculations import GoalFacts, IncomeMonth

D = Decimal
TODAY = date(2026, 11, 24)


def _months(*totals):
    return [IncomeMonth(TODAY, TODAY, D(t), 2) for t in totals]


def test_next_payday() -> None:
    assert next_payday(date(2026, 11, 24), 28) == date(2026, 11, 28)
    assert next_payday(date(2026, 11, 29), 28) == date(2026, 12, 28)
    assert next_payday(date(2026, 2, 10), 31) == date(2026, 2, 28)  # le 31 devient le dernier jour de février
    assert next_payday(date(2026, 12, 31), 5) == date(2027, 1, 5)


def test_blocks_of_thirty_days() -> None:
    result = calc.blocks(TODAY, 100)
    assert len(result) == 3
    assert result[0] == (TODAY - timedelta(days=29), TODAY)
    assert len(calc.blocks(TODAY, 1000)) == 6  # 6 mois au plus
    assert len(calc.blocks(TODAY, 30)) == 1


def test_stable_income() -> None:
    profile = calc.income_profile(_months("150000", "150000", "155000"))
    assert profile.regularity == calc.STABLE
    assert profile.reference == 150000  # le 2e plus bas
    assert profile.average == 151667


def test_irregular_income_uses_a_prudent_reference() -> None:
    profile = calc.income_profile(_months("40000", "220000", "90000", "130000"))
    # Triés : 40 000, 90 000, 130 000, 220 000 → référence prudente = 90 000 (un seul très mauvais mois ne suffit pas)
    assert profile.reference == 90000
    assert profile.lowest == 40000 and profile.highest == 220000
    assert profile.regularity == calc.VERY_VARIABLE
    assert profile.entries_per_month == D("2.0")
    two = calc.income_profile(_months("40000", "220000"))
    assert two.reference == 40000  # moins de 3 mois : le plus bas


def test_essentials_are_covered_in_priority_order() -> None:
    items = [
        ("SPENDING", "Alimentation", "food", D("40000")),
        ("CHARGE", "Loyer", "housing", D("50000")),
        ("DEBT", "Microfinance", None, D("20000")),
    ]
    result = calc.prioritize(items, D("80000"))
    assert [(i.label, i.covered) for i in result] == [("Loyer", True), ("Microfinance", True), ("Alimentation", False)]


def test_reserve_suggestion() -> None:
    variable = calc.reserve(D("60000"), calc.VARIABLE, current=D("100000"), last_month=D("130000"), reference=D("90000"))
    assert (variable.target, variable.months) == (D("360000"), 6)  # 6 mois de besoins essentiels
    assert variable.surplus_last_month == 40000
    assert variable.suggested_monthly == 40000  # le surplus du dernier mois
    stable = calc.reserve(D("60000"), calc.STABLE, current=D("170000"), last_month=D("200000"), reference=D("150000"))
    assert stable.target == 180000
    assert stable.suggested_monthly == 10000  # il ne manque plus que 10 000
    lean = calc.reserve(D("60000"), calc.VARIABLE, current=ZERO_D, last_month=D("50000"), reference=D("90000"))
    assert lean.suggested_monthly == 0  # mois en dessous de la référence : rien à mettre de côté


ZERO_D = D("0")


def test_goal_plan_fits_or_proposes_later_deadlines() -> None:
    goals = [
        GoalFacts("g1", "Scolarité", 0, D("60000"), D("30000"), TODAY + timedelta(days=60)),  # priorité haute
        GoalFacts("g2", "Voyage", 2, D("90000"), D("30000"), TODAY + timedelta(days=90)),  # priorité basse
        GoalFacts("g3", "Moto", 1, D("500000"), None, None),  # sans échéance : pas d'effort imposé
    ]
    assert calc.goal_plan(goals, D("70000"), TODAY).fits

    plan = calc.goal_plan(goals, D("40000"), TODAY)
    assert not plan.fits
    assert plan.required == 60000
    # La scolarité (haute) garde ses 30 000 ; le voyage reçoit le reste (10 000) : 9 mois au lieu de 3.
    assert len(plan.proposals) == 1
    proposal = plan.proposals[0]
    assert proposal.id == "g2"
    assert proposal.proposed_monthly == 10000
    assert proposal.proposed_deadline == TODAY + timedelta(days=270)


def test_monthly_equivalent_of_charges() -> None:
    assert calc.monthly_equivalent(D("1200"), "WEEKLY") == D("5200")
    assert calc.monthly_equivalent(D("30000"), "QUARTERLY") == D("10000")
    assert calc.monthly_equivalent(D("120000"), "YEARLY") == D("10000")
    assert calc.monthly_equivalent(D("5000"), "ONCE") == 0
