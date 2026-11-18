import enum
import uuid
from datetime import date, datetime
from decimal import Decimal

from sqlalchemy import Boolean, CheckConstraint, Date, DateTime, Enum, ForeignKey, Index, Integer, Numeric, String, Uuid
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.core.clock import utcnow
from app.db.base import Base
from app.modules.categories.models import Category


class ChargeFrequency(str, enum.Enum):
    ONCE = "ONCE"  # échéance unique (ex. frais de scolarité)
    WEEKLY = "WEEKLY"
    MONTHLY = "MONTHLY"
    QUARTERLY = "QUARTERLY"
    YEARLY = "YEARLY"


class RecurringCharge(Base):
    """Une charge à payer régulièrement (loyer, abonnement...) ou une fois (échéance).

    `next_due_date` est la PROCHAINE échéance non traitée : payer ou passer une échéance la fait avancer.
    Ainsi une échéance payée n'est jamais comptée deux fois dans le budget.
    """

    __tablename__ = "recurring_charges"
    __table_args__ = (
        CheckConstraint("amount > 0", name="ck_recurring_charges_amount_positive"),
        Index("ix_recurring_charges_user_due", "user_id", "next_due_date"),
    )

    id: Mapped[uuid.UUID] = mapped_column(Uuid, primary_key=True, default=uuid.uuid4)
    user_id: Mapped[uuid.UUID] = mapped_column(Uuid, ForeignKey("users.id", ondelete="CASCADE"))
    name: Mapped[str] = mapped_column(String(60))
    amount: Mapped[Decimal] = mapped_column(Numeric(18, 2))
    # Texte en base (validé par l'API) : ajouter une fréquence ne demande aucune migration.
    frequency: Mapped[ChargeFrequency] = mapped_column(
        Enum(ChargeFrequency, name="charge_frequency", native_enum=False, length=12)
    )
    next_due_date: Mapped[date] = mapped_column(Date)
    # Jour du mois voulu (1-31). Sert à retomber sur le bon jour après un mois court :
    # un loyer du 31 passe au 28 février puis revient au 31 mars.
    anchor_day: Mapped[int] = mapped_column(Integer)
    category_id: Mapped[uuid.UUID | None] = mapped_column(
        Uuid, ForeignKey("categories.id", ondelete="SET NULL"), nullable=True
    )
    description: Mapped[str | None] = mapped_column(String(255), nullable=True)
    is_active: Mapped[bool] = mapped_column(Boolean, default=True)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow)
    updated_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow, onupdate=utcnow)
    deleted_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)

    category: Mapped[Category | None] = relationship(lazy="joined")
