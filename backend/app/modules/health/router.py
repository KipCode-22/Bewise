"""Routes de contrôle de santé : utiles pour vérifier que l'API et la base répondent."""
from fastapi import APIRouter, Depends
from sqlalchemy import text
from sqlalchemy.orm import Session

from app.db.session import get_db

router = APIRouter(tags=["health"])


@router.get("/health")
def health() -> dict[str, str]:
    """L'API est démarrée (ne touche pas la base)."""
    return {"status": "ok"}


@router.get("/health/db")
def health_db(db: Session = Depends(get_db)) -> dict[str, str]:
    """L'API peut interroger PostgreSQL."""
    db.execute(text("SELECT 1"))
    return {"status": "ok", "database": "up"}
