from fastapi.testclient import TestClient
from sqlalchemy import select

from app.modules.users.models import User, UserRole

PASSWORD = "Motdepasse123"
API = "/api/v1"


def register(client: TestClient, email: str = "alice@example.com", password: str = PASSWORD):
    return client.post(f"{API}/auth/register", json={"email": email, "password": password})


def login(client: TestClient, email: str = "alice@example.com", password: str = PASSWORD):
    return client.post(f"{API}/auth/login", json={"email": email, "password": password})


def register_and_login(client: TestClient, email: str = "alice@example.com") -> dict:
    assert register(client, email).status_code == 201
    response = login(client, email)
    assert response.status_code == 200
    return response.json()


def auth_header(access_token: str) -> dict[str, str]:
    return {"Authorization": f"Bearer {access_token}"}


def make_admin(session_factory, email: str) -> None:
    """Simule le script create_admin : change le rôle directement en base."""
    with session_factory() as db:
        user = db.scalar(select(User).where(User.email == email))
        user.role = UserRole.ADMIN
        db.commit()


def user_headers(client: TestClient, email: str = "alice@example.com") -> dict[str, str]:
    return auth_header(register_and_login(client, email)["access_token"])


def admin_headers(client: TestClient, session_factory, email: str = "admin@example.com") -> dict[str, str]:
    register(client, email)
    make_admin(session_factory, email)
    return auth_header(login(client, email).json()["access_token"])
