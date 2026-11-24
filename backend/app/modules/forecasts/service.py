"""Prévisions (cahier §5.4, §6) : dépenses de la semaine et du mois, solde des 30 prochains jours, catégories en hausse
et capacité d'épargne. Rien n'est enregistré ; chaque réponse dit sa période, ses hypothèses et son incertitude.
"""
from datetime import date, timedelta
from decimal import Decimal

from sqlalchemy.orm import Session

from app.core.clock import utcnow
from app.core.config import settings
from app.core.exceptions import AppError
from app.modules.dashboard.calculations import month_bounds
from app.modules.debts import repository as debts_repo
from app.modules.debts import service as debts_service
from app.modules.debts.models import DebtDirection
from app.modules.forecasts import calculations as calc
from app.modules.forecasts import repository
from app.modules.forecasts.schemas import (
    BalanceForecastRead,
    CategoryTrendRead,
    CurvePointRead,
    ForecastRead,
    HypothesisRead,
    PeriodForecastRead,
    RangeRead,
    SavingsCapacityRead,
)
from app.modules.goals import repository as goals_repo
from app.modules.goals import service as goals_service
from app.modules.profiles import repository as profiles_repo
from app.modules.recurring import calculations as recurring_calc
from app.modules.recurring import repository as recurring_repo
from app.modules.simulator import repository as simulator_repo
from app.modules.transactions import repository as transactions_repo
from app.modules.transactions import service as transactions_service
from app.modules.users.models import User

ZERO = Decimal("0")
INVALID_AS_OF = "La date de référence est invalide."


def _reference(as_of: date | None) -> date:
    # Comme le tableau de bord : la date locale du téléphone, à un jour près de l'heure du serveur.
    today = utcnow().date()
    reference = as_of or today
    if abs((reference - today).days) > 1:
        raise AppError(422, INVALID_AS_OF)
    return reference


def _range(value: calc.Range) -> RangeRead:
    return RangeRead(low=value.low, mid=value.mid, high=value.high)


def _flows(db: Session, user: User, as_of: date, until: date) -> tuple[list[calc.Flow], list[calc.Flow]]:
    """(sorties prévues, entrées possibles) jusqu'à `until` inclus.

    Sorties : chaque échéance des charges récurrentes actives (une échéance manquée compte une fois, comme le budget)
    et chaque échéance non couverte des dettes. Entrées possibles : revenus attendus et remboursements qu'on vous doit.
    """
    horizon = until + timedelta(days=1)
    outflows: list[calc.Flow] = []
    for charge in recurring_repo.list_for_user(db, user.id, include_inactive=False):
        for day in recurring_calc.occurrences_before(
            next_due=charge.next_due_date,
            frequency=charge.frequency,
            anchor_day=charge.anchor_day,
            as_of=as_of,
            horizon=horizon,
        ):
            outflows.append(calc.Flow(day, -charge.amount))

    inflows: list[calc.Flow] = []
    for debt in debts_repo.list_for_user(db, user.id):
        state = debts_service.state(debt, as_of)
        if state.remaining_capital <= 0:
            continue
        for row in state.schedule:
            if row.remaining > 0 and row.due_date < horizon:
                if debt.direction == DebtDirection.OWED:
                    outflows.append(calc.Flow(row.due_date, -row.remaining))
                else:
                    inflows.append(calc.Flow(row.due_date, row.remaining))
    for day, amount in repository.expected_incomes(db, user.id, until):
        inflows.append(calc.Flow(day, amount))
    return outflows, inflows


def _scheduled_between(outflows: list[calc.Flow], as_of: date, first: date, last: date) -> Decimal:
    return -sum(
        (f.amount for f in outflows if first <= calc.place_overdue(f.day, as_of) <= last),
        ZERO,
    )


def get_forecast(db: Session, user: User, as_of: date | None) -> ForecastRead:
    reference = _reference(as_of)
    profile = profiles_repo.get_by_user_id(db, user.id)
    currency = profile.currency if profile else settings.default_currency

    first_expense = simulator_repo.first_expense_date(db, user.id)
    history = calc.history_days(reference, first_expense)
    window = min(calc.WINDOW_DAYS, max(history, 1))
    daily = repository.daily_variable(db, user.id, reference - timedelta(days=window - 1), reference)
    pace = calc.spending_pace(as_of=reference, first_expense=first_expense, daily=daily)

    hypotheses = [HypothesisRead(code="WINDOW_DAYS", value=str(window), kind="number")]
    if not pace.sufficient:
        hypotheses.append(HypothesisRead(code="HISTORY_TOO_SHORT", value=str(calc.MIN_HISTORY_DAYS), kind="number"))
        return ForecastRead(
            currency=currency,
            as_of=reference,
            sufficient_history=False,
            history_days=history,
            window_days=window,
            uncertainty=None,
            variability_pct=None,
            daily_average=None,
            week=None,
            month=None,
            balance=None,
            rising_categories=[],
            savings_capacity=None,
            hypotheses=hypotheses,
        )

    curve_end = reference + timedelta(days=calc.CURVE_DAYS)
    month_start, month_end = month_bounds(reference.year, reference.month)
    outflows, inflows = _flows(db, user, reference, max(curve_end, month_end))

    # --- Semaine : les 7 prochains jours ---
    week_from, week_to = reference + timedelta(days=1), reference + timedelta(days=7)
    week = calc.PeriodForecast(
        week_from,
        week_to,
        ZERO,
        calc.variable_range(pace, 7),
        _scheduled_between(outflows, reference, week_from, week_to),
    )

    # --- Mois en cours : déjà sorti + reste estimé + prévu ---
    already = transactions_repo.aggregate(db, user.id, month_start, reference).expense + repository.owed_payments(
        db, user.id, month_start, reference
    )
    month = calc.PeriodForecast(
        month_start,
        month_end,
        already,
        calc.variable_range(pace, (month_end - reference).days),
        _scheduled_between(outflows, reference, reference + timedelta(days=1), month_end),
    )

    # --- Solde des 30 prochains jours ---
    balance = transactions_service.balance(db, user).balance
    curve = calc.balance_curve(
        as_of=reference,
        balance=balance,
        pace=pace,
        outflows=[f for f in outflows if calc.place_overdue(f.day, reference) <= curve_end],
        expected_inflows=[f for f in inflows if calc.place_overdue(f.day, reference) <= curve_end],
    )

    # --- Catégories en hausse : 30 derniers jours contre les 60 précédents ---
    recent = repository.variable_by_category(db, user.id, reference - timedelta(days=calc.RECENT_DAYS - 1), reference)
    previous_raw = repository.variable_by_category(
        db, user.id, reference - timedelta(days=calc.WINDOW_DAYS - 1), reference - timedelta(days=calc.RECENT_DAYS)
    )
    trends = calc.rising_categories(
        history=history, recent=recent, previous={cid: amount for cid, (_, _, amount) in previous_raw.items()}
    )

    # --- Capacité d'épargne : blocs de 30 jours observés ---
    blocks = []
    for index in range(max(window // 30, 1)):
        block_to = reference - timedelta(days=30 * index)
        block_from = block_to - timedelta(days=29)
        totals = transactions_repo.aggregate(db, user.id, block_from, block_to)
        blocks.append(
            calc.MonthBlock(
                income=totals.income_confirmed,
                expense=totals.expense,
                debt_paid=repository.owed_payments(db, user.id, block_from, block_to),
            )
        )
    goals_effort = sum(
        (
            read.monthly_effort
            for read in (goals_service.to_read(g) for g in goals_repo.list_for_user(db, user.id, include_archived=False))
            if read.monthly_effort is not None
        ),
        ZERO,
    )
    capacity = calc.savings_capacity(blocks, goals_effort)

    # --- Hypothèses ---
    hypotheses += [
        HypothesisRead(code="UNCERTAINTY", value=pace.uncertainty),
        HypothesisRead(code="VARIABLE_ESTIMATED", value=str(calc.round_unit(pace.daily_average)), kind="money"),
        HypothesisRead(code="SCHEDULED_AT_DATE"),
        HypothesisRead(code="NO_EXPECTED_INCOME_IN_MAIN_CURVE"),
        HypothesisRead(code="DEBT_PAYMENTS_INCLUDED"),
    ]
    expected_total = sum((f.amount for f in inflows if calc.place_overdue(f.day, reference) <= curve_end), ZERO)
    if expected_total > 0:
        hypotheses.append(HypothesisRead(code="EXPECTED_INFLOWS", value=str(expected_total), kind="money"))
    next_income = profile.next_income_date if profile else None
    if next_income is not None and reference < next_income <= curve_end:
        expected_dates = {f.day for f in inflows}
        if next_income not in expected_dates:
            # La date du prochain revenu est connue, pas son montant : la courbe principale ne l'ajoute pas.
            hypotheses.append(
                HypothesisRead(code="NEXT_INCOME_AMOUNT_UNKNOWN", value=next_income.isoformat(), kind="date")
            )
    if len(blocks) < 2:
        hypotheses.append(HypothesisRead(code="SAVINGS_ONE_MONTH"))

    def period(value: calc.PeriodForecast) -> PeriodForecastRead:
        return PeriodForecastRead(
            date_from=value.date_from,
            date_to=value.date_to,
            already_spent=calc.round_unit(value.already_spent),
            variable=_range(value.variable),
            scheduled=calc.round_unit(value.scheduled),
            total=_range(value.total),
        )

    return ForecastRead(
        currency=currency,
        as_of=reference,
        sufficient_history=True,
        history_days=history,
        window_days=window,
        uncertainty=pace.uncertainty,
        variability_pct=round(float(pace.variability * 100), 1),
        daily_average=calc.round_unit(pace.daily_average),
        week=period(week),
        month=period(month),
        balance=BalanceForecastRead(
            start=curve.start,
            points=[
                CurvePointRead(date=p.day, low=p.low, mid=p.mid, high=p.high, with_expected=p.with_expected)
                for p in curve.points
            ],
            lowest_date=curve.lowest_day,
            lowest=curve.lowest,
            risk=curve.risk,
            risk_date=curve.risk_day,
        ),
        rising_categories=[
            CategoryTrendRead(
                category_id=t.category_id,
                code=t.code,
                name=t.name,
                recent_monthly=t.recent_monthly,
                previous_monthly=t.previous_monthly,
                change_pct=t.change_pct,
            )
            for t in trends
        ],
        savings_capacity=SavingsCapacityRead(
            income=capacity.income,
            expense=capacity.expense,
            debt_paid=capacity.debt_paid,
            monthly=_range(capacity.monthly),
            goals_monthly_effort=capacity.goals_monthly_effort,
            covers_goals=capacity.covers_goals,
        ),
        hypotheses=hypotheses,
    )
