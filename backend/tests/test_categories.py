from app.modules.categories.seed import DEFAULT_COMMON_CATEGORIES
from tests.helpers import API, user_headers

URL = f"{API}/categories"


def _find(categories: list[dict], code: str) -> dict:
    return next(c for c in categories if c["code"] == code)


def test_categories_require_authentication(client, seed) -> None:
    assert client.get(URL).status_code == 401


def test_user_sees_common_categories(client, seed) -> None:
    response = client.get(URL, headers=user_headers(client))
    assert response.status_code == 200
    categories = response.json()
    assert len(categories) == len(DEFAULT_COMMON_CATEGORIES)
    assert all(c["is_common"] for c in categories)
    assert {"food", "salary"} <= {c["code"] for c in categories}


def test_list_can_be_filtered_by_type(client, seed) -> None:
    categories = client.get(f"{URL}?type=INCOME", headers=user_headers(client)).json()
    assert categories and all(c["type"] == "INCOME" for c in categories)


def test_user_creates_personal_category_visible_only_to_owner(client, seed) -> None:
    alice = user_headers(client, "alice@example.com")
    bob = user_headers(client, "bob@example.com")

    created = client.post(URL, json={"name": "Coiffure", "type": "EXPENSE"}, headers=alice)
    assert created.status_code == 201
    assert created.json()["is_common"] is False
    assert created.json()["code"] is None

    assert "Coiffure" in {c["name"] for c in client.get(URL, headers=alice).json()}
    assert "Coiffure" not in {c["name"] for c in client.get(URL, headers=bob).json()}


def test_two_users_can_use_the_same_personal_name(client, seed) -> None:
    for email in ("alice@example.com", "bob@example.com"):
        response = client.post(
            URL, json={"name": "Coiffure", "type": "EXPENSE"}, headers=user_headers(client, email)
        )
        assert response.status_code == 201


def test_duplicate_names_are_rejected_case_insensitively(client, seed) -> None:
    headers = user_headers(client)
    # doublon d'une catégorie commune
    assert client.post(URL, json={"name": "alimentation", "type": "EXPENSE"}, headers=headers).status_code == 409
    # doublon d'une de ses propres catégories
    assert client.post(URL, json={"name": "Coiffure", "type": "EXPENSE"}, headers=headers).status_code == 201
    assert client.post(URL, json={"name": "COIFFURE", "type": "EXPENSE"}, headers=headers).status_code == 409
    # même nom mais type différent : autorisé
    assert client.post(URL, json={"name": "Salaire", "type": "EXPENSE"}, headers=headers).status_code == 201



def test_user_can_rename_and_deactivate_own_category(client, seed) -> None:
    headers = user_headers(client)
    created = client.post(URL, json={"name": "Coiffure", "type": "EXPENSE"}, headers=headers).json()

    renamed = client.patch(f"{URL}/{created['id']}", json={"name": "Beauté"}, headers=headers)
    assert renamed.status_code == 200
    assert renamed.json()["name"] == "Beauté"

    client.patch(f"{URL}/{created['id']}", json={"is_active": False}, headers=headers)
    assert "Beauté" not in {c["name"] for c in client.get(URL, headers=headers).json()}
    with_inactive = client.get(f"{URL}?include_inactive=true", headers=headers).json()
    assert "Beauté" in {c["name"] for c in with_inactive}


def test_user_cannot_modify_common_category(client, seed) -> None:
    headers = user_headers(client)
    food = _find(client.get(URL, headers=headers).json(), "food")
    response = client.patch(f"{URL}/{food['id']}", json={"name": "Piratée"}, headers=headers)
    assert response.status_code == 403


def test_user_cannot_modify_someone_elses_category(client, seed) -> None:
    alice = user_headers(client, "alice@example.com")
    bob = user_headers(client, "bob@example.com")
    created = client.post(URL, json={"name": "Coiffure", "type": "EXPENSE"}, headers=alice).json()
    response = client.patch(f"{URL}/{created['id']}", json={"name": "Piratée"}, headers=bob)
    assert response.status_code == 404  # on ne révèle même pas son existence


def test_invalid_category_payloads_are_rejected(client, seed) -> None:
    headers = user_headers(client)
    assert client.post(URL, json={"name": "   ", "type": "EXPENSE"}, headers=headers).status_code == 422
    assert client.post(URL, json={"name": "x" * 61, "type": "EXPENSE"}, headers=headers).status_code == 422
    assert client.post(URL, json={"name": "Ok", "type": "AUTRE"}, headers=headers).status_code == 422

    created = client.post(URL, json={"name": "Coiffure", "type": "EXPENSE"}, headers=headers).json()
    # le type n'est pas modifiable, et un champ vide est refusé
    assert client.patch(f"{URL}/{created['id']}", json={"type": "INCOME"}, headers=headers).status_code == 422
    assert client.patch(f"{URL}/{created['id']}", json={"name": None}, headers=headers).status_code == 422
