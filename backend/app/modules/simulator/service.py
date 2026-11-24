"""Simulateur de décision financière (cahier §5.2).

« Et si j'achète ? » : effet d'un achat sur le budget du jour, le solde prévu et les objectifs, en comparant un achat
immédiat et un achat différé, pour une à trois façons de payer. « Scénario d'économie » : ce que rapporterait une
réduction des dépenses d'une catégorie. Rien n'est enregistré ; les hypothèses sont toujours renvoyées et la décision
reste à l'utilisateur.
"""
import uuid
from datetime import date, timedelta
from decimal import Decimal

from sqlalchemy.orm import Session

from app.core.clock import utcnow
from app.core.config import settings
from app.core.exceptions import AppError
from app.modules.categories import repository as categories_repo
from app.modules.categories.essentials import is_essential
from app.modules.categories.models import Category, CategoryType
from app.modules.dashboard import service as dashboard_service
from app.modules.goals import calculations as goals_calc
from app.modules.goals import repository as goals_repo
from app.modules.goals import service as goals_service
from app.modules.goals.models import GoalStatus, SavingsGoal
from app.modules.profiles import repository as profiles_repo
from app.modules.simulator import calculations as calc
from app.modules.simulator import repository
from app.modules.simulator.schemas import (
    BaselineRead,
    FactorRead,
    GoalImpactRead,
    GoalMonthsRead,
    OptionResultRead,
    PurchaseOptionIn,
    PurchaseRequest,
    SavingsRead,
    SavingsRequest,
    ScenarioRead,
    SimulationRead,
    SuggestionRead,
)
from app.modules.transactions.schemas import CategoryBrief
from app.modules.users.models import User

ZERO = Decimal("0")
MAX_YEARS_AHEAD = 2
GOAL_SUGGESTION_DAYS = 90  # sans date d'achat différé lointaine, l'objectif proposé vise 3 mois

INVALID_AS_OF = "La date de référence est invalide."
DATE_PAST = "La date de l'achat ne peut pas être dans le passé."
DATE_FAR = "La date est trop éloignée."
INVALID_CATEGORY = "Catégorie invalide pour une dépense."
COUNT_REQUIRED = "Indiquez le nombre d'échéances (2 à 60)."
GOAL_REQUIRED = "Choisissez l'objectif qui paiera l'achat."
GOAL_INVALID = "Cet objectif n'existe pas ou n'est plus actif."
OPTION_FIELDS = "Ce champ ne s'applique pas à cette façon de payer."


def _reference(as_of: date | None) -> date:
    # Comme le tableau de bord : la date locale du téléphone, à un jour près de l'heure du serveur.
    today = utcnow().date()
    reference = as_of or today
    if abs((reference - today).days) > 1:
        raise AppError(422, INVALID_AS_OF)
    return reference


def _check_future_date(value: date, reference: date) -> None:
    if value < reference:
        raise AppError(422, DATE_PAST)
    if value > reference + timedelta(days=366 * MAX_YEARS_AHEAD):
        raise AppError(422, DATE_FAR)


def _expense_category(db: Session, user: User, category_id: uuid.UUID) -> Category:
    """Catégorie de dépense commune ou personnelle. Une catégorie désactivée reste utilisable pour une simulation."""
    category = categories_repo.get(db, category_id)
    if category is None or category.user_id not in (None, user.id) or category.type != CategoryType.EXPENSE:
        raise AppError(422, INVALID_CATEGORY)
    return category


def _brief(category: Category | None) -> CategoryBrief | None:
    if category is None:
        return None
    return CategoryBrief(id=category.id, code=category.code, name=category.name, is_common=category.user_id is None)


def _active_goal(db: Session, user: User, goal_id: uuid.UUID) -> SavingsGoal:
    goal = goals_repo.get(db, user.id, goal_id)
    if goal is None or goal.status != GoalStatus.ACTIVE:
        raise AppError(422, GOAL_INVALID)
    return goal


def _option(db: Session, user: User, raw: PurchaseOptionIn) -> tuple[calc.Option, SavingsGoal | None]:
    if raw.kind == calc.INSTALLMENTS:
        if raw.count is None:
            raise AppError(422, COUNT_REQUIRED)
        if raw.goal_id is not None:
            raise AppError(422, OPTION_FIELDS)
        return calc.Option(calc.INSTALLMENTS, raw.count, raw.frequency, raw.interest_rate_pct), None
    if raw.count is not None or raw.interest_rate_pct is not None:
        raise AppError(422, OPTION_FIELDS)
    if raw.kind == calc.GOAL:
        if raw.goal_id is None:
            raise AppError(422, GOAL_REQUIRED)
        goal = _active_goal(db, user, raw.goal_id)
        return calc.Option(calc.GOAL, goal_saved=goal.saved_amount), goal
    if raw.goal_id is not None:
        raise AppError(422, OPTION_FIELDS)
    return calc.Option(calc.CASH), None


def _factors(items) -> list[FactorRead]:
    return [FactorRead(code=f.code, value=f.value, kind=f.kind) for f in items]


def _scenario(result: calc.ScenarioResult) -> ScenarioRead:
    return ScenarioRead(
        timing=result.timing,
        purchase_date=result.purchase_date,
        paid_before_horizon=result.paid_before_horizon,
        paid_after_horizon=result.paid_after_horizon,
        available_after=result.available_after,
        per_day_after=result.per_day_after,
        projected_balance=result.projected_balance,
        assessment=result.assessment,
        factors=_factors(result.factors),
        goals=[
            GoalImpactRead(
                goal_id=g.id,
                name=g.name,
                effort_before_horizon=g.effort_before_horizon,
                fits_before=g.fits_before,
                fits_after=g.fits_after,
            )
            for g in result.goals
        ],
        prepare_per_day=result.prepare_per_day,
        per_day_if_preparing=result.per_day_if_preparing,
        first_payment_after=result.first_payment_after,
    )


def simulate_purchase(db: Session, user: User, payload: PurchaseRequest, as_of: date | None) -> SimulationRead:
    reference = _reference(as_of)
    purchase_date = payload.purchase_date or reference
    _check_future_date(purchase_date, reference)

    category = _expense_category(db, user, payload.category_id) if payload.category_id else None
    essential = payload.essential if payload.essential is not None else is_essential(category.code if category else None)
    options = [_option(db, user, raw) for raw in payload.options]

    inputs = dashboard_service.budget_inputs(db, user, reference)
    baseline = calc.Baseline(
        as_of=reference,
        horizon=inputs.horizon,
        balance=inputs.balance.balance,
        charges_due=inputs.charges_due,
        debts_due=inputs.debts_due,
        reserved=inputs.reserved,
    )
    deferred_date = payload.deferred_date or inputs.horizon
    _check_future_date(deferred_date, reference)
    average = dashboard_service.average_daily_expense(db, user, reference)

    # Objectifs actifs, dans l'ordre de priorité : ce qu'il faudrait leur consacrer d'ici l'horizon.
    active_goals = [goals_service.to_read(g) for g in goals_repo.list_for_user(db, user.id, include_archived=False)]
    efforts = calc.goal_efforts(
        [calc.GoalFacts(g.id, g.name, g.remaining_amount, g.days_left) for g in active_goals], baseline
    )

    def run(option: calc.Option, when: date, timing: str) -> calc.ScenarioResult:
        return calc.simulate(
            baseline=baseline,
            amount=payload.amount,
            purchase_date=when,
            option=option,
            timing=timing,
            essential=essential,
            average_daily_expense=average,
            goal_efforts_list=efforts,
        )

    results: list[OptionResultRead] = []
    immediate_results: list[calc.ScenarioResult] = []
    deferred_results: list[calc.ScenarioResult] = []
    for option, goal in options:
        immediate = run(option, purchase_date, calc.IMMEDIATE)
        deferred = run(option, deferred_date, calc.DEFERRED)
        immediate_results.append(immediate)
        deferred_results.append(deferred)
        plan = immediate.plan
        progress_after = None
        if goal is not None:
            saved_after = goal.saved_amount - plan.goal_used
            progress_after = round(min(float(saved_after / goal.target_amount * 100), 100.0), 1) if saved_after > 0 else 0.0
        results.append(
            OptionResultRead(
                kind=option.kind,
                count=len(plan.payments),
                frequency=option.frequency,
                interest_rate_pct=option.rate_pct,
                total_cost=plan.total_cost,
                interest=plan.interest,
                installment_amount=plan.installment_amount,
                goal_id=goal.id if goal else None,
                goal_name=goal.name if goal else None,
                goal_used=plan.goal_used,
                goal_progress_after=progress_after,
                immediate=_scenario(immediate),
                deferred=_scenario(deferred),
            )
        )

    suggestions = _suggestions(
        db=db,
        user=user,
        payload=payload,
        options=options,
        immediate_results=immediate_results,
        deferred_results=deferred_results,
        baseline=baseline,
        purchase_date=purchase_date,
        deferred_date=deferred_date,
        essential=essential,
        average=average,
        efforts=efforts,
        reference=reference,
    )

    hypotheses = [
        FactorRead(code="BALANCE_FROM_RECORDS", value=str(baseline.balance), kind="money"),
        FactorRead(
            code="HORIZON_NEXT_INCOME" if inputs.horizon == inputs.next_income_date else "HORIZON_30_DAYS",
            value=inputs.horizon.isoformat(),
            kind="date",
        ),
        FactorRead(code="COMMITMENTS_INCLUDED", value=str(baseline.charges_due + baseline.debts_due), kind="money"),
        FactorRead(code="AVERAGE_DAILY_EXPENSE", value=str(calc.ceil_unit(average)), kind="money"),
    ]
    if baseline.reserved > 0:
        hypotheses.append(FactorRead(code="RESERVED_KEPT", value=str(baseline.reserved), kind="money"))
    if inputs.balance.income_expected > 0:
        hypotheses.append(
            FactorRead(code="EXPECTED_INCOME_NOT_COUNTED", value=str(inputs.balance.income_expected), kind="money")
        )
    if any(o.kind == calc.INSTALLMENTS and o.rate_pct for o, _ in options):
        hypotheses.append(FactorRead(code="SIMPLE_INTEREST"))
    if any(r.paid_after_horizon > 0 for r in immediate_results + deferred_results):
        hypotheses.append(FactorRead(code="NEXT_INCOME_UNKNOWN"))
    if any(s.code == "SPREAD" for s in suggestions):
        hypotheses.append(FactorRead(code="SPREAD_NEEDS_SELLER"))

    return SimulationRead(
        currency=inputs.balance.currency,
        as_of=reference,
        horizon=inputs.horizon,
        horizon_is_next_income=inputs.horizon == inputs.next_income_date,
        name=payload.name,
        amount=payload.amount,
        essential=essential,
        category=_brief(category),
        deferred_date=deferred_date,
        baseline=BaselineRead(
            balance=baseline.balance,
            charges_due=baseline.charges_due,
            debts_due=baseline.debts_due,
            reserved=baseline.reserved,
            available=baseline.available,
            per_day=calc.per_day(baseline.available, baseline.days_left),
            days_left=baseline.days_left,
            projected_balance=baseline.projected_balance,
        ),
        average_daily_expense=calc.ceil_unit(average),
        options=results,
        suggestions=suggestions,
        hypotheses=hypotheses,
    )


def _suggestions(
    *,
    db: Session,
    user: User,
    payload: PurchaseRequest,
    options: list[tuple[calc.Option, SavingsGoal | None]],
    immediate_results: list[calc.ScenarioResult],
    deferred_results: list[calc.ScenarioResult],
    baseline: calc.Baseline,
    purchase_date: date,
    deferred_date: date,
    essential: bool,
    average: Decimal,
    efforts,
    reference: date,
) -> list[SuggestionRead]:
    """Pistes proposées seulement si aucune façon de payer n'est confortable tout de suite."""
    if any(r.assessment == calc.COMFORTABLE for r in immediate_results):
        return []
    best_now = min(immediate_results, key=lambda r: calc.rank(r.assessment))
    best_later = min(deferred_results, key=lambda r: calc.rank(r.assessment))
    items: list[SuggestionRead] = []

    if calc.worse(best_now.assessment, best_later.assessment):
        items.append(SuggestionRead(code="DEFER", date=deferred_date))

    spread = calc.smallest_comfortable_spread(
        baseline=baseline,
        amount=payload.amount,
        purchase_date=purchase_date,
        essential=essential,
        average_daily_expense=average,
        goal_efforts_list=efforts,
    )
    if spread is not None:
        items.append(SuggestionRead(code="SPREAD", count=spread[0], amount=spread[1]))

    chosen_goals = {goal.id for _, goal in options if goal is not None}
    candidates = [
        g
        for g in goals_repo.list_for_user(db, user.id, include_archived=False)
        if g.id not in chosen_goals and g.saved_amount >= payload.amount
    ]
    if candidates:
        goal = max(candidates, key=lambda g: g.saved_amount)
        items.append(SuggestionRead(code="USE_GOAL", goal_id=goal.id, goal_name=goal.name, amount=goal.saved_amount))

    target_date = deferred_date if (deferred_date - reference).days >= 14 else reference + timedelta(days=GOAL_SUGGESTION_DAYS)
    progress = goals_calc.compute_progress(target=payload.amount, saved=ZERO, deadline=target_date, as_of=reference)
    items.append(
        SuggestionRead(
            code="CREATE_GOAL",
            date=target_date,
            amount=payload.amount,
            weekly=progress.weekly_effort,
            monthly=progress.monthly_effort,
        )
    )
    return items


def simulate_savings(db: Session, user: User, payload: SavingsRequest, as_of: date | None) -> SavingsRead:
    reference = _reference(as_of)
    category = _expense_category(db, user, payload.category_id)
    first = repository.first_expense_date(db, user.id)

    history = (reference - first).days + 1 if first is not None else 0
    window = min(calc.SAVINGS_WINDOW_DAYS, max(history, 1))
    spent = repository.category_spent(db, user.id, category.id, reference - timedelta(days=window - 1), reference)

    goals = [
        (g.id, g.name, g.remaining_amount)
        for g in (goals_service.to_read(goal) for goal in goals_repo.list_for_user(db, user.id, include_archived=False))
        if g.remaining_amount > 0
    ]
    estimate = calc.estimate_savings(
        as_of=reference,
        first_expense_date=first,
        category_spent=spent,
        reduction_pct=payload.reduction_pct,
        goals=goals,
        purchase_amount=payload.purchase_amount,
    )
    profile = profiles_repo.get_by_user_id(db, user.id)
    currency = profile.currency if profile else settings.default_currency

    hypotheses = [
        FactorRead(code="AVERAGE_WINDOW_DAYS", value=str(estimate.window_days), kind="number"),
        FactorRead(code="ESTIMATE_NOT_GUARANTEED"),
    ]
    if estimate.sufficient_history:
        hypotheses.append(FactorRead(code="SAVING_SET_ASIDE"))
    else:
        hypotheses.append(FactorRead(code="HISTORY_TOO_SHORT", value=str(calc.MIN_HISTORY_DAYS), kind="number"))

    return SavingsRead(
        currency=currency,
        as_of=reference,
        category=_brief(category),
        essential=is_essential(category.code),
        reduction_pct=payload.reduction_pct,
        sufficient_history=estimate.sufficient_history,
        history_days=estimate.history_days,
        window_days=estimate.window_days,
        category_spent=estimate.category_spent,
        monthly_average=estimate.monthly_average,
        monthly_saving=estimate.monthly_saving,
        goals=[
            GoalMonthsRead(goal_id=gid, name=name, remaining=remaining, months=months)
            for gid, name, remaining, months in estimate.goals_months
        ],
        purchase_amount=payload.purchase_amount,
        purchase_months=estimate.purchase_months,
        hypotheses=hypotheses,
    )
