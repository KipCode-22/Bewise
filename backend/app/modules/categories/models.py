import enum
import uuid
from datetime import datetime

from sqlalchemy import Boolean, DateTime, Enum, ForeignKey, Integer, String, Uuid
from sqlalchemy.orm import Mapped, mapped_column

from app.core.clock import utcnow
from app.db.base import Base


class CategoryType(str, enum.Enum):
    EXPENSE = "EXPENSE"
    INCOME = "INCOME"


class Category(Base):
    """Catégorie de revenu ou de dépense.

    user_id NULL  -> catégorie COMMUNE, gérée par l'administrateur, visible de tous ;
    user_id rempli -> catégorie PERSONNELLE, visible de son propriétaire uniquement.
    """

    __tablename__ = "categories"

    id: Mapped[uuid.UUID] = mapped_column(Uuid, primary_key=True, default=uuid.uuid4)
    user_id: Mapped[uuid.UUID | None] = mapped_column(
        Uuid, ForeignKey("users.id", ondelete="CASCADE"), nullable=True, index=True
    )
    # Identifiant technique stable des catégories communes d'origine ("food", "salary"...).
    # L'application mobile s'en sert pour afficher le nom dans la langue de l'utilisateur.
    code: Mapped[str | None] = mapped_column(String(40), unique=True, index=True, nullable=True)
    name: Mapped[str] = mapped_column(String(60))
    type: Mapped[CategoryType] = mapped_column(Enum(CategoryType, name="category_type"))
    is_active: Mapped[bool] = mapped_column(Boolean, default=True)
    sort_order: Mapped[int] = mapped_column(Integer, default=0)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow)
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), default=utcnow, onupdate=utcnow
    )

    @property
    def is_common(self) -> bool:
        return self.user_id is None
