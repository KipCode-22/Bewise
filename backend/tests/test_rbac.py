from sqlalchemy import select

from app.modules.audit.models import AuditLog
from tests.helpers import API, auth_header, login, make_admin, register, register_and_login

ADMIN_EMAIL = "admin@example.com"


def test_admin_routes_require_authentication(client) -> None:
    assert client.get(f"{API}/admin/users").status_code == 401


def test_simple_user_cannot_use_admin_routes(client) -> None:
    tokens = register_and_login(client)
    headers = auth_header(tokens["access_token"])
    assert client.get(f"{API}/admin/users", headers=headers).status_code == 403


def test_admin_can_list_users_and_role_comes_from_database(client, session_factory) -> None:
    register(client, "bob@example.com")
    tokens = register_and_login(client, ADMIN_EMAIL)  # jeton émis quand le rôle était encore USER
    headers = auth_header(tokens["access_token"])
    assert client.get(f"{API}/admin/users", headers=headers).status_code == 403

    make_admin(session_factory, ADMIN_EMAIL)  # promotion en base, le jeton n'a pas changé

    response = client.get(f"{API}/admin/users", headers=headers)
    assert response.status_code == 200
    assert {u["email"] for u in response.json()} == {"bob@example.com", ADMIN_EMAIL}


def test_admin_can_deactivate_user_and_cut_sessions(client, session_factory) -> None:
    bob = register(client, "bob@example.com").json()
    bob_tokens = login(client, "bob@example.com").json()

    register(client, ADMIN_EMAIL)
    make_admin(session_factory, ADMIN_EMAIL)
    admin_tokens = login(client, ADMIN_EMAIL).json()

    response = client.patch(
        f"{API}/admin/users/{bob['id']}/status",
        json={"is_active": False},
        headers=auth_header(admin_tokens["access_token"]),
    )
    assert response.status_code == 200
    assert response.json()["is_active"] is False

    assert login(client, "bob@example.com").status_code == 403
    assert client.get(f"{API}/users/me", headers=auth_header(bob_tokens["access_token"])).status_code == 401
    refresh = client.post(f"{API}/auth/refresh", json={"refresh_token": bob_tokens["refresh_token"]})
    assert refresh.status_code == 401

    with session_factory() as db:
        actions = db.scalars(select(AuditLog.action)).all()
    assert "ADMIN_USER_STATUS_CHANGED" in actions


def test_admin_cannot_deactivate_own_account(client, session_factory) -> None:
    admin = register(client, ADMIN_EMAIL).json()
    make_admin(session_factory, ADMIN_EMAIL)
    tokens = login(client, ADMIN_EMAIL).json()
    response = client.patch(
        f"{API}/admin/users/{admin['id']}/status",
        json={"is_active": False},
        headers=auth_header(tokens["access_token"]),
    )
    assert response.status_code == 400


def test_simple_user_cannot_change_user_status(client) -> None:
    bob = register(client, "bob@example.com").json()
    tokens = register_and_login(client)
    response = client.patch(
        f"{API}/admin/users/{bob['id']}/status",
        json={"is_active": False},
        headers=auth_header(tokens["access_token"]),
    )
    assert response.status_code == 403


def test_failed_login_is_audited(client, session_factory) -> None:
    register(client)
    login(client, password="mauvais-mot-de-passe")
    with session_factory() as db:
        actions = db.scalars(select(AuditLog.action)).all()
    assert "LOGIN_FAILED" in actions
