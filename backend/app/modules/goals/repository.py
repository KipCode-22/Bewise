import uuid
from decimal import Decimal

from sqlalchemy import case, func, select
from sqlalchemy.orm import Session

from app.modules.goals.models import ContributionKind, GoalContribution, GoalPriority, GoalStatus, SavingsGoal


def list_for_user(db: Session, user_id: uuid.UUID, include_archived: bool) -> list[SavingsGoal]:
    stmt = select(SavingsGoal).where(SavingsGoal.user_id == user_id, SavingsGoal.deleted_at.is_(None))
    if not include_archived:
        stmt = stmt.where(SavingsGoal.status == GoalStatus.ACTIVE)
    priority_rank = case(
        (SavingsGoal.priority == GoalPriority.HIGH, 0),
        (SavingsGoal.priority == GoalPriority.MEDIUM, 1),
        else_=2,
    )
    # Actifs d'abord, puis priorité, puis échéance la plus proche (sans échéance en dernier).
    stmt = stmt.order_by(
        case((SavingsGoal.status == GoalStatus.ACTIVE, 0), else_=1),
        priority_rank,
        SavingsGoal.deadline.is_(None),
        SavingsGoal.deadline,
        SavingsGoal.created_at,
    )
    return list(db.scalars(stmt).all())


def get(db: Session, user_id: uuid.UUID, goal_id: uuid.UUID, *, lock: bool = False) -> SavingsGoal | None:
    stmt = select(SavingsGoal).where(
        SavingsGoal.id == goal_id, SavingsGoal.user_id == user_id, SavingsGoal.deleted_at.is_(None)
    )
    if lock:
        stmt = stmt.with_for_update()  # sérialise les contributions simultanées sur un même objectif
    return db.scalar(stmt)


def reserved_total(db: Session, user_id: uuid.UUID) -> Decimal:
    """Somme réservée par les objectifs ACTIFS : c'est elle qui est retranchée du budget disponible."""
    signed = case((GoalContribution.kind == ContributionKind.ADD, GoalContribution.amount), else_=-GoalContribution.amount)
    stmt = (
        select(func.sum(signed))
        .select_from(GoalContribution)
        .join(SavingsGoal, GoalContribution.goal_id == SavingsGoal.id)
        .where(
            SavingsGoal.user_id == user_id,
            SavingsGoal.deleted_at.is_(None),
            SavingsGoal.status == GoalStatus.ACTIVE,
        )
    )
    total = db.scalar(stmt)
    return Decimal(str(total)) if total is not None else Decimal("0")


def find_contribution_by_key(db: Session, user_id: uuid.UUID, key: str) -> GoalContribution | None:
    return db.scalar(
        select(GoalContribution).where(GoalContribution.user_id == user_id, GoalContribution.idempotency_key == key)
    )
