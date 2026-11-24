"""Analyse des habitudes : fonctions pures."""
from datetime import date, timedelta
from decimal import Decimal

from app.modules.analysis import calculations as calc
from app.modules.analysis.calculations import Expense, MonthBlock
from app.modules.categories.essentials import ESSENTIAL_CODES

D = Decimal
TODAY = date(2026, 11, 23)


def _e(days_ago, amount, code="food", description=None, recurring=False):
    return Expense(TODAY - timedelta(days=days_ago), D(amount), code, code, code.title(), description, recurring)


def test_labels_are_normalized() -> None:
    assert calc.normalize_label("  Taxi  Moto ! ") == "taxi moto"
    assert calc.normalize_label("Crédit Orange") == calc.normalize_label("credit orange")
    assert calc.normalize_label(None) == ""


def test_top_categories_and_averages() -> None:
    expenses = [_e(1, "60000", "housing"), _e(2, "30000", "food"), _e(3, "10000", "leisure")]
    top = calc.top_categories(expenses, 90, ESSENTIAL_CODES)
    assert [(c.code, c.share_pct, c.essential) for c in top] == [
        ("housing", 60.0, True),
        ("food", 30.0, True),
        ("leisure", 10.0, False),
    ]
    assert top[0].monthly == 20000  # 60 000 sur 90 jours, ramenés à 30
    avg = calc.averages(D("90000"), 90)
    assert (avg.daily, avg.weekly, avg.monthly) == (D("1000"), D("7000"), D("30000"))


def test_evolution_compares_the_last_two_months() -> None:
    blocks = [
        MonthBlock(date(2026, 10, 25), date(2026, 11, 23), D("100000"), D("60000")),
        MonthBlock(date(2026, 9, 25), date(2026, 10, 24), D("100000"), D("50000")),
    ]
    ordered, change = calc.evolution(blocks)
    assert ordered[0].date_from < ordered[1].date_from
    assert change == 20.0


def test_a_weekly_expense_with_a_stable_amount_is_detected() -> None:
    expenses = [_e(d, a, "transport", "Taxi moto") for d, a in ((1, "1000"), (8, "1100"), (15, "1000"), (22, "950"))]
    patterns = calc.recurring_patterns(expenses)
    assert len(patterns) == 1
    pattern = patterns[0]
    assert (pattern.frequency, pattern.count, pattern.typical_amount) == ("WEEKLY", 4, D("1000"))
    assert pattern.monthly_cost == 4333  # 1 000 × 52 / 12


def test_monthly_detection_and_what_is_not_a_pattern() -> None:
    monthly = [_e(d, "5000", "communication", "Forfait internet") for d in (2, 32, 62)]
    assert calc.recurring_patterns(monthly)[0].frequency == "MONTHLY"
    # Déjà déclarée comme charge récurrente : rien à proposer.
    declared = [_e(d, "5000", "communication", "Forfait internet", recurring=True) for d in (2, 32, 62)]
    assert calc.recurring_patterns(declared) == []
    # Montants trop différents.
    varied = [_e(d, a, "food", "Marché") for d, a in ((1, "2000"), (8, "6000"), (15, "2000"))]
    assert calc.recurring_patterns(varied) == []
    # Intervalle irrégulier (ni une semaine ni un mois).
    irregular = [_e(d, "1000", "food", "Pain") for d in (1, 3, 18)]
    assert calc.recurring_patterns(irregular) == []
    # Sans description, on ne devine pas.
    assert calc.recurring_patterns([_e(d, "1000", "food") for d in (1, 8, 15)]) == []


def test_small_repeated_purchases() -> None:
    expenses = [_e(d, "200", "food", "Beignets") for d in range(1, 30, 3)]  # 10 petits achats en 30 jours
    expenses += [_e(d, "15000", "housing") for d in (5, 20, 35, 50)]
    expenses += [_e(d, "5000", "transport") for d in (2, 12, 22)]
    small = calc.small_repeated(expenses, 30)
    assert calc.small_threshold(expenses) == 200
    assert [(s.code, s.per_month, s.monthly_total, s.typical_amount) for s in small] == [
        ("food", D("10"), D("2000"), D("200"))
    ]


def test_unusual_expense_is_three_times_the_usual_amount() -> None:
    expenses = [_e(d, "2000", "food") for d in (40, 45, 50, 55, 60)]
    expenses.append(_e(3, "9000", "food", "Fête"))
    expenses.append(_e(70, "9000", "food"))  # trop ancienne : on ne regarde que les 30 derniers jours
    unusual = calc.unusual_expenses(expenses, TODAY)
    assert len(unusual) == 1
    assert (unusual[0].amount, unusual[0].usual_amount, unusual[0].times) == (D("9000"), D("2000"), 4.5)
    assert calc.unusual_expenses(expenses[:3] + [_e(3, "9000")], TODAY) == []  # trop peu de dépenses pour comparer


def test_saving_opportunities_never_touch_essentials_or_declared_charges() -> None:
    expenses = [
        _e(1, "45000", "food"),  # essentielle : jamais de piste
        _e(2, "30000", "leisure"),
        _e(3, "15000", "subscriptions"),
        _e(4, "1000", "other_expense"),  # moins de 5 % : ignorée
        _e(5, "90000", "bills", recurring=True),  # charge récurrente déclarée : exclue
    ]
    opportunities = calc.saving_opportunities(expenses, 90, ESSENTIAL_CODES)
    assert [(o.code, o.monthly, o.estimated_saving) for o in opportunities] == [
        ("leisure", D("10000"), D("1000")),
        ("subscriptions", D("5000"), D("500")),
    ]
