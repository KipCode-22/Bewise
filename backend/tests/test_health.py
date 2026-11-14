from fastapi.testclient import TestClient

from app.db.session import get_db
from app.main import app


def test_health_returns_ok(client: TestClient) -> None:
    response = client.get("/health")
    assert response.status_code == 200
    assert response.json() == {"status": "ok"}


class FakeSession:
    """Fausse session : permet de tester la route sans vraie base de données."""

    def execute(self, *_args, **_kwargs):
        return None


def test_health_db_uses_database_session(client: TestClient) -> None:
    app.dependency_overrides[get_db] = lambda: FakeSession()
    try:
        response = client.get("/health/db")
    finally:
        app.dependency_overrides.clear()
    assert response.status_code == 200
    assert response.json() == {"status": "ok", "database": "up"}
