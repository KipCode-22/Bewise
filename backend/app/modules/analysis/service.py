"""Analyse des comportements financiers (cahier §5.3, §4.2). Rien n'est enregistré ; les catégories essentielles ne
reçoivent jamais de piste d'économie ; chaque chiffre estimé est présenté comme une estimation."""
from datetime import date, timedelta
from decimal import Decimal

from sqlalchemy.orm import Session

from app.core.clock import utcnow
from app.core.config import settings
from app.core.exceptions import AppError
from app.modules.analysis import calculations as calc
from app.modules.analysis import repository
from app.modules.analysis.schemas import (
    AnalysisRead,
    AveragesRead,
    CategorySpendRead,
    HypothesisRead,
    MonthBlockRead,
    RecurringPatternRead,
    SavingOpportunityRead,
    SmallPurchasesRead,
    TrendRead,
    UnusualExpenseRead,
)
from app.modules.categories.essentials import ESSENTIAL_CODES
from app.modules.forecasts import calculations as forecasts_calc
from app.modules.forecasts import repository as forecasts_repo
from app.modules.profiles import repository as profiles_repo
from app.modules.simulator import repository as simulator_repo
from app.modules.transactions import repository as transactions_repo
from app.modules.users.models import User

ZERO = Decimal("0")
INVALID_AS_OF = "La date de référence est invalide."


def _reference(as_of: date | None) -> date:
    today = utcnow().date()
    reference = as_of or today
    if abs((reference - today).days) > 1:
        raise AppError(422, INVALID_AS_OF)
    return reference


def get_analysis(db: Session, user: User, as_of: date | None) -> AnalysisRead:
    reference = _reference(as_of)
    profile = profiles_repo.get_by_user_id(db, user.id)
    currency = profile.currency if profile else settings.default_currency

    first = simulator_repo.first_expense_date(db, user.id)
    history = (reference - first).days + 1 if first is not None else 0
    window = min(calc.WINDOW_DAYS, max(history, 1))
    hypotheses = [HypothesisRead(code="WINDOW_DAYS", value=str(window), kind="number")]

    empty = {
        "top_categories": [],
        "evolution": [],
        "expense_change_pct": None,
        "rising_categories": [],
        "recurring_patterns": [],
        "small_purchases": [],
        "unusual_expenses": [],
        "saving_opportunities": [],
    }
    if history < calc.MIN_HISTORY_DAYS:
        hypotheses.append(HypothesisRead(code="HISTORY_TOO_SHORT", value=str(calc.MIN_HISTORY_DAYS), kind="number"))
        return AnalysisRead(
            currency=currency,
            as_of=reference,
            sufficient_history=False,
            history_days=history,
            window_days=window,
            total_spent=None,
            averages=None,
            hypotheses=hypotheses,
            **empty,
        )

    date_from = reference - timedelta(days=window - 1)
    expenses = repository.expenses(db, user.id, date_from, reference)
    total = sum((e.amount for e in expenses), ZERO)

    blocks = []
    for index in range(max(window // 30, 1)):
        block_to = reference - timedelta(days=30 * index)
        block_from = block_to - timedelta(days=29)
        totals = transactions_repo.aggregate(db, user.id, block_from, block_to)
        blocks.append(calc.MonthBlock(block_from, block_to, totals.income_confirmed, totals.expense))
    ordered, change = calc.evolution(blocks)

    recent = forecasts_repo.variable_by_category(
        db, user.id, reference - timedelta(days=forecasts_calc.RECENT_DAYS - 1), reference
    )
    previous = forecasts_repo.variable_by_category(
        db, user.id, reference - timedelta(days=forecasts_calc.WINDOW_DAYS - 1),
        reference - timedelta(days=forecasts_calc.RECENT_DAYS),
    )
    trends = forecasts_calc.rising_categories(
        history=history, recent=recent, previous={cid: amount for cid, (_, _, amount) in previous.items()}
    )

    small = calc.small_repeated(expenses, window)
    hypotheses += [
        HypothesisRead(code="ESSENTIALS_PROTECTED"),
        HypothesisRead(code="ESTIMATE_NOT_GUARANTEED"),
    ]
    if small:
        hypotheses.append(HypothesisRead(code="SMALL_THRESHOLD", value=str(small[0].threshold), kind="money"))
    if history < forecasts_calc.SHORT_HISTORY_DAYS:
        hypotheses.append(HypothesisRead(code="TRENDS_NEED_60_DAYS"))

    avg = calc.averages(total, window)
    return AnalysisRead(
        currency=currency,
        as_of=reference,
        sufficient_history=True,
        history_days=history,
        window_days=window,
        total_spent=calc.round_unit(total),
        averages=AveragesRead(daily=avg.daily, weekly=avg.weekly, monthly=avg.monthly),
        top_categories=[
            CategorySpendRead(**vars(c)) for c in calc.top_categories(expenses, window, ESSENTIAL_CODES)
        ],
        evolution=[
            MonthBlockRead(date_from=b.date_from, date_to=b.date_to, income=b.income, expense=b.expense) for b in ordered
        ],
        expense_change_pct=change,
        rising_categories=[
            TrendRead(
                category_id=t.category_id,
                code=t.code,
                name=t.name,
                recent_monthly=t.recent_monthly,
                previous_monthly=t.previous_monthly,
                change_pct=t.change_pct,
            )
            for t in trends
        ],
        recurring_patterns=[RecurringPatternRead(**vars(p)) for p in calc.recurring_patterns(expenses)],
        small_purchases=[SmallPurchasesRead(**vars(s)) for s in small],
        unusual_expenses=[UnusualExpenseRead(**vars(u)) for u in calc.unusual_expenses(expenses, reference)],
        saving_opportunities=[
            SavingOpportunityRead(**vars(o)) for o in calc.saving_opportunities(expenses, window, ESSENTIAL_CODES)
        ],
        hypotheses=hypotheses,
    )
