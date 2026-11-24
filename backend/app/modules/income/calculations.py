"""Revenus irréguliers et plan d'épargne (cahier §5.5, §5.6) : fonctions pures, sans base de données.

Idée directrice, simple à expliquer : quand les revenus varient, on vit sur un **revenu de référence prudent** (un mois
« plutôt mauvais » parmi ceux observés), et ce qui dépasse ce revenu les bons mois alimente une **réserve de
sécurité**. Les charges essentielles passent en premier ; les objectifs d'épargne s'adaptent à ce qui reste, et
beWise ne change JAMAIS un objectif sans l'accord de l'utilisateur.
"""
from dataclasses import dataclass
from datetime import date, timedelta
from decimal import ROUND_CEILING, ROUND_FLOOR, ROUND_HALF_UP, Decimal
from math import ceil

ZERO = Decimal("0")
UNIT = Decimal("1")

BLOCK_DAYS = 30
MAX_BLOCKS = 6  # 6 mois observés au plus
MIN_HISTORY_DAYS = 30

# Régularité des revenus : écart des mois / leur moyenne.
STABLE = "STABLE"
VARIABLE = "VARIABLE"
VERY_VARIABLE = "VERY_VARIABLE"
CV_STABLE = Decimal("0.15")
CV_VARIABLE = Decimal("0.40")

LOW_INCOME_RATIO = Decimal("0.7")  # mois en cours sous 70 % du revenu de référence : période de faibles revenus
RESERVE_MONTHS_STABLE = 3  # réserve de sécurité visée : 3 mois de besoins essentiels...
RESERVE_MONTHS_VARIABLE = 6  # ...6 mois si les revenus varient (usage courant, à valider avec le client)


def round_unit(value: Decimal) -> Decimal:
    return value.quantize(UNIT, rounding=ROUND_HALF_UP)


def floor_unit(value: Decimal) -> Decimal:
    return value.quantize(UNIT, rounding=ROUND_FLOOR)


def ceil_unit(value: Decimal) -> Decimal:
    return value.quantize(UNIT, rounding=ROUND_CEILING)


@dataclass(frozen=True)
class IncomeMonth:
    date_from: date
    date_to: date
    total: Decimal
    entries: int  # nombre d'entrées d'argent


def blocks(as_of: date, history_days: int) -> list[tuple[date, date]]:
    """Blocs de 30 jours complets, du plus récent au plus ancien (6 au plus)."""
    count = min(max(history_days // BLOCK_DAYS, 1), MAX_BLOCKS)
    result = []
    for index in range(count):
        end = as_of - timedelta(days=BLOCK_DAYS * index)
        result.append((end - timedelta(days=BLOCK_DAYS - 1), end))
    return result


def _stdev(values: list[Decimal]) -> Decimal:
    if len(values) < 2:
        return ZERO
    mean = sum(values, ZERO) / len(values)
    return (sum(((v - mean) ** 2 for v in values), ZERO) / (len(values) - 1)).sqrt()


@dataclass(frozen=True)
class IncomeProfile:
    average: Decimal  # revenu moyen par mois
    reference: Decimal  # revenu de référence prudent
    lowest: Decimal
    highest: Decimal
    variability: Decimal  # écart des mois / moyenne
    regularity: str  # STABLE | VARIABLE | VERY_VARIABLE
    entries_per_month: Decimal
    months: int


def income_profile(months: list[IncomeMonth]) -> IncomeProfile:
    """Revenu de référence prudent : avec 3 mois ou plus, le 2e plus bas (un seul mois exceptionnellement mauvais ne
    fait pas tout baisser) ; avec moins, le plus bas observé."""
    totals = sorted(m.total for m in months)
    count = len(totals)
    average = sum(totals, ZERO) / count
    reference = totals[1] if count >= 3 else totals[0]
    stdev = _stdev(totals)
    variability = (stdev / average) if average > 0 else ZERO
    if variability < CV_STABLE:
        regularity = STABLE
    elif variability < CV_VARIABLE:
        regularity = VARIABLE
    else:
        regularity = VERY_VARIABLE
    entries = Decimal(sum(m.entries for m in months)) / count
    return IncomeProfile(
        round_unit(average),
        round_unit(reference),
        round_unit(totals[0]),
        round_unit(totals[-1]),
        variability,
        regularity,
        entries.quantize(Decimal("0.1"), rounding=ROUND_HALF_UP),
        count,
    )


@dataclass(frozen=True)
class EssentialItem:
    """Une dépense essentielle à couvrir chaque mois, par ordre de priorité."""

    kind: str  # CHARGE (charge récurrente essentielle) | DEBT (échéances de dette) | SPENDING (dépenses courantes essentielles)
    label: str
    code: str | None
    monthly: Decimal
    covered: bool  # couverte par le revenu de référence, dans l'ordre de priorité


def prioritize(items: list[tuple[str, str, str | None, Decimal]], reference: Decimal) -> list[EssentialItem]:
    """Ordre de priorité : charges essentielles déclarées (loyer, scolarité...), puis échéances de dettes, puis
    dépenses courantes essentielles (alimentation, transport...). Chacune est « couverte » si le revenu de référence
    suffit encore après les précédentes."""
    order = {"CHARGE": 0, "DEBT": 1, "SPENDING": 2}
    left = reference
    result = []
    for kind, label, code, monthly in sorted(items, key=lambda i: (order[i[0]], -i[3])):
        covered = left >= monthly
        left -= monthly
        result.append(EssentialItem(kind, label, code, round_unit(monthly), covered))
    return result


@dataclass(frozen=True)
class Reserve:
    target: Decimal  # réserve de sécurité visée
    months: int
    current: Decimal  # déjà mis de côté sur un objectif « réserve » (s'il existe)
    surplus_last_month: Decimal  # ce que le dernier mois a rapporté au-delà du revenu de référence
    suggested_monthly: Decimal  # proposition : le surplus des bons mois


def reserve(
    essential_monthly: Decimal, regularity: str, current: Decimal, last_month: Decimal, reference: Decimal
) -> Reserve:
    months = RESERVE_MONTHS_STABLE if regularity == STABLE else RESERVE_MONTHS_VARIABLE
    target = ceil_unit(essential_monthly * months)
    surplus = max(last_month - reference, ZERO)
    missing = max(target - current, ZERO)
    return Reserve(target, months, round_unit(current), round_unit(surplus), floor_unit(min(surplus, missing)))


@dataclass(frozen=True)
class GoalFacts:
    id: object
    name: str
    priority: int  # 0 = haute, 1 = moyenne, 2 = basse
    remaining: Decimal
    monthly_effort: Decimal | None  # effort mensuel actuel (None sans échéance)
    deadline: date | None


@dataclass(frozen=True)
class GoalProposal:
    """Proposition de nouvelle échéance. Elle n'est appliquée que si l'utilisateur l'accepte."""

    id: object
    name: str
    current_deadline: date | None
    current_monthly: Decimal | None
    proposed_deadline: date
    proposed_monthly: Decimal


@dataclass(frozen=True)
class GoalPlan:
    capacity: Decimal  # ce qui reste chaque mois avec le revenu de référence, après l'essentiel
    required: Decimal  # somme des efforts mensuels des objectifs à échéance
    fits: bool
    proposals: tuple[GoalProposal, ...]


def goal_plan(goals: list[GoalFacts], capacity: Decimal, as_of: date) -> GoalPlan:
    """Plan compatible avec les revenus (cahier §5.6) : la capacité mensuelle est répartie par priorité (haute
    d'abord). Un objectif qui ne reçoit pas tout son effort se voit proposer une échéance plus lointaine, calculée pour
    que l'effort tienne. Un objectif qui ne reçoit rien n'a pas de proposition chiffrée possible : il est ignoré ici."""
    with_deadline = [g for g in goals if g.monthly_effort is not None and g.remaining > 0]
    required = sum((g.monthly_effort for g in with_deadline), ZERO)
    if required <= capacity:
        return GoalPlan(round_unit(capacity), round_unit(required), True, ())
    left = max(capacity, ZERO)
    proposals = []
    for goal in sorted(with_deadline, key=lambda g: (g.priority, g.deadline or date.max)):
        allotted = min(goal.monthly_effort, left)
        left -= allotted
        if allotted >= goal.monthly_effort or allotted <= 0:
            continue
        months = ceil(goal.remaining / allotted)
        proposals.append(
            GoalProposal(
                goal.id,
                goal.name,
                goal.deadline,
                goal.monthly_effort,
                as_of + timedelta(days=30 * months),
                ceil_unit(goal.remaining / months),
            )
        )
    return GoalPlan(round_unit(capacity), round_unit(required), False, tuple(proposals))


def monthly_equivalent(amount: Decimal, frequency: str) -> Decimal:
    """Montant d'une charge récurrente ramené au mois."""
    # (multiplier, diviseur) : on multiplie AVANT de diviser, sinon 30 000 × (1/3) donne 9 999,999…
    factors = {"WEEKLY": (52, 12), "MONTHLY": (1, 1), "QUARTERLY": (1, 3), "YEARLY": (1, 12), "ONCE": (0, 1)}
    multiplier, divisor = factors.get(frequency, (1, 1))
    return amount * multiplier / divisor
