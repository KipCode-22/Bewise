import enum
import uuid
from datetime import date, datetime
from decimal import Decimal

from sqlalchemy import (
    CheckConstraint,
    Date,
    DateTime,
    Enum,
    ForeignKey,
    Index,
    Numeric,
    String,
    UniqueConstraint,
    Uuid,
)
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.core.clock import utcnow
from app.db.base import Base
from app.modules.categories.models import Category


class TransactionType(str, enum.Enum):
    EXPENSE = "EXPENSE"
    INCOME = "INCOME"


class TransactionStatus(str, enum.Enum):
    """CONFIRMED : l'opération a eu lieu et compte dans le solde.
    EXPECTED  : revenu attendu, pas encore reçu : il NE compte PAS dans le solde (cahier §11)."""

    CONFIRMED = "CONFIRMED"
    EXPECTED = "EXPECTED"


class PaymentMethod(str, enum.Enum):
    CASH = "CASH"
    MOBILE_MONEY = "MOBILE_MONEY"
    BANK = "BANK"
    CARD = "CARD"
    OTHER = "OTHER"


class Transaction(Base):
    """Un revenu ou une dépense. Appartient à un seul utilisateur."""

    __tablename__ = "transactions"
    __table_args__ = (
        CheckConstraint("amount > 0", name="ck_transactions_amount_positive"),
        # Une même clé d'idempotence ne peut servir qu'une fois par utilisateur (les NULL sont ignorés).
        UniqueConstraint("user_id", "idempotency_key", name="uq_transactions_user_idempotency"),
        # Accélère l'historique : "mes opérations, de la plus récente à la plus ancienne".
        Index("ix_transactions_user_date", "user_id", "occurred_on"),
    )

    id: Mapped[uuid.UUID] = mapped_column(Uuid, primary_key=True, default=uuid.uuid4)
    user_id: Mapped[uuid.UUID] = mapped_column(Uuid, ForeignKey("users.id", ondelete="CASCADE"))
    type: Mapped[TransactionType] = mapped_column(Enum(TransactionType, name="transaction_type"))
    status: Mapped[TransactionStatus] = mapped_column(
        Enum(TransactionStatus, name="transaction_status"), default=TransactionStatus.CONFIRMED
    )
    amount: Mapped[Decimal] = mapped_column(Numeric(18, 2))
    occurred_on: Mapped[date] = mapped_column(Date)
    category_id: Mapped[uuid.UUID | None] = mapped_column(
        Uuid, ForeignKey("categories.id", ondelete="SET NULL"), nullable=True
    )
    description: Mapped[str | None] = mapped_column(String(255), nullable=True)
    source: Mapped[str | None] = mapped_column(String(100), nullable=True)  # revenus uniquement
    # Texte en base (validé par l'API) : ajouter un moyen de paiement ne demande aucune migration.
    payment_method: Mapped[PaymentMethod | None] = mapped_column(
        Enum(PaymentMethod, name="payment_method", native_enum=False, length=20), nullable=True
    )
    idempotency_key: Mapped[str | None] = mapped_column(String(64), nullable=True)
    # Renseigné quand la dépense a été créée en « payant » une charge récurrente (évite de la compter deux fois).
    recurring_charge_id: Mapped[uuid.UUID | None] = mapped_column(
        Uuid, ForeignKey("recurring_charges.id", ondelete="SET NULL"), nullable=True, index=True
    )
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow)
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), default=utcnow, onupdate=utcnow
    )
    # Suppression logique : la ligne reste en base, mais n'apparaît plus nulle part.
    deleted_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)

    category: Mapped[Category | None] = relationship(lazy="joined")
