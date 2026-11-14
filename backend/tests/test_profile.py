from datetime import date, timedelta
from decimal import Decimal

import pytest

from tests.helpers import API, user_headers

URL = f"{API}/profile/me"


def test_profile_requires_authentication(client) -> None:
    assert client.get(URL).status_code == 401
    assert client.patch(URL, json={"language": "en"}).status_code == 401


def test_first_read_creates_default_profile(client) -> None:
    response = client.get(URL, headers=user_headers(client))
    assert response.status_code == 200
    body = response.json()
    assert body["currency"] == "XAF"
    assert body["language"] == "fr"
    assert body["situation"] is None
    assert body["onboarding_completed"] is False


def test_completing_profile_marks_onboarding_done(client) -> None:
    headers = user_headers(client)
    response = client.patch(
        URL,
        json={
            "situation": "STUDENT",
            "opening_balance": "150000",
            "opening_balance_date": date.today().isoformat(),
            "next_income_date": (date.today() + timedelta(days=10)).isoformat(),
        },
        headers=headers,
    )
    assert response.status_code == 200
    body = response.json()
    assert body["situation"] == "STUDENT"
    assert Decimal(body["opening_balance"]) == Decimal("150000")
    assert body["onboarding_completed"] is True


def test_partial_update_keeps_other_fields(client) -> None:
    headers = user_headers(client)
    client.patch(URL, json={"situation": "EMPLOYEE"}, headers=headers)
    response = client.patch(URL, json={"language": "en"}, headers=headers)
    assert response.json()["situation"] == "EMPLOYEE"
    assert response.json()["language"] == "en"


def test_balance_requires_its_date(client) -> None:
    response = client.patch(URL, json={"opening_balance": "1000"}, headers=user_headers(client))
    assert response.status_code == 422


def test_balance_date_cannot_be_in_the_future(client) -> None:
    response = client.patch(
        URL,
        json={
            "opening_balance": "1000",
            "opening_balance_date": (date.today() + timedelta(days=5)).isoformat(),
        },
        headers=user_headers(client),
    )
    assert response.status_code == 422


@pytest.mark.parametrize(
    "payload",
    [
        {"situation": "ASTRONAUT"},
        {"currency": "xaf"},
        {"currency": None},
        {"language": "es"},
        {"opening_balance": "12.345"},
        {"role": "ADMIN"},  # champ inconnu : refusé, pas ignoré
    ],
)
def test_invalid_updates_are_rejected(client, payload) -> None:
    assert client.patch(URL, json=payload, headers=user_headers(client)).status_code == 422


def test_next_income_date_can_be_cleared(client) -> None:
    headers = user_headers(client)
    target = (date.today() + timedelta(days=7)).isoformat()
    assert client.patch(URL, json={"next_income_date": target}, headers=headers).json()[
        "next_income_date"
    ] == target
    cleared = client.patch(URL, json={"next_income_date": None}, headers=headers)
    assert cleared.status_code == 200
    assert cleared.json()["next_income_date"] is None


def test_profiles_are_isolated_between_users(client) -> None:
    alice = user_headers(client, "alice@example.com")
    bob = user_headers(client, "bob@example.com")
    client.patch(
        URL,
        json={"opening_balance": "999", "opening_balance_date": date.today().isoformat()},
        headers=alice,
    )
    body = client.get(URL, headers=bob).json()
    assert body["opening_balance"] is None
    assert body["onboarding_completed"] is False
