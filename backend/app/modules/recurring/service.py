"""Règles métier des charges récurrentes.

Principe anti double comptage (cahier §10) : une charge n'est « à payer » que tant que son échéance
n'a pas été traitée. La traiter (la payer, ou la passer) fait avancer `next_due_date`. La payer crée en
plus la dépense correspondante, liée à la charge : le budget la voit alors comme une dépense payée,
et plus comme un engagement à venir.
"""
import uuid
from datetime import date, timedelta
from decimal import Decimal

from sqlalchemy.orm import Session

from app.core.clock import utcnow
from app.core.exceptions import AppError
from app.modules.recurring import calculations, repository
from app.modules.recurring.models import RecurringCharge
from app.modules.recurring.schemas import ChargeCreate, ChargeUpdate, OccurrenceRequest, PayRequest
from app.modules.transactions import service as transactions_service
from app.modules.transactions.models import Transaction, TransactionType
from app.modules.users.models import User

NOT_FOUND = "Charge introuvable."
DATE_RANGE = "La date d'échéance est trop éloignée."
OCCURRENCE_DONE = "Cette échéance a déjà été traitée."
INACTIVE = "Cette charge est suspendue ou terminée."


def _check_due_date(value: date) -> None:
    today = utcnow().date()
    if value < today - timedelta(days=366) or value > today + timedelta(days=366 * 5):
        raise AppError(422, DATE_RANGE)


def _get(db: Session, user: User, charge_id: uuid.UUID, *, lock: bool = False) -> RecurringCharge:
    charge = repository.get(db, user.id, charge_id, lock=lock)
    if charge is None:
        raise AppError(404, NOT_FOUND)  # 404 aussi pour la charge d'un autre : on ne révèle rien
    return charge


def list_charges(db: Session, user: User, include_inactive: bool) -> list[RecurringCharge]:
    return repository.list_for_user(db, user.id, include_inactive)


def get_charge(db: Session, user: User, charge_id: uuid.UUID) -> RecurringCharge:
    return _get(db, user, charge_id)


def create(db: Session, user: User, payload: ChargeCreate) -> RecurringCharge:
    _check_due_date(payload.next_due_date)
    transactions_service.ensure_usable_category(db, user.id, payload.category_id, TransactionType.EXPENSE)
    charge = RecurringCharge(
        user_id=user.id,
        name=payload.name,
        amount=payload.amount,
        frequency=payload.frequency,
        next_due_date=payload.next_due_date,
        anchor_day=payload.next_due_date.day,
        category_id=payload.category_id,
        description=payload.description or None,
        is_active=True,
    )
    db.add(charge)
    db.commit()
    db.refresh(charge)
    return charge


def update(db: Session, user: User, charge_id: uuid.UUID, payload: ChargeUpdate) -> RecurringCharge:
    charge = _get(db, user, charge_id)
    data = payload.model_dump(exclude_unset=True)

    for key, value in data.items():
        if value is None and key != "description":
            raise AppError(422, f"Le champ « {key} » ne peut pas être vide.")

    if "next_due_date" in data:
        _check_due_date(data["next_due_date"])
        charge.anchor_day = data["next_due_date"].day  # nouvelle date de référence pour les mois suivants
    if "category_id" in data:
        transactions_service.ensure_usable_category(db, user.id, data["category_id"], TransactionType.EXPENSE)

    for key, value in data.items():
        setattr(charge, key, (value or None) if key == "description" else value)
    db.commit()
    db.refresh(charge)
    return charge


def delete(db: Session, user: User, charge_id: uuid.UUID) -> None:
    charge = _get(db, user, charge_id)
    charge.deleted_at = utcnow()  # suppression logique : les dépenses déjà payées gardent leur lien
    db.commit()


def _ensure_current_occurrence(charge: RecurringCharge, occurrence_date: date) -> None:
    if not charge.is_active:
        raise AppError(409, INACTIVE)
    # L'application dit QUELLE échéance elle traite. Un deuxième appui, ou une nouvelle tentative
    # après un coupure réseau, désigne une échéance déjà traitée : refusé, donc jamais de doublon.
    if occurrence_date != charge.next_due_date:
        raise AppError(409, OCCURRENCE_DONE)


def _advance(charge: RecurringCharge) -> None:
    following = calculations.next_occurrence(charge.next_due_date, charge.frequency, charge.anchor_day)
    if following is None:
        charge.is_active = False  # échéance unique : terminée
    else:
        charge.next_due_date = following


def pay(db: Session, user: User, charge_id: uuid.UUID, payload: PayRequest) -> tuple[RecurringCharge, Transaction]:
    """Paie l'échéance en cours : crée la dépense et fait avancer la charge, en une seule transaction SQL."""
    charge = _get(db, user, charge_id, lock=True)
    _ensure_current_occurrence(charge, payload.occurrence_date)
    transaction = transactions_service.stage_expense(
        db,
        user,
        amount=payload.amount or charge.amount,
        occurred_on=payload.paid_on or utcnow().date(),
        category_id=charge.category_id,
        description=charge.name,
        recurring_charge_id=charge.id,
    )
    _advance(charge)
    db.commit()
    db.refresh(charge)
    db.refresh(transaction)
    return charge, transaction


def skip(db: Session, user: User, charge_id: uuid.UUID, payload: OccurrenceRequest) -> RecurringCharge:
    """Passe l'échéance sans créer de dépense (déjà payée hors application, ou annulée)."""
    charge = _get(db, user, charge_id, lock=True)
    _ensure_current_occurrence(charge, payload.occurrence_date)
    _advance(charge)
    db.commit()
    db.refresh(charge)
    return charge


def charges_due_total(db: Session, user_id: uuid.UUID, *, as_of: date, horizon: date) -> Decimal:
    """Total des charges actives à payer avant `horizon` : sert au budget du jour."""
    charges = repository.list_for_user(db, user_id, include_inactive=False)
    return calculations.total_due(charges, as_of=as_of, horizon=horizon)
