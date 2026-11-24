from datetime import date
from decimal import Decimal

from sqlalchemy import select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app.core.clock import utcnow
from app.modules.admin import settings as admin_settings
from app.modules.alerts import calculations as calc
from app.modules.alerts.models import AlertDismissal
from app.modules.alerts.schemas import AlertRead, FactorRead
from app.modules.dashboard import service as dashboard_service
from app.modules.debts import repository as debts_repository
from app.modules.debts import service as debts_service
from app.modules.debts.models import DebtDirection
from app.modules.goals import repository as goals_repository
from app.modules.goals import service as goals_service
from app.modules.recurring import repository as recurring_repository
from app.modules.users.models import User


def _dismissed_keys(db: Session, user: User) -> set[str]:
    return set(db.scalars(select(AlertDismissal.key).where(AlertDismissal.user_id == user.id)).all())


def list_alerts(db: Session, user: User, as_of: date | None, include_dismissed: bool) -> list[AlertRead]:
    # Le budget vient du MÊME calcul que le tableau de bord : une alerte ne peut pas contredire ce que
    # l'utilisateur voit à l'écran. (Cet appel valide aussi la date de référence : tolérance d'un jour.)
    dashboard = dashboard_service.get_dashboard(db, user, None, as_of)
    reference = as_of or utcnow().date()
    budget = dashboard.budget

    average_daily_expense = dashboard_service.average_daily_expense(db, user, reference)

    charges = [
        calc.ChargeFacts(id=c.id, name=c.name, amount=c.amount, next_due_date=c.next_due_date)
        for c in recurring_repository.list_for_user(db, user.id, include_inactive=False)
    ]
    goals = []
    for goal in goals_repository.list_for_user(db, user.id, include_archived=False):
        read = goals_service.to_read(goal)
        goals.append(
            calc.GoalFacts(
                id=read.id,
                name=read.name,
                target=read.target_amount,
                saved=read.saved_amount,
                remaining=read.remaining_amount,
                deadline=read.deadline,
                progress_pct=read.progress_pct,
                state=read.state,
                days_left=read.days_left,
            )
        )

    debts = []
    for debt in debts_repository.list_for_user(db, user.id):
        s = debts_service.state(debt, reference)
        debts.append(
            calc.DebtFacts(
                id=debt.id,
                counterparty=debt.counterparty,
                lent=debt.direction == DebtDirection.LENT,
                remaining_capital=s.remaining_capital,
                overdue_amount=s.overdue_amount,
                oldest_overdue_date=s.oldest_overdue_date,
                next_due_date=s.next_due_date,
                next_due_amount=s.next_due_amount,
            )
        )

    # Seuils choisis par l'administrateur (paramètres généraux), sinon les valeurs par défaut.
    values = admin_settings.get_all(db)
    thresholds = calc.Thresholds(
        charge_due_soon_days=values["charge_due_soon_days"],
        debt_due_soon_days=values["debt_due_soon_days"],
        low_budget_ratio=Decimal(values["low_budget_ratio_pct"]) / 100,
        goal_risk_days=values["goal_risk_days"],
    )
    items = calc.compute_alerts(
        as_of=reference,
        budget=calc.BudgetFacts(
            balance=dashboard.balance.balance,
            charges_due=budget.assumptions.charges_due,
            reserved=budget.assumptions.reserved,
            available=budget.available,
            status=budget.status,
            per_day=budget.per_day,
            days_left=budget.days_left,
            next_income_date=budget.next_income_date,
            debts_due=budget.assumptions.debts_due,
        ),
        average_daily_expense=average_daily_expense,
        charges=charges,
        goals=goals,
        debts=debts,
        thresholds=thresholds,
    )

    dismissed = _dismissed_keys(db, user)
    return [
        AlertRead(
            key=item.key,
            type=item.type,
            severity=item.severity,
            subject_id=item.subject_id,
            subject_name=item.subject_name,
            amount=item.amount,
            days=item.days,
            date=item.date,
            factors=[FactorRead(code=f.code, value=f.value, kind=f.kind) for f in item.factors],
            dismissed=item.key in dismissed,
        )
        for item in items
        if include_dismissed or item.key not in dismissed
    ]


def dismiss(db: Session, user: User, key: str) -> None:
    """Masque une alerte. Répéter la demande ne change rien (idempotent)."""
    if key in _dismissed_keys(db, user):
        return
    db.add(AlertDismissal(user_id=user.id, key=key))
    try:
        db.commit()
    except IntegrityError:  # deux demandes simultanées : l'autre a déjà masqué
        db.rollback()
