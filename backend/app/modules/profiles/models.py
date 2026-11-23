import enum
import uuid
from datetime import date, datetime
from decimal import Decimal

from sqlalchemy import Date, DateTime, Enum, ForeignKey, Numeric, String, Uuid
from sqlalchemy.orm import Mapped, mapped_column

from app.core.clock import utcnow
from app.db.base import Base


class UserSituation(str, enum.Enum):
    """Situations proposées par le cahier des charges (§3.2)."""

    STUDENT = "STUDENT"
    EMPLOYEE = "EMPLOYEE"
    ENTREPRENEUR = "ENTREPRENEUR"
    FREELANCE = "FREELANCE"
    UNEMPLOYED = "UNEMPLOYED"
    OTHER = "OTHER"


class UserProfile(Base):
    """Profil financier d'un utilisateur : relation 1-1 avec users (même clé primaire)."""

    __tablename__ = "user_profiles"

    user_id: Mapped[uuid.UUID] = mapped_column(
        Uuid, ForeignKey("users.id", ondelete="CASCADE"), primary_key=True
    )
    display_name: Mapped[str | None] = mapped_column(String(60), nullable=True)
    situation: Mapped[UserSituation | None] = mapped_column(
        Enum(UserSituation, name="user_situation"), nullable=True
    )
    currency: Mapped[str] = mapped_column(String(3))
    language: Mapped[str] = mapped_column(String(5))
    opening_balance: Mapped[Decimal | None] = mapped_column(Numeric(18, 2), nullable=True)
    opening_balance_date: Mapped[date | None] = mapped_column(Date, nullable=True)
    next_income_date: Mapped[date | None] = mapped_column(Date, nullable=True)
    # Moment où l'utilisateur a répondu à « Avez-vous des emprunts en cours ? » (première utilisation).
    # Vide = question pas encore posée : l'application la pose, y compris aux comptes créés avant l'étape 6.
    debts_declared_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow)
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), default=utcnow, onupdate=utcnow
    )

    @property
    def debts_question_answered(self) -> bool:
        return self.debts_declared_at is not None

    @property
    def onboarding_completed(self) -> bool:
        """Calculé (jamais stocké) : impossible qu'il se contredise avec les données."""
        return (
            self.situation is not None
            and self.opening_balance is not None
            and self.opening_balance_date is not None
        )
