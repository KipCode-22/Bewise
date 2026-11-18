import enum
import uuid
from datetime import date, datetime
from decimal import Decimal

from sqlalchemy import CheckConstraint, Date, DateTime, Enum, ForeignKey, Index, Numeric, String, UniqueConstraint, Uuid
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.core.clock import utcnow
from app.db.base import Base


class GoalPriority(str, enum.Enum):
    LOW = "LOW"
    MEDIUM = "MEDIUM"
    HIGH = "HIGH"


class GoalStatus(str, enum.Enum):
    ACTIVE = "ACTIVE"
    # Atteint ou abandonné. Un objectif archivé ne réserve plus d'argent : c'est ainsi qu'une somme
    # réservée puis dépensée (l'achat est enregistré comme une dépense) n'est jamais comptée deux fois.
    ARCHIVED = "ARCHIVED"


class ContributionKind(str, enum.Enum):
    ADD = "ADD"  # mettre de côté
    WITHDRAW = "WITHDRAW"  # reprendre une somme mise de côté


class SavingsGoal(Base):
    """Un objectif d'épargne : montant cible, échéance éventuelle, priorité.

    L'épargne est SUIVIE VIRTUELLEMENT (cahier §2) : aucun argent n'est transféré sur un compte séparé.
    La somme mise de côté est retranchée du budget disponible, mais pas du solde : ce n'est pas une
    sortie d'argent tant qu'aucune dépense correspondante n'a été enregistrée.
    """

    __tablename__ = "savings_goals"
    __table_args__ = (
        CheckConstraint("target_amount > 0", name="ck_savings_goals_target_positive"),
        Index("ix_savings_goals_user_status", "user_id", "status"),
    )

    id: Mapped[uuid.UUID] = mapped_column(Uuid, primary_key=True, default=uuid.uuid4)
    user_id: Mapped[uuid.UUID] = mapped_column(Uuid, ForeignKey("users.id", ondelete="CASCADE"))
    name: Mapped[str] = mapped_column(String(60))
    target_amount: Mapped[Decimal] = mapped_column(Numeric(18, 2))
    deadline: Mapped[date | None] = mapped_column(Date, nullable=True)
    priority: Mapped[GoalPriority] = mapped_column(
        Enum(GoalPriority, name="goal_priority", native_enum=False, length=10), default=GoalPriority.MEDIUM
    )
    status: Mapped[GoalStatus] = mapped_column(
        Enum(GoalStatus, name="goal_status", native_enum=False, length=10), default=GoalStatus.ACTIVE
    )
    description: Mapped[str | None] = mapped_column(String(255), nullable=True)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow)
    updated_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow, onupdate=utcnow)
    deleted_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)

    contributions: Mapped[list["GoalContribution"]] = relationship(
        back_populates="goal", lazy="selectin", order_by="GoalContribution.created_at.desc()"
    )

    @property
    def saved_amount(self) -> Decimal:
        """Somme mise de côté = ajouts - retraits. Calculée, jamais stockée : elle ne peut pas se contredire."""
        total = Decimal("0")
        for contribution in self.contributions:
            total += contribution.amount if contribution.kind == ContributionKind.ADD else -contribution.amount
        return total


class GoalContribution(Base):
    """Historique : chaque ajout ou retrait est conservé, une correction se fait par une écriture inverse."""

    __tablename__ = "goal_contributions"
    __table_args__ = (
        CheckConstraint("amount > 0", name="ck_goal_contributions_amount_positive"),
        UniqueConstraint("user_id", "idempotency_key", name="uq_goal_contributions_idempotency"),
    )

    id: Mapped[uuid.UUID] = mapped_column(Uuid, primary_key=True, default=uuid.uuid4)
    goal_id: Mapped[uuid.UUID] = mapped_column(Uuid, ForeignKey("savings_goals.id", ondelete="CASCADE"), index=True)
    user_id: Mapped[uuid.UUID] = mapped_column(Uuid, ForeignKey("users.id", ondelete="CASCADE"))
    kind: Mapped[ContributionKind] = mapped_column(
        Enum(ContributionKind, name="contribution_kind", native_enum=False, length=10)
    )
    amount: Mapped[Decimal] = mapped_column(Numeric(18, 2))
    contributed_on: Mapped[date] = mapped_column(Date)
    note: Mapped[str | None] = mapped_column(String(255), nullable=True)
    idempotency_key: Mapped[str | None] = mapped_column(String(64), nullable=True)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow)

    goal: Mapped[SavingsGoal] = relationship(back_populates="contributions")
