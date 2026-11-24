import pytest
from fastapi.testclient import TestClient
from sqlalchemy import create_engine
from sqlalchemy.orm import sessionmaker
from sqlalchemy.pool import StaticPool

from app.db import models  # noqa: F401  (enregistre toutes les tables)
from app.db.base import Base
from app.db.session import get_db
from app.main import app
from app.modules.auth.dependencies import get_email_sender


class FakeEmailSender:
    """Garde les emails "envoyés" en mémoire pour que les tests puissent lire le jeton."""

    def __init__(self) -> None:
        self.sent: list[tuple[str, str]] = []
        self.changed: list[str] = []  # emails « votre mot de passe a été modifié »

    def send_password_reset(self, to_email: str, token: str) -> None:
        self.sent.append((to_email, token))

    def send_password_changed(self, to_email: str) -> None:
        self.changed.append(to_email)


@pytest.fixture
def session_factory():
    """Base SQLite en mémoire, neuve pour chaque test : rapide et sans Docker."""
    engine = create_engine(
        "sqlite://", connect_args={"check_same_thread": False}, poolclass=StaticPool
    )
    Base.metadata.create_all(engine)
    yield sessionmaker(bind=engine, autoflush=False, expire_on_commit=False)
    engine.dispose()


@pytest.fixture
def email_sender() -> FakeEmailSender:
    return FakeEmailSender()


@pytest.fixture
def client(session_factory, email_sender):
    def override_get_db():
        db = session_factory()
        try:
            yield db
        finally:
            db.close()

    app.dependency_overrides[get_db] = override_get_db
    app.dependency_overrides[get_email_sender] = lambda: email_sender
    with TestClient(app) as test_client:
        yield test_client
    app.dependency_overrides.clear()


@pytest.fixture
def seed(session_factory) -> None:
    """Charge les catégories communes de départ (la migration le fait en vrai)."""
    from app.modules.categories.seed import seed_common_categories

    with session_factory() as db:
        seed_common_categories(db)
