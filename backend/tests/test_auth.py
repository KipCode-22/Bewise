from tests.helpers import API, PASSWORD, auth_header, login, register, register_and_login


def test_register_creates_user_with_role_user(client) -> None:
    response = register(client)
    assert response.status_code == 201
    body = response.json()
    assert body["email"] == "alice@example.com"
    assert body["role"] == "USER"
    assert "password" not in response.text


def test_register_ignores_role_sent_by_client(client) -> None:
    response = client.post(
        f"{API}/auth/register",
        json={"email": "eve@example.com", "password": PASSWORD, "role": "ADMIN"},
    )
    assert response.status_code == 201
    assert response.json()["role"] == "USER"


def test_register_duplicate_email_is_rejected_case_insensitively(client) -> None:
    assert register(client, "alice@example.com").status_code == 201
    assert register(client, "ALICE@example.com").status_code == 409


def test_register_short_password_is_rejected(client) -> None:
    assert register(client, password="court").status_code == 422


def test_login_then_read_me(client) -> None:
    tokens = register_and_login(client)
    me = client.get(f"{API}/users/me", headers=auth_header(tokens["access_token"]))
    assert me.status_code == 200
    assert me.json()["email"] == "alice@example.com"


def test_login_errors_do_not_reveal_whether_email_exists(client) -> None:
    register(client)
    wrong_password = login(client, password="mauvais-mot-de-passe")
    unknown_email = login(client, email="inconnu@example.com")
    assert wrong_password.status_code == unknown_email.status_code == 401
    assert wrong_password.json() == unknown_email.json()


def test_me_requires_a_valid_token(client) -> None:
    assert client.get(f"{API}/users/me").status_code == 401
    assert client.get(f"{API}/users/me", headers=auth_header("n-importe-quoi")).status_code == 401


def test_refresh_rotates_token_and_detects_reuse(client, session_factory) -> None:
    tokens = register_and_login(client)
    first = client.post(f"{API}/auth/refresh", json={"refresh_token": tokens["refresh_token"]})
    assert first.status_code == 200
    new_tokens = first.json()
    assert new_tokens["refresh_token"] != tokens["refresh_token"]

    # Rejoué tout de suite (le téléphone réessaie après une coupure réseau) : refusé, sans couper les sessions.
    replay = client.post(f"{API}/auth/refresh", json={"refresh_token": tokens["refresh_token"]})
    assert replay.status_code == 401
    # Rejoué bien plus tard : il a peut-être été volé, toutes les sessions sont coupées, y compris la légitime.
    from datetime import timedelta

    from app.modules.auth.models import RefreshToken

    with session_factory() as db:
        for row in db.query(RefreshToken).filter(RefreshToken.revoked_at.is_not(None)):
            row.revoked_at = row.revoked_at - timedelta(minutes=5)
        db.commit()
    replay = client.post(f"{API}/auth/refresh", json={"refresh_token": tokens["refresh_token"]})
    assert replay.status_code == 401
    legit = client.post(f"{API}/auth/refresh", json={"refresh_token": new_tokens["refresh_token"]})
    assert legit.status_code == 401


def test_logout_revokes_refresh_token(client) -> None:
    tokens = register_and_login(client)
    out = client.post(f"{API}/auth/logout", json={"refresh_token": tokens["refresh_token"]})
    assert out.status_code == 200
    again = client.post(f"{API}/auth/refresh", json={"refresh_token": tokens["refresh_token"]})
    assert again.status_code == 401


def test_forgot_password_does_not_reveal_unknown_email(client, email_sender) -> None:
    register(client)
    known = client.post(f"{API}/auth/forgot-password", json={"email": "alice@example.com"})
    assert len(email_sender.sent) == 1
    unknown = client.post(f"{API}/auth/forgot-password", json={"email": "inconnu@example.com"})
    assert known.status_code == unknown.status_code == 200
    assert known.json() == unknown.json()  # même réponse dans les deux cas
    assert len(email_sender.sent) == 1  # mais aucun email pour le compte inexistant


def _reset(client, code, password="NouveauMdp456", email="alice@example.com"):
    body = {"email": email, "code": code, "new_password": password}
    return client.post(f"{API}/auth/reset-password", json=body)


def test_password_reset_flow(client, email_sender) -> None:
    tokens = register_and_login(client)
    client.post(f"{API}/auth/forgot-password", json={"email": "alice@example.com"})
    assert len(email_sender.sent) == 1
    code = email_sender.sent[0][1]
    assert len(code) == 6 and code.isdigit()  # facile à recopier sur un téléphone

    done = _reset(client, f"{code[:3]} {code[3:]}", email="Alice@Example.com")  # espaces et majuscules tolérés
    assert done.status_code == 200

    assert login(client, password=PASSWORD).status_code == 401  # ancien mot de passe refusé
    assert login(client, password="NouveauMdp456").status_code == 200

    # Les anciennes sessions sont coupées.
    old_session = client.post(f"{API}/auth/refresh", json={"refresh_token": tokens["refresh_token"]})
    assert old_session.status_code == 401

    # Le code ne sert qu'une fois.
    assert _reset(client, code, "Encore789Mdp").status_code == 400


def test_reset_code_belongs_to_one_account(client, email_sender) -> None:
    register(client)
    register(client, "bob@example.com")
    client.post(f"{API}/auth/forgot-password", json={"email": "alice@example.com"})
    code = email_sender.sent[0][1]
    assert _reset(client, code, email="bob@example.com").status_code == 400
    assert _reset(client, code, email="inconnu@example.com").status_code == 400
    assert _reset(client, code).status_code == 200


def test_a_new_request_cancels_the_previous_code(client, email_sender) -> None:
    register(client)
    client.post(f"{API}/auth/forgot-password", json={"email": "alice@example.com"})
    client.post(f"{API}/auth/forgot-password", json={"email": "alice@example.com"})
    first, second = email_sender.sent[0][1], email_sender.sent[1][1]
    if first != second:
        assert _reset(client, first).status_code == 400
    assert _reset(client, second).status_code == 200


def test_five_wrong_codes_cancel_the_code(client, email_sender) -> None:
    register(client)
    client.post(f"{API}/auth/forgot-password", json={"email": "alice@example.com"})
    code = email_sender.sent[0][1]
    wrong = "000000" if code != "000000" else "111111"
    for _ in range(5):
        response = _reset(client, wrong)
        assert response.status_code == 400
        assert response.json()["detail"] == "Code incorrect ou expiré."
    # Même le bon code ne marche plus : on ne peut pas essayer le million de combinaisons.
    assert _reset(client, code).status_code == 400
    # Un nouveau code fonctionne.
    client.post(f"{API}/auth/forgot-password", json={"email": "alice@example.com"})
    assert _reset(client, email_sender.sent[-1][1]).status_code == 200


def test_expired_code_is_refused(client, email_sender, session_factory) -> None:
    from datetime import datetime, timezone

    from app.modules.auth.models import PasswordResetToken

    register(client)
    client.post(f"{API}/auth/forgot-password", json={"email": "alice@example.com"})
    with session_factory() as db:
        for row in db.query(PasswordResetToken):
            row.expires_at = datetime(2020, 1, 1, tzinfo=timezone.utc)
        db.commit()
    assert _reset(client, email_sender.sent[0][1]).status_code == 400
