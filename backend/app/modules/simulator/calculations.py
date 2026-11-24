"""Simulateur de décision financière (cahier §5.2) : fonctions pures, sans base de données.

Principe : on part des MÊMES chiffres que le budget du jour (solde, charges et échéances de dettes dues avant le
prochain revenu, sommes réservées), puis on ajoute les paiements de l'achat simulé. Le simulateur ne peut donc pas
contredire l'accueil. Rien n'est enregistré : c'est un calcul à la demande, et la décision reste à l'utilisateur.

Vocabulaire :
- horizon : le prochain revenu s'il est connu (sinon dans 30 jours) ; c'est la période du budget du jour ;
- un paiement daté AVANT l'horizon pèse sur le budget actuel ; un paiement daté APRÈS dépend du prochain revenu,
  dont beWise ne connaît pas le montant : on indique alors combien mettre de côté d'ici là pour être prêt.
"""
from dataclasses import dataclass, field
from datetime import date
from decimal import ROUND_CEILING, ROUND_FLOOR, Decimal

from app.modules.debts import calculations as debts_calc

ZERO = Decimal("0")
UNIT = Decimal("1")

# --- Façons de payer ---
CASH = "CASH"  # comptant, en une fois
INSTALLMENTS = "INSTALLMENTS"  # en plusieurs fois (paiement échelonné, crédit)
GOAL = "GOAL"  # avec l'argent mis de côté pour un objectif (le reste éventuel, comptant)

# --- Moments ---
IMMEDIATE = "IMMEDIATE"
DEFERRED = "DEFERRED"

# --- Appréciations (du meilleur au pire) ---
COMFORTABLE = "COMFORTABLE"  # le budget du jour reste confortable
TIGHT = "TIGHT"  # possible, mais le budget du jour devient serré, ou un objectif ne tient plus
DIFFICULT = "DIFFICULT"  # le disponible devient négatif : des charges ou échéances ne seraient plus couvertes
TO_PLAN = "TO_PLAN"  # même situation, pour un achat ESSENTIEL : jamais « déconseillé », il faut l'organiser
IMPOSSIBLE = "IMPOSSIBLE"  # le premier paiement dépasse l'argent dont l'utilisateur dispose
_RANK = {COMFORTABLE: 0, TIGHT: 1, DIFFICULT: 2, TO_PLAN: 2, IMPOSSIBLE: 3}

# Même seuil que l'alerte « Budget serré » : budget du jour < 50 % de la dépense quotidienne moyenne.
TIGHT_RATIO = Decimal("0.5")
# Nombres d'échéances essayés pour suggérer un paiement en plusieurs fois.
SPREAD_CANDIDATES = (2, 3, 4, 6, 10, 12)


def floor_unit(value: Decimal) -> Decimal:
    return value.quantize(UNIT, rounding=ROUND_FLOOR)


def ceil_unit(value: Decimal) -> Decimal:
    return value.quantize(UNIT, rounding=ROUND_CEILING)


@dataclass(frozen=True)
class Baseline:
    """Le budget du jour actuel, sans l'achat."""

    as_of: date
    horizon: date
    balance: Decimal
    charges_due: Decimal
    debts_due: Decimal
    reserved: Decimal

    @property
    def available(self) -> Decimal:
        return self.balance - self.charges_due - self.debts_due - self.reserved

    @property
    def days_left(self) -> int:
        return max((self.horizon - self.as_of).days, 1)

    @property
    def projected_balance(self) -> Decimal:
        """Solde prévu à l'horizon : solde − charges et échéances à payer d'ici là. Aucun revenu attendu n'est ajouté ;
        les sommes réservées restent dans le solde (épargne virtuelle)."""
        return self.balance - self.charges_due - self.debts_due


def per_day(available: Decimal, days_left: int) -> Decimal:
    """Budget par jour, arrondi à l'unité INFÉRIEURE (prudence) ; 0 si plus rien n'est disponible."""
    return floor_unit(available / days_left) if available > 0 else ZERO


@dataclass(frozen=True)
class Option:
    kind: str  # CASH | INSTALLMENTS | GOAL
    count: int = 1
    frequency: str = debts_calc.MONTHLY
    rate_pct: Decimal | None = None
    goal_saved: Decimal = ZERO  # GOAL : somme mise de côté pour l'objectif choisi


@dataclass(frozen=True)
class Plan:
    """Ce que coûte une façon de payer : les paiements datés et la part prise sur un objectif."""

    payments: tuple[tuple[date, Decimal], ...]
    interest: Decimal
    goal_used: Decimal  # argent de l'objectif utilisé (il cesse d'être réservé)

    @property
    def total_cost(self) -> Decimal:
        return sum((amount for _, amount in self.payments), ZERO)

    @property
    def installment_amount(self) -> Decimal | None:
        return self.payments[0][1] if len(self.payments) > 1 else None


def plan_for(option: Option, amount: Decimal, purchase_date: date) -> Plan:
    """Paiements d'un achat selon la façon de payer.

    En plusieurs fois : la première échéance tombe le jour de l'achat, puis chaque mois (ou semaine) ; intérêt simple
    annuel sur la durée, réparti en parts égales arrondies à l'unité supérieure (comme les dettes, étape 6).
    """
    if option.kind == INSTALLMENTS and option.count > 1:
        items = debts_calc.generate_schedule(
            capital=amount,
            rate_pct=option.rate_pct,
            start=purchase_date,
            first_due=purchase_date,
            count=option.count,
            frequency=option.frequency,
        )
        total = sum((i.amount for i in items), ZERO)
        return Plan(tuple((i.due_date, i.amount) for i in items), total - amount, ZERO)
    goal_used = min(option.goal_saved, amount) if option.kind == GOAL else ZERO
    return Plan(((purchase_date, amount),), ZERO, goal_used)


@dataclass(frozen=True)
class GoalFacts:
    id: object
    name: str
    remaining: Decimal
    days_left: int | None  # jours avant l'échéance de l'objectif, None sans échéance


@dataclass(frozen=True)
class GoalImpact:
    id: object
    name: str
    effort_before_horizon: Decimal  # ce qu'il faudrait mettre de côté d'ici l'horizon pour rester dans les temps
    fits_before: bool
    fits_after: bool


def goal_efforts(goals: list[GoalFacts], baseline: Baseline) -> list[tuple[GoalFacts, Decimal]]:
    """Part de chaque objectif à mettre de côté avant l'horizon : reste × (jours jusqu'à l'horizon / jours restants),
    arrondie à l'unité supérieure. Les objectifs sans échéance n'imposent rien (ils sont ignorés)."""
    result = []
    for goal in goals:
        if goal.days_left is None or goal.remaining <= 0:
            continue
        if goal.days_left <= 0:
            share = goal.remaining  # en retard : tout le reste est attendu
        else:
            ratio = Decimal(min(baseline.days_left, goal.days_left)) / Decimal(goal.days_left)
            share = ceil_unit(goal.remaining * ratio)
        result.append((goal, share))
    return result


def goal_impacts(
    efforts: list[tuple[GoalFacts, Decimal]], available_before: Decimal, available_after: Decimal
) -> list[GoalImpact]:
    """Les objectifs passent dans l'ordre reçu (priorité, puis échéance) : chacun « tient » si ce qui reste disponible
    couvre son effort après ceux qui le précèdent."""
    impacts = []
    left_before, left_after = available_before, available_after
    for goal, effort in efforts:
        fits_before = left_before >= effort
        fits_after = left_after >= effort
        left_before -= effort
        left_after -= effort
        impacts.append(GoalImpact(goal.id, goal.name, effort, fits_before, fits_after))
    return impacts


@dataclass(frozen=True)
class Factor:
    code: str
    value: str
    kind: str  # money | number | date | percent


def _money(code: str, value: Decimal) -> Factor:
    return Factor(code, str(value), "money")


@dataclass(frozen=True)
class ScenarioResult:
    timing: str  # IMMEDIATE | DEFERRED
    purchase_date: date
    plan: Plan
    paid_before_horizon: Decimal
    paid_after_horizon: Decimal
    available_after: Decimal
    per_day_after: Decimal
    projected_balance: Decimal
    assessment: str
    factors: tuple[Factor, ...]
    goals: tuple[GoalImpact, ...]
    # Paiement qui tombe APRÈS l'horizon : à préparer avec l'argent actuel (le prochain revenu étant inconnu).
    prepare_per_day: Decimal | None = None
    per_day_if_preparing: Decimal | None = None
    first_payment_after: date | None = None


def simulate(
    *,
    baseline: Baseline,
    amount: Decimal,
    purchase_date: date,
    option: Option,
    timing: str,
    essential: bool,
    average_daily_expense: Decimal,
    goal_efforts_list: list[tuple[GoalFacts, Decimal]],
) -> ScenarioResult:
    plan = plan_for(option, amount, purchase_date)
    before = [(d, a) for d, a in plan.payments if d < baseline.horizon]
    after = [(d, a) for d, a in plan.payments if d >= baseline.horizon]
    paid_before = sum((a for _, a in before), ZERO)
    paid_after = sum((a for _, a in after), ZERO)

    # L'argent d'un objectif utilisé pour l'achat cesse d'être réservé : il revient dans le disponible au moment où
    # il est dépensé. Effet net sur le disponible = −(prix − part de l'objectif). Jamais compté deux fois.
    released = plan.goal_used if before else ZERO
    available_after = baseline.available - paid_before + released
    per_day_after = per_day(available_after, baseline.days_left)
    projected = baseline.projected_balance - paid_before

    factors: list[Factor] = [
        _money("available_before", baseline.available),
        _money("paid_before_horizon", paid_before),
        _money("available_after", available_after),
        _money("per_day_after", per_day_after),
    ]
    if released > 0:
        factors.append(_money("goal_used", released))

    impacts = goal_impacts(goal_efforts_list, baseline.available, available_after)
    broken_goal = any(i.fits_before and not i.fits_after for i in impacts)

    tight_line = average_daily_expense * TIGHT_RATIO

    first_in_cycle = before[0][1] - released if before else ZERO
    if before and first_in_cycle > baseline.balance:
        assessment = IMPOSSIBLE
        factors.append(_money("balance", baseline.balance))
    elif available_after < 0:
        assessment = TO_PLAN if essential else DIFFICULT
    elif (average_daily_expense > 0 and per_day_after < tight_line and paid_before > 0) or broken_goal:
        assessment = TIGHT
    else:
        assessment = COMFORTABLE

    prepare = per_day_if = first_after = None
    if after:
        first_after, first_amount = after[0]
        if len(plan.payments) == 1:
            first_amount -= plan.goal_used  # payé (en partie) avec l'argent déjà mis de côté pour l'objectif
        days = max((first_after - baseline.as_of).days, 1)
        prepare = ceil_unit(first_amount / days) if first_amount > 0 else ZERO
        days_in_cycle = min(days, baseline.days_left)
        # Ce qu'il resterait par jour d'ici l'horizon en mettant de côté, chaque jour, la part à préparer.
        per_day_if = per_day(available_after - prepare * days_in_cycle, baseline.days_left)
        factors.append(_money("paid_after_horizon", paid_after))
        factors.append(_money("prepare_per_day", prepare))
        # Le prochain revenu (montant inconnu) pourra aider : au pire, la préparation rend le budget serré.
        preparing_is_tight = prepare > 0 and (
            per_day_if <= 0 or (average_daily_expense > 0 and per_day_if < tight_line)
        )
        if assessment == COMFORTABLE and preparing_is_tight:
            assessment = TIGHT

    if assessment == TIGHT and average_daily_expense > 0:
        factors.append(_money("average_daily_expense", ceil_unit(average_daily_expense)))

    return ScenarioResult(
        timing=timing,
        purchase_date=purchase_date,
        plan=plan,
        paid_before_horizon=paid_before,
        paid_after_horizon=paid_after,
        available_after=available_after,
        per_day_after=per_day_after,
        projected_balance=projected,
        assessment=assessment,
        factors=tuple(factors),
        goals=tuple(impacts),
        prepare_per_day=prepare,
        per_day_if_preparing=per_day_if,
        first_payment_after=first_after,
    )


def rank(assessment: str) -> int:
    """0 = confortable ... 3 = impossible : sert à comparer deux appréciations."""
    return _RANK[assessment]


def worse(a: str, b: str) -> bool:
    return rank(a) > rank(b)


def smallest_comfortable_spread(
    *,
    baseline: Baseline,
    amount: Decimal,
    purchase_date: date,
    essential: bool,
    average_daily_expense: Decimal,
    goal_efforts_list: list[tuple[GoalFacts, Decimal]],
) -> tuple[int, Decimal] | None:
    """Plus petit nombre d'échéances mensuelles SANS intérêt qui rend l'achat confortable (hypothèse : le vendeur
    accepte un paiement échelonné). Renvoie (nombre, montant de chaque échéance) ou None."""
    for count in SPREAD_CANDIDATES:
        result = simulate(
            baseline=baseline,
            amount=amount,
            purchase_date=purchase_date,
            option=Option(INSTALLMENTS, count=count),
            timing=IMMEDIATE,
            essential=essential,
            average_daily_expense=average_daily_expense,
            goal_efforts_list=goal_efforts_list,
        )
        if result.assessment == COMFORTABLE:
            return count, result.plan.payments[0][1]
    return None


# ---------------------------------------------------------------------------------------------------------
# Scénario d'économie (« et si je réduisais de 15 % mes dépenses d'alimentation ? »)
# ---------------------------------------------------------------------------------------------------------
SAVINGS_WINDOW_DAYS = 90  # la moyenne d'une catégorie se mesure sur les 3 derniers mois...
MIN_HISTORY_DAYS = 30  # ...et il faut au moins un mois d'historique pour donner un chiffre (cahier §5.4)


@dataclass(frozen=True)
class SavingsEstimate:
    sufficient_history: bool
    history_days: int
    window_days: int
    category_spent: Decimal  # dépenses de la catégorie sur la fenêtre
    monthly_average: Decimal  # ramenées à 30 jours
    monthly_saving: Decimal  # économie estimée par mois (arrondie à l'unité INFÉRIEURE : prudence)
    goals_months: list[tuple[object, str, Decimal, int]] = field(default_factory=list)  # (id, nom, reste, mois)
    purchase_months: int | None = None


def months_to_reach(amount: Decimal, monthly: Decimal) -> int | None:
    if amount <= 0:
        return 0
    if monthly <= 0:
        return None
    return int(ceil_unit(amount / monthly))


def estimate_savings(
    *,
    as_of: date,
    first_expense_date: date | None,
    category_spent: Decimal,
    reduction_pct: int,
    goals: list[tuple[object, str, Decimal]],
    purchase_amount: Decimal | None,
) -> SavingsEstimate:
    """Économie mensuelle estimée = moyenne mensuelle de la catégorie × pourcentage.

    La fenêtre est la plus courte entre 90 jours et l'historique réel de l'utilisateur, pour ne pas diluer la moyenne
    avec des jours où il n'utilisait pas encore beWise. Moins de 30 jours d'historique : aucun chiffre n'est donné.
    """
    history = (as_of - first_expense_date).days + 1 if first_expense_date is not None else 0
    window = min(SAVINGS_WINDOW_DAYS, max(history, 1))
    if history < MIN_HISTORY_DAYS:
        return SavingsEstimate(False, history, window, category_spent, ZERO, ZERO)

    monthly_average = floor_unit(category_spent / Decimal(window) * Decimal(30))
    monthly_saving = floor_unit(monthly_average * Decimal(reduction_pct) / Decimal(100))
    goals_months = []
    for goal_id, name, remaining in goals:
        months = months_to_reach(remaining, monthly_saving)
        if months is not None and remaining > 0:
            goals_months.append((goal_id, name, remaining, months))
    purchase_months = months_to_reach(purchase_amount, monthly_saving) if purchase_amount else None
    return SavingsEstimate(
        True, history, window, category_spent, monthly_average, monthly_saving, goals_months, purchase_months
    )
