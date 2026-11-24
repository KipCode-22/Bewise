"""Espace d'administration (cahier §7) : statistiques agrégées, recherche, accès exceptionnel journalisé, journal,
paramètres généraux. Un USER n'y a jamais accès, et aucune route ne renvoie de montant."""
from datetime import datetime, timedelta, timezone

from tests.helpers import API, admin_headers, login, user_headers

ADMIN = f"{API}/admin"
TODAY = datetime.now(timezone.utc).date()


def _expense(client, headers, amount="2500"):
    category = next(c["id"] for c in client.get(f"{API}/categories", headers=headers).json() if c["code"] == "food")
    body = {"type": "EXPENSE", "amount": amount, "occurred_on": TODAY.isoformat(), "category_id": category}
    assert client.post(f"{API}/transactions", json=body, headers=headers).status_code == 201


def test_a_user_cannot_reach_any_admin_route(client, seed) -> None:
    headers = user_headers(client)
    some_id = "00000000-0000-0000-0000-000000000000"
    for method, path, body in (
        ("get", "/stats", None),
        ("get", "/users", None),
        ("get", "/audit-logs", None),
        ("get", "/settings", None),
        ("patch", "/settings", {"values": {"charge_due_soon_days": 5}}),
        ("post", f"/users/{some_id}/support-access", {"reason": "Une raison assez longue"}),
    ):
        response = getattr(client, method)(f"{ADMIN}{path}", headers=headers, **({"json": body} if body else {}))
        assert response.status_code == 403, path


def test_stats_are_aggregated_counts_only(client, seed, session_factory) -> None:
    alice = user_headers(client, "alice@example.com")
    user_headers(client, "bob@example.com")
    _expense(client, alice, "123456")
    admin = admin_headers(client, session_factory)

    stats = client.get(f"{ADMIN}/stats", headers=admin).json()
    assert stats["users_total"] == 3 and stats["admins"] == 1
    assert stats["users_active"] == 3 and stats["users_suspended"] == 0
    assert stats["new_users_30d"] == 3
    assert stats["active_users_30d"] == 3  # chacun s'est connecté
    assert stats["transactions_total"] == 1 and stats["transactions_30d"] == 1
    assert len(stats["signups_by_month"]) == 6
    assert stats["signups_by_month"][-1]["count"] == 3
    assert "123456" not in str(stats)  # aucun montant


def test_search_users_with_last_login(client, seed, session_factory) -> None:
    user_headers(client, "alice@example.com")
    user_headers(client, "bob@example.com")
    admin = admin_headers(client, session_factory)

    found = client.get(f"{ADMIN}/users", params={"q": "ALI"}, headers=admin).json()
    assert [u["email"] for u in found] == ["alice@example.com"]
    assert found[0]["last_login_at"] is not None
    assert set(found[0]) == {"id", "email", "role", "is_active", "created_at", "last_login_at", "last_seen_at"}  # rien de financier
    admins = client.get(f"{ADMIN}/users", params={"role": "ADMIN"}, headers=admin).json()
    assert [u["email"] for u in admins] == ["admin@example.com"]

    bob = next(u for u in client.get(f"{ADMIN}/users", headers=admin).json() if u["email"] == "bob@example.com")
    client.patch(f"{ADMIN}/users/{bob['id']}/status", json={"is_active": False}, headers=admin)
    suspended = client.get(f"{ADMIN}/users", params={"active": "false"}, headers=admin).json()
    assert [u["email"] for u in suspended] == ["bob@example.com"]


def test_support_access_needs_a_reason_and_is_logged(client, seed, session_factory) -> None:
    alice = user_headers(client, "alice@example.com")
    _expense(client, alice, "98765")
    admin = admin_headers(client, session_factory)
    target = client.get(f"{ADMIN}/users", params={"q": "alice"}, headers=admin).json()[0]
    url = f"{ADMIN}/users/{target['id']}/support-access"

    assert client.post(url, json={"reason": "court"}, headers=admin).status_code == 422
    assert client.post(url, json={}, headers=admin).status_code == 422

    response = client.post(url, json={"reason": "Ticket 42 : ne voit plus ses opérations"}, headers=admin)
    assert response.status_code == 200, response.text
    info = response.json()
    assert info["counts"]["transactions"] == 1
    assert info["first_activity"] == TODAY.isoformat()
    assert "98765" not in str(info)  # le nombre d'opérations, jamais leur montant

    logs = client.get(f"{ADMIN}/audit-logs", params={"action": "ADMIN_SUPPORT_ACCESS"}, headers=admin).json()
    assert len(logs) == 1
    assert logs[0]["actor_email"] == "admin@example.com"
    assert logs[0]["target_email"] == "alice@example.com"
    assert logs[0]["details"] == {"reason": "Ticket 42 : ne voit plus ses opérations"}

    missing = client.post(
        f"{ADMIN}/users/00000000-0000-0000-0000-000000000000/support-access",
        json={"reason": "Une raison assez longue"},
        headers=admin,
    )
    assert missing.status_code == 404


def test_audit_log_lists_sensitive_actions(client, seed, session_factory) -> None:
    user_headers(client)
    login(client, "alice@example.com", "mauvais-mot-de-passe")
    admin = admin_headers(client, session_factory)
    actions = [log["action"] for log in client.get(f"{ADMIN}/audit-logs", headers=admin).json()]
    assert "USER_REGISTERED" in actions and "LOGIN_FAILED" in actions and "LOGIN_SUCCESS" in actions
    page = client.get(f"{ADMIN}/audit-logs", params={"limit": 1}, headers=admin).json()
    assert len(page) == 1


def test_settings_are_validated_logged_and_applied(client, seed, session_factory) -> None:
    admin = admin_headers(client, session_factory)
    settings = {s["key"]: s for s in client.get(f"{ADMIN}/settings", headers=admin).json()}
    assert settings["charge_due_soon_days"]["value"] == 3
    assert settings["default_currency"]["value"] == "XAF"

    def patch(values):
        return client.patch(f"{ADMIN}/settings", json={"values": values}, headers=admin)

    assert patch({"charge_due_soon_days": 99}).status_code == 422  # hors bornes
    assert patch({"unknown": 1}).status_code == 422
    assert patch({"default_currency": "euro"}).status_code == 422
    assert patch({"notifications_enabled": "yes"}).status_code == 422
    # Rien n'a été écrit après un refus, même partiel.
    assert patch({"charge_due_soon_days": 10, "default_language": "de"}).status_code == 422
    assert {s["key"]: s["value"] for s in client.get(f"{ADMIN}/settings", headers=admin).json()}["charge_due_soon_days"] == 3

    updated = patch({"charge_due_soon_days": 10, "default_currency": "EUR", "default_language": "en"})
    assert updated.status_code == 200
    values = {s["key"]: s["value"] for s in updated.json()}
    assert values["charge_due_soon_days"] == 10
    logs = client.get(f"{ADMIN}/audit-logs", params={"action": "ADMIN_SETTINGS_UPDATED"}, headers=admin).json()
    assert logs[0]["details"]["charge_due_soon_days"] == {"from": 3, "to": 10}

    # Appliqué : un nouveau compte reçoit la devise et la langue par défaut choisies...
    newcomer = user_headers(client, "nouveau@example.com")
    profile = client.get(f"{API}/profile/me", headers=newcomer).json()
    assert (profile["currency"], profile["language"]) == ("EUR", "en")
    # ... et une charge due dans 8 jours déclenche maintenant l'alerte « bientôt due » (seuil passé de 3 à 10 jours).
    category = next(c["id"] for c in client.get(f"{API}/categories", headers=newcomer).json() if c["code"] == "housing")
    client.patch(
        f"{API}/profile/me",
        json={"opening_balance": "500000", "opening_balance_date": TODAY.isoformat()},
        headers=newcomer,
    )
    client.post(
        f"{API}/recurring-charges",
        json={
            "name": "Loyer",
            "amount": "50000",
            "frequency": "MONTHLY",
            "next_due_date": (TODAY + timedelta(days=8)).isoformat(),
            "category_id": category,
        },
        headers=newcomer,
    )
    alerts = client.get(f"{API}/alerts", params={"as_of": TODAY.isoformat()}, headers=newcomer).json()
    assert "CHARGE_DUE_SOON" in [a["type"] for a in alerts]


def test_activity_and_security_statistics(client, seed, session_factory) -> None:
    """« Utilisateurs connectés » : une requête dans les 5 dernières minutes. Rien de financier."""
    from app.modules.users.models import User

    alice = user_headers(client, "alice@example.com")
    user_headers(client, "bob@example.com")
    client.get(f"{API}/profile/me", headers=alice)  # alice utilise l'application
    login(client, "bob@example.com", "mauvais-mot-de-passe")
    client.patch(f"{API}/profile/me", json={"situation": "STUDENT"}, headers=alice)
    with session_factory() as db:  # bob a utilisé l'application il y a 3 jours
        bob = db.query(User).filter(User.email == "bob@example.com").one()
        bob.last_seen_at = datetime.now(timezone.utc) - timedelta(days=3)
        db.commit()
    admin = admin_headers(client, session_factory)

    stats = client.get(f"{ADMIN}/stats", headers=admin).json()
    assert stats["online_now"] == 2  # alice + l'administrateur
    assert stats["active_24h"] == 2 and stats["active_7d"] == 3
    assert stats["active_sessions"] == 3  # une session ouverte par compte
    assert stats["two_factor_enabled"] == 0
    assert stats["security_24h"]["login_failed"] == 1
    assert {s["situation"]: s["count"] for s in stats["situations"]} == {"STUDENT": 1, "NONE": 2}

    users = {u["email"]: u for u in client.get(f"{ADMIN}/users", headers=admin).json()}
    assert users["alice@example.com"]["last_seen_at"] is not None


def test_last_seen_is_written_at_most_once_a_minute(client, seed, session_factory) -> None:
    from app.modules.users.models import User

    headers = user_headers(client)
    client.get(f"{API}/profile/me", headers=headers)
    with session_factory() as db:
        first = db.query(User).one().last_seen_at
    client.get(f"{API}/profile/me", headers=headers)
    with session_factory() as db:
        assert db.query(User).one().last_seen_at == first
