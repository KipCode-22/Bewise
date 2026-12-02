"""Connexion à la base de données et fourniture d'une session par requête."""
from collections.abc import Iterator

from sqlalchemy import create_engine
from sqlalchemy.orm import Session, sessionmaker
from sqlalchemy.pool import NullPool

from app.core.config import settings


def _engine_options(url: str, serverless: bool) -> dict:
    options: dict = {"pool_pre_ping": True}  # vérifie qu'une connexion est vivante avant de la réutiliser
    if serverless:
        # Hébergement serverless (Vercel) : aucune connexion gardée entre deux requêtes, le pooler de la base s'en
        # charge (Supabase : « Transaction pooler », port 6543).
        options = {"poolclass": NullPool}
    if ":6543/" in url:
        # Pooler en mode « transaction » : les requêtes préparées côté serveur n'y survivent pas.
        options["connect_args"] = {"prepare_threshold": None}
    return options


engine = create_engine(settings.database_url, **_engine_options(settings.database_url, settings.db_serverless))
SessionLocal = sessionmaker(bind=engine, autoflush=False, expire_on_commit=False)


def get_db() -> Iterator[Session]:
    """Dépendance FastAPI : ouvre une session et la ferme à la fin de la requête."""
    db = SessionLocal()
    try:
        yield db
    finally:
        db.close()
