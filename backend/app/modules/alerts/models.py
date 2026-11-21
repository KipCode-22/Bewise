import uuid
from datetime import datetime

from sqlalchemy import DateTime, ForeignKey, String, UniqueConstraint, Uuid
from sqlalchemy.orm import Mapped, mapped_column

from app.core.clock import utcnow
from app.db.base import Base


class AlertDismissal(Base):
    """Alerte masquée par l'utilisateur.

    Les alertes elles-mêmes ne sont PAS stockées : elles sont recalculées à chaque demande à partir des données
    réelles, donc toujours à jour. Seule la décision « masquer » est mémorisée, par une clé stable qui contient
    de quoi la faire réapparaître quand la situation change (nouvelle échéance, nouveau cycle de revenu...).
    """

    __tablename__ = "alert_dismissals"
    __table_args__ = (UniqueConstraint("user_id", "key", name="uq_alert_dismissals_user_key"),)

    id: Mapped[uuid.UUID] = mapped_column(Uuid, primary_key=True, default=uuid.uuid4)
    user_id: Mapped[uuid.UUID] = mapped_column(Uuid, ForeignKey("users.id", ondelete="CASCADE"), index=True)
    key: Mapped[str] = mapped_column(String(120))
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow)
