"""Paramètres généraux modifiables par l'administrateur (cahier §7.2).

Chaque paramètre a un type, une valeur par défaut et des bornes : on ne peut pas enregistrer n'importe quoi. Les
valeurs sont stockées en texte dans `app_settings` ; une clé absente vaut sa valeur par défaut.
"""
import re
from dataclasses import dataclass

from sqlalchemy import DateTime, ForeignKey, String, Uuid, select
from sqlalchemy.orm import Mapped, Session, mapped_column

from app.core.clock import utcnow
from app.core.config import settings as app_config
from app.db.base import Base


class AppSetting(Base):
    __tablename__ = "app_settings"

    key: Mapped[str] = mapped_column(String(64), primary_key=True)
    value: Mapped[str] = mapped_column(String(255))
    updated_at = mapped_column(DateTime(timezone=True), default=utcnow, onupdate=utcnow)
    updated_by = mapped_column(Uuid, ForeignKey("users.id", ondelete="SET NULL"), nullable=True)


@dataclass(frozen=True)
class SettingDef:
    key: str
    kind: str  # int | bool | currency | language
    default: object
    minimum: int | None = None
    maximum: int | None = None


DEFINITIONS: dict[str, SettingDef] = {
    d.key: d
    for d in (
        SettingDef("default_currency", "currency", app_config.default_currency),
        SettingDef("default_language", "language", app_config.default_language),
        SettingDef("charge_due_soon_days", "int", 3, 1, 14),  # alerte « charge bientôt due »
        SettingDef("debt_due_soon_days", "int", 7, 1, 30),  # alerte « échéance de dette proche »
        SettingDef("low_budget_ratio_pct", "int", 50, 10, 90),  # alerte « budget serré »
        SettingDef("goal_risk_days", "int", 14, 1, 90),  # alerte « objectif à risque »
        SettingDef("notifications_enabled", "bool", True),  # réservé aux notifications (à venir)
    )
}


def parse(definition: SettingDef, raw: object) -> object:
    """Valide une valeur envoyée par l'administrateur. Lève ValueError si elle est invalide."""
    if definition.kind == "int":
        if isinstance(raw, bool) or not isinstance(raw, int | str):
            raise ValueError
        value = int(raw)
        if (definition.minimum is not None and value < definition.minimum) or (
            definition.maximum is not None and value > definition.maximum
        ):
            raise ValueError
        return value
    if definition.kind == "bool":
        if not isinstance(raw, bool):
            raise ValueError
        return raw
    if definition.kind == "currency":
        if not isinstance(raw, str) or not re.fullmatch(r"[A-Z]{3}", raw):
            raise ValueError
        return raw
    if definition.kind == "language":
        if raw not in ("fr", "en"):
            raise ValueError
        return raw
    raise ValueError


def _decode(definition: SettingDef, stored: str) -> object:
    if definition.kind == "int":
        return int(stored)
    if definition.kind == "bool":
        return stored == "true"
    return stored


def _encode(value: object) -> str:
    return ("true" if value else "false") if isinstance(value, bool) else str(value)


def get_all(db: Session) -> dict[str, object]:
    stored = {row.key: row.value for row in db.scalars(select(AppSetting)).all()}
    return {
        key: (_decode(d, stored[key]) if key in stored else d.default) for key, d in DEFINITIONS.items()
    }


def get(db: Session, key: str) -> object:
    definition = DEFINITIONS[key]
    row = db.get(AppSetting, key)
    return _decode(definition, row.value) if row is not None else definition.default


def put(db: Session, key: str, value: object, actor_id) -> None:
    row = db.get(AppSetting, key)
    if row is None:
        db.add(AppSetting(key=key, value=_encode(value), updated_by=actor_id))
    else:
        row.value = _encode(value)
        row.updated_by = actor_id
