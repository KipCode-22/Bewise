"""Gestion du temps : on travaille toujours en UTC."""
from datetime import datetime, timezone


def utcnow() -> datetime:
    return datetime.now(timezone.utc)


def as_utc(value: datetime) -> datetime:
    """Rend une date "aware" (avec fuseau). Certaines bases renvoient des dates sans fuseau."""
    return value.replace(tzinfo=timezone.utc) if value.tzinfo is None else value
