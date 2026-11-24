"""Étape 12 : limitation des tentatives, double authentification, tolérance au renouvellement, emails SMTP."""
import smtplib
from datetime import datetime, timezone

import pytest
from sqlalchemy import select

from app.core import totp
from app.core.config import settings
from app.core.email import SmtpEmailSender
from app.modules.audit.models import AuditLog
from app.modules.users.models import User
from tests.helpers import (
    API,
    PASSWORD,
    admin_headers,
    auth_header,
    login,
    register,
    register_and_login,
)

AUTH = f"{API}/auth"


def _actions(session_factory, action: str) -> int:
    with session_factory() as db:
        return len(db.scalars(select(AuditLog).where(AuditLog.action == action)).all())


# ---------- Limitation des tentatives ----------
def test_account_is_locked_after_five_failures_then_unlocks_after_success(client, session_factory) -> None:
    register(client)
    for _ in range(settings.login_max_failures_per_account):
        assert login(client, password="mauvais-mot-de-passe").status_code == 401
    blocked = login(client)  # même le BON mot de passe est refusé : l'attaquant ne peut plus tester
    assert blocked.status_code == 429
    assert blocked.json()["code"] == "TOO_MANY_ATTEMPTS"
    assert int(blocked.headers["Retry-After"]) >= 60
    assert _actions(session_factory, "LOGIN_RATE_LIMITED") == 1

    # Les échecs sortent de la fenêtre de 15 minutes : on peut réessayer.
    with session_factory() as db:
        for row in db.scalars(select(AuditLog).where(AuditLog.action == "LOGIN_FAILED")):
            row.created_at = datetime(2020, 1, 1, tzinfo=timezone.utc)
        db.commit()
    assert login(client).status_code == 200


def test_a_success_resets_the_account_counter(client) -> None:
    register(client)
    for _ in range(settings.login_max_failures_per_account - 1):
        login(client, password="mauvais-mot-de-passe")
    assert login(client).status_code == 200
    for _ in range(settings.login_max_failures_per_account - 1):
        login(client, password="mauvais-mot-de-passe")
    assert login(client).status_code == 200  # 4 + 4 échecs, mais séparés par une réussite


def test_unknown_emails_are_limited_per_ip(client) -> None:
    for i in range(settings.login_max_failures_per_ip):
        assert login(client, f"inconnu{i}@example.com", "x").status_code == 401
    assert login(client, "encore@example.com", "x").status_code == 429


def test_forgot_password_sends_at_most_three_emails_per_hour(client, email_sender, session_factory) -> None:
    register(client)
    for _ in range(5):
        response = client.post(f"{AUTH}/forgot-password", json={"email": "alice@example.com"})
        assert response.status_code == 200  # réponse identique : on ne révèle rien
    assert len(email_sender.sent) == settings.password_reset_max_per_hour
    assert _actions(session_factory, "PASSWORD_RESET_THROTTLED") == 2


# ---------- Double authentification ----------
def _enable_2fa(client, headers) -> str:
    setup = client.post(f"{AUTH}/2fa/setup", headers=headers).json()
    assert setup["otpauth_uri"].startswith("otpauth://totp/beWise")
    secret = setup["secret"]
    code = totp.code_at_step(secret, totp.current_step(datetime.now(timezone.utc)))
    enabled = client.post(f"{AUTH}/2fa/enable", json={"code": code}, headers=headers)
    assert enabled.status_code == 200, enabled.text
    assert enabled.json()["enabled"] is True
    return secret


def _next_code(secret: str, offset: int = 1) -> str:
    # Le code du pas courant vient d'être utilisé : on prend le suivant (accepté grâce à la fenêtre de ±1 pas).
    return totp.code_at_step(secret, totp.current_step(datetime.now(timezone.utc)) + offset)


def test_two_factor_login_flow(client, session_factory) -> None:
    headers = auth_header(register_and_login(client)["access_token"])
    assert client.get(f"{AUTH}/2fa", headers=headers).json() == {"enabled": False, "required": False}
    wrong = client.post(f"{AUTH}/2fa/enable", json={"code": "000000"}, headers=headers)
    assert wrong.status_code == 409  # pas encore configurée
    secret = _enable_2fa(client, headers)
    assert _actions(session_factory, "TWO_FACTOR_ENABLED") == 1

    needs = login(client)
    assert needs.status_code == 401 and needs.json()["code"] == "OTP_REQUIRED"
    bad = client.post(f"{AUTH}/login", json={"email": "alice@example.com", "password": PASSWORD, "otp": "123456"})
    assert bad.status_code == 401 and bad.json()["code"] == "OTP_INVALID"

    code = _next_code(secret)
    ok = client.post(f"{AUTH}/login", json={"email": "alice@example.com", "password": PASSWORD, "otp": code})
    assert ok.status_code == 200
    # Le même code ne sert qu'une fois (un code intercepté ne peut pas être rejoué).
    replay = client.post(f"{AUTH}/login", json={"email": "alice@example.com", "password": PASSWORD, "otp": code})
    assert replay.json()["code"] == "OTP_INVALID"
    # Le code n'est jamais demandé avant le mot de passe : un mauvais mot de passe reste un simple échec.
    assert login(client, password="mauvais-mot-de-passe").json().get("code") is None


def test_disabling_two_factor_needs_a_valid_code(client, session_factory) -> None:
    headers = auth_header(register_and_login(client)["access_token"])
    secret = _enable_2fa(client, headers)
    assert client.post(f"{AUTH}/2fa/setup", headers=headers).status_code == 409
    assert client.post(f"{AUTH}/2fa/disable", json={"code": "000000"}, headers=headers).status_code == 422
    done = client.post(f"{AUTH}/2fa/disable", json={"code": _next_code(secret)}, headers=headers)
    assert done.status_code == 200 and done.json()["enabled"] is False
    assert login(client).status_code == 200  # plus de code demandé
    with session_factory() as db:
        user = db.scalar(select(User).where(User.email == "alice@example.com"))
        assert user.totp_secret is None


def test_admin_two_factor_can_be_required(client, session_factory, monkeypatch) -> None:
    admin = admin_headers(client, session_factory)
    monkeypatch.setattr(settings, "admin_2fa_required", True)
    refused = client.get(f"{API}/admin/stats", headers=admin)
    assert refused.status_code == 403 and refused.json()["code"] == "ADMIN_2FA_REQUIRED"
    # L'administrateur peut toujours se connecter et activer la double authentification.
    assert client.get(f"{AUTH}/2fa", headers=admin).json() == {"enabled": False, "required": True}
    _enable_2fa(client, admin)
    assert client.get(f"{API}/admin/stats", headers=admin).status_code == 200


# ---------- Emails ----------
class _FakeSmtp:
    instances: list["_FakeSmtp"] = []

    def __init__(self, host, port, timeout):
        self.host, self.port, self.calls, self.messages = host, port, [], []
        _FakeSmtp.instances.append(self)

    def __enter__(self):
        return self

    def __exit__(self, *exc):
        return False

    def starttls(self):
        self.calls.append("starttls")

    def login(self, user, password):
        self.calls.append(("login", user, password))

    def send_message(self, message):
        self.messages.append(message)


def _config(**overrides):
    values = dict(
        smtp_host="smtp.example.com", smtp_port=587, smtp_user="bewise", smtp_password="secret",
        smtp_from="beWise <no-reply@example.com>", smtp_starttls=True,
    )
    values.update(overrides)
    return type("Config", (), values)()


def test_smtp_sender_sends_a_bilingual_message(monkeypatch) -> None:
    _FakeSmtp.instances.clear()
    monkeypatch.setattr(smtplib, "SMTP", _FakeSmtp)
    SmtpEmailSender(_config()).send_password_reset("alice@example.com", "JETON-123")
    smtp = _FakeSmtp.instances[0]
    assert (smtp.host, smtp.port) == ("smtp.example.com", 587)
    assert smtp.calls == ["starttls", ("login", "bewise", "secret")]
    message = smtp.messages[0]
    assert message["To"] == "alice@example.com"
    body = message.get_content()
    assert "JETON-123" in body and "Bonjour" in body and "Hello" in body


def test_smtp_failure_does_not_break_the_request(monkeypatch, caplog) -> None:
    def broken(*args, **kwargs):
        raise OSError("connexion refusée")

    monkeypatch.setattr(smtplib, "SMTP", broken)
    SmtpEmailSender(_config(smtp_user=None)).send_password_reset("alice@example.com", "JETON")
    assert "Échec de l'envoi" in caplog.text


def test_smtp_is_chosen_only_when_configured(monkeypatch) -> None:
    from app.core.email import ConsoleEmailSender
    from app.modules.auth.dependencies import get_email_sender

    monkeypatch.setattr(settings, "smtp_host", None)
    assert isinstance(get_email_sender(), ConsoleEmailSender)
    monkeypatch.setattr(settings, "smtp_host", "smtp.example.com")
    monkeypatch.setattr(settings, "smtp_user", None)
    assert isinstance(get_email_sender(), SmtpEmailSender)
    # .env copié sans mot de passe : on garde les codes dans les logs plutôt que de ne rien envoyer du tout.
    monkeypatch.setattr(settings, "smtp_user", "moi@gmail.com")
    monkeypatch.setattr(settings, "smtp_password", None)
    assert isinstance(get_email_sender(), ConsoleEmailSender)
    monkeypatch.setattr(settings, "smtp_password", "abcdefghijklmnop")
    assert isinstance(get_email_sender(), SmtpEmailSender)


@pytest.mark.parametrize(
    "secret,step,expected",
    # Vecteurs officiels de la RFC 6238 (SHA-1, clé « 12345678901234567890 »), sur 8 chiffres.
    [("GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ", 1, "94287082"), ("GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ", 37037036, "07081804")],
)
def test_totp_matches_rfc_vectors(secret, step, expected) -> None:
    assert totp.code_at_step(secret, step, digits=8) == expected


def test_without_smtp_the_code_is_readable_in_the_logs(caplog) -> None:
    from app.core.email import ConsoleEmailSender

    ConsoleEmailSender().send_password_reset("alice@example.com", "482915")
    assert "482915" in caplog.text and "alice@example.com" in caplog.text
    assert "Aucun serveur SMTP" in caplog.text


# ---------- Gmail ----------
def test_gmail_app_password_spaces_and_default_sender(monkeypatch) -> None:
    _FakeSmtp.instances.clear()
    monkeypatch.setattr(smtplib, "SMTP", _FakeSmtp)
    config = _config(
        smtp_host="smtp.gmail.com", smtp_user="moi@gmail.com", smtp_password="abcd efgh ijkl mnop",
        smtp_from="beWise <no-reply@bewise.local>",
    )
    SmtpEmailSender(config).send_password_reset("alice@example.com", "123456")
    smtp = _FakeSmtp.instances[0]
    assert smtp.calls == ["starttls", ("login", "moi@gmail.com", "abcdefghijklmnop")]  # espaces retirés
    assert smtp.messages[0]["From"] == "beWise <moi@gmail.com>"  # Gmail exige son propre compte comme expéditeur
    assert "123456" in smtp.messages[0]["Subject"]


def test_port_465_uses_ssl(monkeypatch) -> None:
    used = []

    class FakeSsl(_FakeSmtp):
        def __init__(self, host, port, timeout):
            super().__init__(host, port, timeout)
            used.append("ssl")

    _FakeSmtp.instances.clear()
    monkeypatch.setattr(smtplib, "SMTP_SSL", FakeSsl)
    SmtpEmailSender(_config(smtp_port=465)).send_password_changed("alice@example.com")
    assert used == ["ssl"]
    assert "starttls" not in _FakeSmtp.instances[0].calls


def test_startup_line_says_whether_emails_really_leave() -> None:
    from app.core.email import describe_email_mode

    assert "mode développement" in describe_email_mode(_config(smtp_host=None))
    line = describe_email_mode(_config(smtp_host="smtp.gmail.com", smtp_user="moi@gmail.com"))
    assert "smtp.gmail.com:587" in line and "moi@gmail.com" in line


def test_email_check_script_explains_a_gmail_refusal(monkeypatch, capsys) -> None:
    from app.scripts import test_email as script

    class Refusing(_FakeSmtp):
        def login(self, user, password):
            raise smtplib.SMTPAuthenticationError(535, b"Username and Password not accepted")

    monkeypatch.setattr(smtplib, "SMTP", Refusing)
    for key, value in dict(smtp_host="smtp.gmail.com", smtp_user="moi@gmail.com", smtp_password="mauvais").items():
        monkeypatch.setattr(settings, key, value)
    monkeypatch.setattr("sys.argv", ["test_email", "moi@gmail.com"])
    assert script.main() == 1
    out = capsys.readouterr().out
    assert "MOT DE PASSE D'APPLICATION" in out and "apppasswords" in out

    monkeypatch.setattr(smtplib, "SMTP", _FakeSmtp)
    assert script.main() == 0
    assert "Email de test envoyé à moi@gmail.com" in capsys.readouterr().out

    monkeypatch.setattr(settings, "smtp_host", None)
    assert script.main() == 1
    assert "SMTP_HOST est vide" in capsys.readouterr().out
