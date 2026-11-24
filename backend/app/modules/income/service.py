"""Revenus irréguliers (cahier §5.5) et plan d'épargne compatible avec les revenus (cahier §5.6).

Rien n'est enregistré : les propositions (réserve, nouvelles échéances d'objectifs) ne sont appliquées que si
l'utilisateur les accepte, par les routes habituelles (créer un objectif, modifier une échéance).
"""
from datetime import date, timedelta
from decimal import Decimal

from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app.core.clock import utcnow
from app.core.config import settings
from app.core.exceptions import AppError
from app.modules.analysis.calculations import normalize_label
from app.modules.categories.essentials import ESSENTIAL_CODES
from app.modules.debts import calculations as debts_calc
from app.modules.debts import repository as debts_repo
from app.modules.debts import service as debts_service
from app.modules.debts.models import DebtDirection, RepaymentMode
from app.modules.forecasts import repository as forecasts_repo
from app.modules.goals import repository as goals_repo
from app.modules.goals import service as goals_service
from app.modules.income import calculations as calc
from app.modules.income.schemas import (
    EssentialItemRead,
    GoalPlanRead,
    GoalProposalRead,
    HypothesisRead,
    IncomeInsightsRead,
    IncomeMonthRead,
    ReserveRead,
)
from app.modules.profiles import repository as profiles_repo
from app.modules.recurring import repository as recurring_repo
from app.modules.transactions.models import Transaction, TransactionStatus, TransactionType
from app.modules.users.models import User

ZERO = Decimal("0")
INVALID_AS_OF = "La date de référence est invalide."
RESERVE_WORDS = ("reserve", "securite", "urgence", "emergency", "safety", "imprevu")
PRIORITY_RANK = {"HIGH": 0, "MEDIUM": 1, "LOW": 2}


def _reference(as_of: date | None) -> date:
    today = utcnow().date()
    reference = as_of or today
    if abs((reference - today).days) > 1:
        raise AppError(422, INVALID_AS_OF)
    return reference


def _first_confirmed(db: Session, user: User) -> date | None:
    return db.scalar(
        select(func.min(Transaction.occurred_on)).where(
            Transaction.user_id == user.id,
            Transaction.deleted_at.is_(None),
            Transaction.status == TransactionStatus.CONFIRMED,
        )
    )


def _income_block(db: Session, user: User, date_from: date, date_to: date) -> calc.IncomeMonth:
    total, count = db.execute(
        select(func.coalesce(func.sum(Transaction.amount), 0), func.count(Transaction.id)).where(
            Transaction.user_id == user.id,
            Transaction.deleted_at.is_(None),
            Transaction.type == TransactionType.INCOME,
            Transaction.status == TransactionStatus.CONFIRMED,
            Transaction.occurred_on >= date_from,
            Transaction.occurred_on <= date_to,
        )
    ).one()
    return calc.IncomeMonth(date_from, date_to, Decimal(str(total)), int(count))


def _essentials(db: Session, user: User, reference: date, window: int) -> list[tuple[str, str, str | None, Decimal]]:
    items: list[tuple[str, str, str | None, Decimal]] = []
    for charge in recurring_repo.list_for_user(db, user.id, include_inactive=False):
        code = charge.category.code if charge.category else None
        if code in ESSENTIAL_CODES:
            monthly = calc.monthly_equivalent(charge.amount, charge.frequency.value)
            if monthly > 0:
                items.append(("CHARGE", charge.name, code, monthly))
    for debt in debts_repo.list_for_user(db, user.id, DebtDirection.OWED):
        state = debts_service.state(debt, reference)
        if state.remaining_capital <= 0 or debt.repayment_mode != RepaymentMode.INSTALLMENTS:
            continue
        installments = [debts_calc.Installment(i.seq, i.due_date, i.amount) for i in debt.installments]
        minimum = debts_calc.monthly_minimum(installments, state.remaining_capital)
        if minimum > 0:
            items.append(("DEBT", debt.counterparty, None, minimum))
    if window >= calc.MIN_HISTORY_DAYS:
        spent = forecasts_repo.variable_by_category(db, user.id, reference - timedelta(days=window - 1), reference)
        for _, (code, name, amount) in spent.items():
            if code in ESSENTIAL_CODES and amount > 0:
                items.append(("SPENDING", name or code, code, amount / window * 30))
    return items


def get_insights(db: Session, user: User, as_of: date | None) -> IncomeInsightsRead:
    reference_day = _reference(as_of)
    profile = profiles_repo.get_by_user_id(db, user.id)
    currency = profile.currency if profile else settings.default_currency
    declared = profile.usual_income if profile and profile.usual_income else None

    first = _first_confirmed(db, user)
    history = (reference_day - first).days + 1 if first is not None else 0
    sufficient = history >= calc.MIN_HISTORY_DAYS
    window = min(history, calc.BLOCK_DAYS * calc.MAX_BLOCKS)
    hypotheses: list[HypothesisRead] = []

    months: list[calc.IncomeMonth] = []
    income = None
    if sufficient:
        months = [_income_block(db, user, f, t) for f, t in calc.blocks(reference_day, history)]
        if sum((m.total for m in months), ZERO) > 0:
            income = calc.income_profile(months)
        hypotheses.append(HypothesisRead(code="MONTHS_OBSERVED", value=str(len(months)), kind="number"))

    reference = income.reference if income else None
    from_declared = False
    if reference is None and declared is not None:
        reference, from_declared = calc.round_unit(declared), True
        hypotheses.append(HypothesisRead(code="REFERENCE_FROM_DECLARED", value=str(declared), kind="money"))
    elif income is not None:
        hypotheses.append(HypothesisRead(code="REFERENCE_RULE"))

    essential_items = _essentials(db, user, reference_day, window)
    essentials = calc.prioritize(essential_items, reference or ZERO)
    essential_monthly = calc.round_unit(sum((i[3] for i in essential_items), ZERO))
    hypotheses.append(HypothesisRead(code="ESSENTIALS_FIRST"))

    reserve = goal_plan = daily = None
    low_income = False
    if reference is not None:
        daily = calc.floor_unit(max(reference - essential_monthly, ZERO) / 30)
        last_month = months[0].total if months else ZERO
        low_income = bool(months) and last_month < reference * calc.LOW_INCOME_RATIO

        active_goals = goals_repo.list_for_user(db, user.id, include_archived=False)
        reserve_goal = next(
            (g for g in active_goals if any(word in normalize_label(g.name) for word in RESERVE_WORDS)), None
        )
        r = calc.reserve(
            essential_monthly,
            income.regularity if income else calc.VARIABLE,
            reserve_goal.saved_amount if reserve_goal else ZERO,
            last_month,
            reference,
        )
        reserve = ReserveRead(
            target=r.target,
            months=r.months,
            current=r.current,
            surplus_last_month=r.surplus_last_month,
            suggested_monthly=r.suggested_monthly,
            goal_id=reserve_goal.id if reserve_goal else None,
        )
        hypotheses.append(HypothesisRead(code="RESERVE_MONTHS", value=str(r.months), kind="number"))

        facts = []
        for goal in active_goals:
            read = goals_service.to_read(goal)
            facts.append(
                calc.GoalFacts(
                    read.id,
                    read.name,
                    PRIORITY_RANK.get(read.priority.value, 1),
                    read.remaining_amount,
                    read.monthly_effort,
                    read.deadline,
                )
            )
        plan = calc.goal_plan(facts, reference - essential_monthly, reference_day)
        goal_plan = GoalPlanRead(
            capacity=plan.capacity,
            required=plan.required,
            fits=plan.fits,
            proposals=[
                GoalProposalRead(
                    goal_id=p.id,
                    name=p.name,
                    current_deadline=p.current_deadline,
                    current_monthly=p.current_monthly,
                    proposed_deadline=p.proposed_deadline,
                    proposed_monthly=p.proposed_monthly,
                )
                for p in plan.proposals
            ],
        )
        hypotheses.append(HypothesisRead(code="GOALS_NEED_CONSENT"))
    else:
        hypotheses.append(HypothesisRead(code="HISTORY_TOO_SHORT", value=str(calc.MIN_HISTORY_DAYS), kind="number"))

    return IncomeInsightsRead(
        currency=currency,
        as_of=reference_day,
        situation=profile.situation.value if profile and profile.situation else None,
        income_frequency=profile.income_frequency if profile else None,
        usual_income=declared,
        payday=profile.payday if profile else None,
        income_sources=profile.income_sources_list if profile else [],
        sufficient_history=sufficient and income is not None,
        reference_from_declared=from_declared,
        months=[IncomeMonthRead(date_from=m.date_from, date_to=m.date_to, total=m.total, entries=m.entries) for m in months],
        average=income.average if income else None,
        reference=reference,
        lowest=income.lowest if income else None,
        highest=income.highest if income else None,
        regularity=income.regularity if income else None,
        variability_pct=round(float(income.variability * 100), 1) if income else None,
        entries_per_month=income.entries_per_month if income else None,
        low_income_period=low_income,
        essentials=[
            EssentialItemRead(kind=e.kind, label=e.label, code=e.code, monthly=e.monthly, covered=e.covered)
            for e in essentials
        ],
        essential_monthly=essential_monthly,
        reference_daily_budget=daily,
        reserve=reserve,
        goal_plan=goal_plan,
        hypotheses=hypotheses,
    )
