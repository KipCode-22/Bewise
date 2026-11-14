import uuid
from datetime import timedelta

import jwt
import pytest

from app.core.security import (
    create_access_token,
    decode_access_token,
    hash_password,
    hash_token,
    verify_password,
)


def test_password_hash_is_not_plaintext_and_verifies() -> None:
    hashed = hash_password("Motdepasse123")
    assert hashed != "Motdepasse123"
    assert verify_password("Motdepasse123", hashed)
    assert not verify_password("autre-mot-de-passe", hashed)


def test_same_password_gives_different_hashes() -> None:
    assert hash_password("Motdepasse123") != hash_password("Motdepasse123")  # sel aléatoire


def test_access_token_roundtrip() -> None:
    user_id = uuid.uuid4()
    payload = decode_access_token(create_access_token(user_id, "USER"))
    assert payload["sub"] == str(user_id)
    assert payload["role"] == "USER"


def test_expired_access_token_is_rejected() -> None:
    token = create_access_token(uuid.uuid4(), "USER", expires_delta=timedelta(seconds=-1))
    with pytest.raises(jwt.ExpiredSignatureError):
        decode_access_token(token)


def test_tampered_access_token_is_rejected() -> None:
    token = create_access_token(uuid.uuid4(), "USER")
    with pytest.raises(jwt.PyJWTError):
        decode_access_token(token[:-2] + ("AA" if not token.endswith("AA") else "BB"))


def test_hash_token_is_deterministic() -> None:
    assert hash_token("abc") == hash_token("abc")
    assert hash_token("abc") != hash_token("abd")
