from dataclasses import dataclass
from datetime import date, timedelta
from decimal import Decimal

from sqlalchemy.orm import Session

from app.core.clock import utcnow
from app.core.exceptions import AppError
from app.modules.dashboard import calculations, repository
from app.modules.dashboard.schemas import (
    BalanceRead,
    BudgetAssumptions,
    BudgetRead,
    CategoryShare,
    Comparison,
    DailyPoint,
    DashboardRead,
    MonthTotals,
    PeriodRead,
    PreviousMonth,
)
from app.modules.debts import service as debts_service
from app.modules.goals import service as goals_service
from app.modules.profiles import repository as profiles_repo
from app.modules.recurring import service as recurring_service
from app.modules.transactions import repository as transactions_repo
from app.modules.transactions import service as transactions_service
from app.modules.transactions.models import TransactionType
from app.modules.users.models import User

INVALID_AS_OF = "La date de référence est invalide."
INVALID_MONTH = "Ce mois n'est pas encore commencé."

ZERO = Decimal("0")
FALLBACK_HORIZON_DAYS = 30  # sans date de prochain revenu, on regarde les 30 prochains jours


@dataclass(frozen=True)
class BudgetInputs:
    """Tout ce qui entre dans le budget du jour, à une date de référence. Utilisé par le tableau de bord, les
    alertes et le simulateur : un seul calcul, donc aucune contradiction possible entre les écrans."""

    balance: BalanceRead
    next_income_date: date | None
    next_income_from_payday: bool
    horizon: date  # prochain revenu (s'il est connu et pas dépassé), sinon dans 30 jours
    charges_due: Decimal
    debts_due: Decimal
    reserved: Decimal


def budget_inputs(db: Session, user: User, reference: date) -> BudgetInputs:
    profile = profiles_repo.get_by_user_id(db, user.id)
    next_income = profile.next_income_date if profile else None
    from_payday = False
    # Salarié avec un jour de paie (cahier §3.2) : une date passée ou absente est remplacée par la prochaine paie.
    if profile is not None and profile.payday and (next_income is None or next_income < reference):
        next_income = calculations.next_payday(reference, profile.payday)
        from_payday = True
    # Charges et échéances à payer avant le prochain revenu (ou dans les 30 jours si on ne le connaît pas).
    horizon = (
        next_income
        if next_income is not None and next_income >= reference
        else reference + timedelta(days=FALLBACK_HORIZON_DAYS)
    )
    return BudgetInputs(
        balance=transactions_service.balance(db, user),
        next_income_date=next_income,
        next_income_from_payday=from_payday,
        horizon=horizon,
        charges_due=recurring_service.charges_due_total(db, user.id, as_of=reference, horizon=horizon),
        debts_due=debts_service.debts_due_total(db, user.id, as_of=reference, horizon=horizon),
        reserved=goals_service.reserved_total(db, user),
    )


AVERAGE_WINDOW_DAYS = calculations.AVERAGE_WINDOW_DAYS


def average_daily_expense(db: Session, user: User, reference: date) -> Decimal:
    """Dépense quotidienne moyenne des 30 derniers jours (dépenses confirmées seulement)."""
    spent = transactions_repo.aggregate(
        db, user.id, reference - timedelta(days=AVERAGE_WINDOW_DAYS - 1), reference
    ).expense
    return spent / AVERAGE_WINDOW_DAYS


def _label(year: int, month: int) -> str:
    return f"{year:04d}-{month:02d}"


def get_dashboard(db: Session, user: User, month: str | None, as_of: date | None) -> DashboardRead:
    # Le mobile envoie sa date locale (as_of) : minuit n'arrive pas au même moment pour tout le monde.
    # On tolère un jour d'écart avec l'heure du serveur, pas davantage.
    today = utcnow().date()
    reference = as_of or today
    if abs((reference - today).days) > 1:
        raise AppError(422, INVALID_AS_OF)

    year, mon = (reference.year, reference.month) if month is None else (int(month[:4]), int(month[5:7]))
    if (year, mon) > (reference.year, reference.month):
        raise AppError(422, INVALID_MONTH)

    date_from, date_to = calculations.month_bounds(year, mon)
    prev_year, prev_mon = calculations.previous_month(year, mon)
    prev_from, prev_to = calculations.month_bounds(prev_year, prev_mon)

    inputs = budget_inputs(db, user, reference)
    balance = inputs.balance
    totals = transactions_repo.aggregate(db, user.id, date_from, date_to)
    previous = transactions_repo.aggregate(db, user.id, prev_from, prev_to)

    categories = [
        CategoryShare(
            category_id=row.category_id,
            code=row.code,
            name=row.name,
            is_common=row.is_common,
            amount=row.amount,
            share_pct=calculations.share_pct(row.amount, totals.expense),
        )
        for row in repository.expense_by_category(db, user.id, date_from, date_to)
    ]

    # Une ligne par jour (zéro si rien ce jour-là) : le graphique n'a ainsi aucun « trou ».
    # Pour le mois en cours, on s'arrête à la date de référence (pas de jours futurs).
    daily: list[DailyPoint] = []
    last_day = min(date_to, reference)
    if last_day >= date_from:
        by_day = repository.daily_totals(db, user.id, date_from, last_day)
        day = date_from
        while day <= last_day:
            daily.append(
                DailyPoint(
                    date=day,
                    income=by_day.get((day, TransactionType.INCOME), ZERO),
                    expense=by_day.get((day, TransactionType.EXPENSE), ZERO),
                )
            )
            day += timedelta(days=1)

    next_income, horizon = inputs.next_income_date, inputs.horizon
    charges_due, debts_due, reserved = inputs.charges_due, inputs.debts_due, inputs.reserved
    budget = calculations.compute_budget(
        balance=balance.balance,
        charges_due=charges_due,
        debts_due=debts_due,
        reserved=reserved,
        next_income_date=next_income,
        as_of=reference,
    )

    return DashboardRead(
        currency=balance.currency,
        period=PeriodRead(month=_label(year, mon), date_from=date_from, date_to=date_to),
        balance=balance,
        month=MonthTotals(
            income_confirmed=totals.income_confirmed,
            income_expected=totals.income_expected,
            expense=totals.expense,
            net=totals.income_confirmed - totals.expense,
            count=totals.count,
        ),
        comparison=Comparison(
            previous=PreviousMonth(
                month=_label(prev_year, prev_mon),
                income_confirmed=previous.income_confirmed,
                expense=previous.expense,
            ),
            expense_change_pct=calculations.change_pct(totals.expense, previous.expense),
            income_change_pct=calculations.change_pct(totals.income_confirmed, previous.income_confirmed),
        ),
        expense_by_category=categories,
        daily=daily,
        budget=BudgetRead(
            status=budget.status,
            available=budget.available,
            per_day=budget.per_day,
            days_left=budget.days_left,
            next_income_date=next_income,
            assumptions=BudgetAssumptions(
                balance=balance.balance,
                charges_due=charges_due,
                charges_until=horizon,
                reserved=reserved,
                debts_due=debts_due,
                charges_included=True,
                reserved_included=True,
                debts_included=True,
                next_income_from_payday=inputs.next_income_from_payday,
            ),
        ),
        debts=debts_service.summary(db, user.id, as_of=reference, month=(date_from, date_to)),
    )

