"""Règles métier des objectifs d'épargne.

Principe anti double comptage (cahier §10) : l'argent mis de côté reste dans le SOLDE (rien n'est sorti) mais
est retranché du BUDGET DISPONIBLE. Quand l'objectif est atteint et l'achat enregistré comme une dépense, on
archive l'objectif : sa réservation cesse de compter, et la dépense réduit le solde. Jamais les deux à la fois.
"""
import uuid
from datetime import timedelta
from decimal import Decimal

from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app.core.clock import utcnow
from app.core.exceptions import AppError
from app.modules.goals import calculations, repository
from app.modules.goals.models import ContributionKind, GoalContribution, GoalStatus, SavingsGoal
from app.modules.goals.schemas import ContributionCreate, GoalCreate, GoalDetail, GoalRead, GoalUpdate
from app.modules.transactions import service as transactions_service
from app.modules.users.models import User

NOT_FOUND = "Objectif introuvable."
DEADLINE_PAST = "L'échéance ne peut pas être dans le passé."
DEADLINE_FAR = "L'échéance est trop éloignée."
FUTURE_DATE = "La date d'une mise de côté ne peut pas être dans le futur."
ARCHIVED = "Cet objectif est archivé."
INSUFFICIENT = "Le solde disponible est insuffisant pour mettre cette somme de côté."
OVER_WITHDRAW = "Vous ne pouvez pas retirer plus que la somme mise de côté."
ALREADY_DELETED = "Cette mise de côté appartient à un objectif supprimé."


def _check_deadline(value) -> None:
    today = utcnow().date()
    if value < today - timedelta(days=1):  # un jour de tolérance (fuseau)
        raise AppError(422, DEADLINE_PAST)
    if value > today + timedelta(days=366 * 10):
        raise AppError(422, DEADLINE_FAR)


def _clean(text: str | None) -> str | None:
    return (text or "").strip() or None


def _progress(goal: SavingsGoal) -> calculations.GoalProgress:
    return calculations.compute_progress(
        target=goal.target_amount,
        saved=goal.saved_amount,
        deadline=goal.deadline,
        as_of=utcnow().date(),
    )


def to_read(goal: SavingsGoal) -> GoalRead:
    progress = _progress(goal)
    return GoalRead(
        id=goal.id,
        name=goal.name,
        target_amount=goal.target_amount,
        deadline=goal.deadline,
        priority=goal.priority,
        status=goal.status,
        description=goal.description,
        saved_amount=goal.saved_amount,
        remaining_amount=progress.remaining,
        progress_pct=progress.progress_pct,
        state=progress.state,
        days_left=progress.days_left,
        weekly_effort=progress.weekly_effort,
        monthly_effort=progress.monthly_effort,
    )


def to_detail(goal: SavingsGoal) -> GoalDetail:
    return GoalDetail(**to_read(goal).model_dump(), contributions=list(goal.contributions))


def _get(db: Session, user: User, goal_id: uuid.UUID, *, lock: bool = False) -> SavingsGoal:
    goal = repository.get(db, user.id, goal_id, lock=lock)
    if goal is None:
        raise AppError(404, NOT_FOUND)  # 404 aussi pour l'objectif d'un autre : on ne révèle rien
    return goal


def list_goals(db: Session, user: User, include_archived: bool) -> list[GoalRead]:
    return [to_read(goal) for goal in repository.list_for_user(db, user.id, include_archived)]


def get_goal(db: Session, user: User, goal_id: uuid.UUID) -> GoalDetail:
    return to_detail(_get(db, user, goal_id))


def create(db: Session, user: User, payload: GoalCreate) -> GoalDetail:
    if payload.deadline is not None:
        _check_deadline(payload.deadline)
    goal = SavingsGoal(
        user_id=user.id,
        name=payload.name,
        target_amount=payload.target_amount,
        deadline=payload.deadline,
        priority=payload.priority,
        status=GoalStatus.ACTIVE,
        description=_clean(payload.description),
    )
    db.add(goal)
    db.commit()
    db.refresh(goal)
    return to_detail(goal)


def update(db: Session, user: User, goal_id: uuid.UUID, payload: GoalUpdate) -> GoalDetail:
    goal = _get(db, user, goal_id)
    data = payload.model_dump(exclude_unset=True)

    for key, value in data.items():
        if value is None and key not in ("deadline", "description"):
            raise AppError(422, f"Le champ « {key} » ne peut pas être vide.")
    if data.get("deadline") is not None:
        _check_deadline(data["deadline"])
    if "description" in data:
        data["description"] = _clean(data["description"])

    for key, value in data.items():
        setattr(goal, key, value)
    db.commit()
    db.refresh(goal)
    return to_detail(goal)


def delete(db: Session, user: User, goal_id: uuid.UUID) -> None:
    goal = _get(db, user, goal_id)
    goal.deleted_at = utcnow()  # suppression logique : la réservation cesse aussitôt de compter
    db.commit()


def add_contribution(
    db: Session,
    user: User,
    goal_id: uuid.UUID,
    payload: ContributionCreate,
    idempotency_key: str | None,
) -> tuple[GoalDetail, bool]:
    """Renvoie (objectif, créée ?). Avec la même clé d'idempotence, la requête n'est exécutée qu'une fois."""
    key = (idempotency_key or "").strip() or None
    if key is not None:
        existing = repository.find_contribution_by_key(db, user.id, key)
        if existing is not None:
            goal = repository.get(db, user.id, existing.goal_id)
            if goal is None:
                raise AppError(409, ALREADY_DELETED)
            return to_detail(goal), False

    goal = _get(db, user, goal_id, lock=True)
    if goal.status != GoalStatus.ACTIVE:
        raise AppError(409, ARCHIVED)

    today = utcnow().date()
    contributed_on = payload.contributed_on or today
    if contributed_on > today + timedelta(days=1):
        raise AppError(422, FUTURE_DATE)

    if payload.kind == ContributionKind.ADD:
        # On ne peut pas mettre de côté de l'argent qu'on n'a pas : solde calculé - déjà réservé.
        available = transactions_service.balance(db, user).balance - repository.reserved_total(db, user.id)
        if payload.amount > available:
            raise AppError(422, INSUFFICIENT)
    elif payload.amount > goal.saved_amount:
        raise AppError(422, OVER_WITHDRAW)

    contribution = GoalContribution(
        goal_id=goal.id,
        user_id=user.id,
        kind=payload.kind,
        amount=payload.amount,
        contributed_on=contributed_on,
        note=_clean(payload.note),
        idempotency_key=key,
    )
    db.add(contribution)
    try:
        db.commit()
    except IntegrityError:
        # Deux requêtes identiques simultanées : la seconde retrouve la première.
        db.rollback()
        existing = repository.find_contribution_by_key(db, user.id, key) if key else None
        if existing is None:
            raise
        refreshed = repository.get(db, user.id, existing.goal_id)
        if refreshed is None:
            raise AppError(409, ALREADY_DELETED) from None
        return to_detail(refreshed), False
    db.refresh(goal)
    return to_detail(goal), True


def reserved_total(db: Session, user: User) -> Decimal:
    return repository.reserved_total(db, user.id)
