"""Changer son mot de passe en étant connecté (mot de passe actuel, ou code reçu par email), avec email de
notification à chaque changement."""
import smtplib

from app.core.email import SmtpEmailSender
from tests.helpers import API, PASSWORD, auth_header, login, register_and_login

URL = f"{API}/users/me/password"


def test_change_with_current_password_keeps_this_phone_connected(client, email_sender) -> None:
    first = register_and_login(client)
    other_device = login(client).json()
    headers = auth_header(first["access_token"])

    response = client.post(URL, json={"current_password": PASSWORD, "new_password": "NouveauMdp456"}, headers=headers)
    assert response.status_code == 200, response.text
    tokens = response.json()

    assert login(client).status_code == 401
    assert login(client, password="NouveauMdp456").status_code == 200
    # Ce téléphone reste connecté avec les nouveaux jetons ; l'autre appareil est déconnecté.
    assert client.post(f"{API}/auth/refresh", json={"refresh_token": tokens["refresh_token"]}).status_code == 200
    assert client.post(f"{API}/auth/refresh", json={"refresh_token": other_device["refresh_token"]}).status_code == 401
    # Le titulaire du compte est prévenu par email.
    assert email_sender.changed == ["alice@example.com"]


def test_wrong_current_password_is_refused_and_limited(client, email_sender) -> None:
    headers = auth_header(register_and_login(client)["access_token"])
    for _ in range(5):
        wrong = client.post(URL, json={"current_password": "pas-le-bon", "new_password": "NouveauMdp456"}, headers=headers)
        assert wrong.status_code == 400 and wrong.json()["code"] == "WRONG_PASSWORD"
    blocked = client.post(URL, json={"current_password": PASSWORD, "new_password": "NouveauMdp456"}, headers=headers)
    assert blocked.status_code == 429
    assert email_sender.changed == []
    assert login(client).status_code == 200  # rien n'a changé


def test_a_proof_is_required(client) -> None:
    headers = auth_header(register_and_login(client)["access_token"])
    assert client.post(URL, json={"new_password": "NouveauMdp456"}, headers=headers).status_code == 422
    short = client.post(URL, json={"current_password": PASSWORD, "new_password": "court"}, headers=headers)
    assert short.status_code == 422
    assert client.post(URL, json={"current_password": PASSWORD, "new_password": "NouveauMdp456"}).status_code in (
        401,
        403,
    )


def test_forgotten_current_password_code_by_email(client, email_sender) -> None:
    headers = auth_header(register_and_login(client)["access_token"])
    sent = client.post(f"{URL}/code", headers=headers)
    assert sent.status_code == 200
    to, code = email_sender.sent[-1]
    assert to == "alice@example.com" and len(code) == 6  # envoyé à l'adresse du compte, jamais à une autre

    bad = client.post(URL, json={"code": "000000" if code != "000000" else "111111", "new_password": "Nouveau456Mdp"}, headers=headers)
    assert bad.status_code == 400 and bad.json()["code"] == "INVALID_CODE"
    ok = client.post(URL, json={"code": code, "new_password": "Nouveau456Mdp"}, headers=headers)
    assert ok.status_code == 200
    assert login(client, password="Nouveau456Mdp").status_code == 200
    assert email_sender.changed == ["alice@example.com"]
    # Le code ne sert qu'une fois.
    assert client.post(URL, json={"code": code, "new_password": "Encore789Mdp"}, headers=ok.json() and auth_header(ok.json()["access_token"])).status_code == 400


def test_forgot_password_reset_also_sends_the_notification(client, email_sender) -> None:
    register_and_login(client)
    client.post(f"{API}/auth/forgot-password", json={"email": "alice@example.com"})
    code = email_sender.sent[-1][1]
    body = {"email": "alice@example.com", "code": code, "new_password": "NouveauMdp456"}
    assert client.post(f"{API}/auth/reset-password", json=body).status_code == 200
    assert email_sender.changed == ["alice@example.com"]


def test_smtp_password_changed_message(monkeypatch) -> None:
    sent = []

    class FakeSmtp:
        def __init__(self, *args, **kwargs): ...
        def __enter__(self): return self
        def __exit__(self, *exc): return False
        def starttls(self): ...
        def login(self, *args): ...
        def send_message(self, message): sent.append(message)

    monkeypatch.setattr(smtplib, "SMTP", FakeSmtp)
    config = type("C", (), dict(smtp_host="h", smtp_port=587, smtp_user=None, smtp_password=None,
                                smtp_from="beWise <x@y.z>", smtp_starttls=True))()
    SmtpEmailSender(config).send_password_changed("alice@example.com")
    body = sent[0].get_content()
    assert sent[0]["To"] == "alice@example.com"
    assert "vient d'être modifié" in body and "Mot de passe oublié" in body and "has just been changed" in body
