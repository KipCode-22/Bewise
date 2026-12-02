"""Réglages d'hébergement (étape 14) : adresse IP derrière un proxy, connexions à la base en serverless."""
from sqlalchemy.pool import NullPool

from app.core.config import settings
from app.db.session import _engine_options
from tests.helpers import API, login, register


def test_proxy_headers_are_ignored_unless_trusted(client, monkeypatch) -> None:
    # Sans proxy de confiance, un client ne peut pas inventer son adresse pour contourner la limite par IP.
    monkeypatch.setattr(settings, "trust_proxy_headers", False)
    for i in range(settings.login_max_failures_per_ip):
        headers = {"X-Forwarded-For": f"10.0.0.{i}", "X-Real-IP": f"10.0.0.{i}"}
        client.post(f"{API}/auth/login", json={"email": f"x{i}@example.com", "password": "x"}, headers=headers)
    blocked = client.post(f"{API}/auth/login", json={"email": "y@example.com", "password": "x"}, headers={"X-Real-IP": "9.9.9.9"})
    assert blocked.status_code == 429


def test_behind_a_trusted_proxy_each_user_has_their_own_limit(client, monkeypatch) -> None:
    # Derrière Vercel, toutes les requêtes arrivent du proxy : sans les en-têtes, tout le monde partagerait la limite.
    monkeypatch.setattr(settings, "trust_proxy_headers", True)
    for i in range(settings.login_max_failures_per_ip):
        client.post(
            f"{API}/auth/login",
            json={"email": f"x{i}@example.com", "password": "x"},
            headers={"X-Real-IP": "203.0.113.7"},
        )
    assert client.post(
        f"{API}/auth/login", json={"email": "z@example.com", "password": "x"}, headers={"X-Real-IP": "203.0.113.7"}
    ).status_code == 429
    register(client)
    other_user = client.post(
        f"{API}/auth/login",
        json={"email": "alice@example.com", "password": "Motdepasse123"},
        headers={"X-Forwarded-For": "198.51.100.4, 10.1.1.1"},
    )
    assert other_user.status_code == 200
    assert login(client).status_code in (200, 429)  # sans en-tête : adresse de la connexion de test


def test_engine_options() -> None:
    assert _engine_options("postgresql+psycopg://u:p@localhost:5432/db", serverless=False) == {"pool_pre_ping": True}
    serverless = _engine_options("postgresql+psycopg://u:p@aws-0-eu-west-3.pooler.supabase.com:6543/postgres", True)
    assert serverless["poolclass"] is NullPool
    assert serverless["connect_args"] == {"prepare_threshold": None}
