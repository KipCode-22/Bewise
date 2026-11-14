from sqlalchemy import select

from app.modules.audit.models import AuditLog
from tests.helpers import API, admin_headers, user_headers

USER_URL = f"{API}/categories"
ADMIN_URL = f"{API}/admin/categories"


def test_simple_user_cannot_use_admin_categories(client, seed) -> None:
    headers = user_headers(client)
    assert client.get(ADMIN_URL, headers=headers).status_code == 403
    assert client.post(ADMIN_URL, json={"name": "X", "type": "EXPENSE"}, headers=headers).status_code == 403


def test_admin_creates_common_category_visible_to_everyone(client, session_factory, seed) -> None:
    admin = admin_headers(client, session_factory)
    created = client.post(ADMIN_URL, json={"name": "Zakat", "type": "EXPENSE"}, headers=admin)
    assert created.status_code == 201
    assert created.json()["is_common"] is True

    names = {c["name"] for c in client.get(USER_URL, headers=user_headers(client)).json()}
    assert "Zakat" in names

    with session_factory() as db:
        actions = db.scalars(select(AuditLog.action)).all()
    assert "ADMIN_CATEGORY_CREATED" in actions


def test_admin_deactivates_common_category(client, session_factory, seed) -> None:
    admin = admin_headers(client, session_factory)
    food = next(c for c in client.get(ADMIN_URL, headers=admin).json() if c["code"] == "food")

    response = client.patch(f"{ADMIN_URL}/{food['id']}", json={"is_active": False}, headers=admin)
    assert response.status_code == 200

    user = user_headers(client)
    assert "food" not in {c["code"] for c in client.get(USER_URL, headers=user).json()}
    still_there = client.get(f"{USER_URL}?include_inactive=true", headers=user).json()
    assert "food" in {c["code"] for c in still_there}  # l'historique pourra toujours l'afficher

    with session_factory() as db:
        actions = db.scalars(select(AuditLog.action)).all()
    assert "ADMIN_CATEGORY_UPDATED" in actions


def test_admin_duplicate_common_name_is_rejected(client, session_factory, seed) -> None:
    admin = admin_headers(client, session_factory)
    response = client.post(ADMIN_URL, json={"name": "alimentation", "type": "EXPENSE"}, headers=admin)
    assert response.status_code == 409


def test_admin_cannot_edit_a_users_personal_category(client, session_factory, seed) -> None:
    alice = user_headers(client, "alice@example.com")
    personal = client.post(USER_URL, json={"name": "Coiffure", "type": "EXPENSE"}, headers=alice).json()
    admin = admin_headers(client, session_factory)
    response = client.patch(f"{ADMIN_URL}/{personal['id']}", json={"name": "Piratée"}, headers=admin)
    assert response.status_code == 404
