from tests.helpers import API, user_headers

URL = f"{API}/profile/me"


def test_display_name_is_empty_by_default(client) -> None:
    body = client.get(URL, headers=user_headers(client)).json()
    assert body["display_name"] is None


def test_display_name_can_be_set_and_is_trimmed(client) -> None:
    headers = user_headers(client)
    response = client.patch(URL, json={"display_name": "  Aïcha K.  "}, headers=headers)
    assert response.status_code == 200
    assert response.json()["display_name"] == "Aïcha K."
    assert client.get(URL, headers=headers).json()["display_name"] == "Aïcha K."


def test_empty_or_null_display_name_clears_it(client) -> None:
    headers = user_headers(client)
    client.patch(URL, json={"display_name": "Awa"}, headers=headers)

    assert client.patch(URL, json={"display_name": "   "}, headers=headers).json()["display_name"] is None

    client.patch(URL, json={"display_name": "Awa"}, headers=headers)
    assert client.patch(URL, json={"display_name": None}, headers=headers).json()["display_name"] is None


def test_display_name_is_limited_to_60_characters(client) -> None:
    headers = user_headers(client)
    assert client.patch(URL, json={"display_name": "x" * 61}, headers=headers).status_code == 422
    assert client.patch(URL, json={"display_name": "x" * 60}, headers=headers).status_code == 200


def test_updating_other_fields_keeps_the_name(client) -> None:
    headers = user_headers(client)
    client.patch(URL, json={"display_name": "Awa"}, headers=headers)
    response = client.patch(URL, json={"language": "en"}, headers=headers)
    assert response.json()["display_name"] == "Awa"


def test_display_name_is_private_to_each_user(client) -> None:
    alice = user_headers(client, "alice@example.com")
    bob = user_headers(client, "bob@example.com")
    client.patch(URL, json={"display_name": "Alice"}, headers=alice)
    assert client.get(URL, headers=bob).json()["display_name"] is None
