from datetime import date, timedelta
from decimal import Decimal

from tests.helpers import API, user_headers

URL = f"{API}/transactions"
TODAY = date.today()


def _category_id(client, headers, code: str) -> str:
    categories = client.get(f"{API}/categories", headers=headers).json()
    return next(c["id"] for c in categories if c["code"] == code)


def _expense(client, headers, **overrides):
    body = {
        "type": "EXPENSE",
        "amount": "2500",
        "occurred_on": TODAY.isoformat(),
        "category_id": _category_id(client, headers, "food"),
    }
    body.update(overrides)
    return client.post(URL, json=body, headers=headers)


def _income(client, headers, **overrides):
    body = {"type": "INCOME", "amount": "50000", "occurred_on": TODAY.isoformat()}
    body.update(overrides)
    return client.post(URL, json=body, headers=headers)


# ---------- création ----------


def test_transactions_require_authentication(client, seed) -> None:
    assert client.get(URL).status_code == 401
    assert client.post(URL, json={}).status_code == 401


def test_create_expense(client, seed) -> None:
    headers = user_headers(client)
    response = _expense(client, headers, description="  Riz et poisson  ", payment_method="CASH")
    assert response.status_code == 201
    body = response.json()
    assert body["type"] == "EXPENSE"
    assert body["status"] == "CONFIRMED"
    assert Decimal(body["amount"]) == Decimal("2500")
    assert body["description"] == "Riz et poisson"  # espaces retirés
    assert body["category"]["code"] == "food"
    assert body["payment_method"] == "CASH"


def test_create_income_without_category_is_allowed(client, seed) -> None:
    response = _income(client, user_headers(client), source="Papa", description="Aide du mois")
    assert response.status_code == 201
    assert response.json()["category"] is None
    assert response.json()["source"] == "Papa"


def test_expense_requires_a_category(client, seed) -> None:
    headers = user_headers(client)
    response = client.post(
        URL,
        json={"type": "EXPENSE", "amount": "100", "occurred_on": TODAY.isoformat()},
        headers=headers,
    )
    assert response.status_code == 422


def test_category_type_must_match_transaction_type(client, seed) -> None:
    headers = user_headers(client)
    salary = _category_id(client, headers, "salary")
    assert _expense(client, headers, category_id=salary).status_code == 422
    food = _category_id(client, headers, "food")
    assert _income(client, headers, category_id=food).status_code == 422


def test_source_is_income_only_and_payment_method_is_expense_only(client, seed) -> None:
    headers = user_headers(client)
    assert _expense(client, headers, source="Papa").status_code == 422
    assert _income(client, headers, payment_method="CASH").status_code == 422


def test_invalid_amounts_are_rejected(client, seed) -> None:
    headers = user_headers(client)
    assert _expense(client, headers, amount="0").status_code == 422
    assert _expense(client, headers, amount="-500").status_code == 422
    assert _expense(client, headers, amount="10.505").status_code == 422
    assert _expense(client, headers, amount="beaucoup").status_code == 422


def test_future_dates_depend_on_status(client, seed) -> None:
    headers = user_headers(client)
    future = (TODAY + timedelta(days=5)).isoformat()
    assert _expense(client, headers, occurred_on=future).status_code == 422
    assert _income(client, headers, occurred_on=future).status_code == 422  # confirmé dans le futur
    expected = _income(client, headers, occurred_on=future, status="EXPECTED")
    assert expected.status_code == 201  # un revenu ATTENDU peut être futur
    assert _expense(client, headers, status="EXPECTED").status_code == 422


def test_foreign_or_inactive_category_is_rejected(client, seed) -> None:
    alice = user_headers(client, "alice@example.com")
    bob = user_headers(client, "bob@example.com")
    mine = client.post(f"{API}/categories", json={"name": "Coiffure", "type": "EXPENSE"}, headers=alice).json()

    assert _expense(client, bob, category_id=mine["id"]).status_code == 422  # catégorie d'un autre
    assert _expense(client, alice, category_id=mine["id"]).status_code == 201

    client.patch(f"{API}/categories/{mine['id']}", json={"is_active": False}, headers=alice)
    assert _expense(client, alice, category_id=mine["id"]).status_code == 422  # désactivée
    unknown = "00000000-0000-0000-0000-000000000000"
    assert _expense(client, alice, category_id=unknown).status_code == 422


# ---------- idempotence ----------


def test_idempotency_key_prevents_duplicates(client, seed) -> None:
    headers = user_headers(client)
    key = {"Idempotency-Key": "abc-123"}
    first = _expense(client, {**headers, **key})
    second = _expense(client, {**headers, **key})
    assert first.status_code == 201
    assert second.status_code == 200  # déjà traitée : même résultat, pas de doublon
    assert first.json()["id"] == second.json()["id"]
    assert client.get(URL, headers=headers).json()["total"] == 1


def test_same_idempotency_key_is_independent_between_users(client, seed) -> None:
    key = {"Idempotency-Key": "abc-123"}
    for email in ("alice@example.com", "bob@example.com"):
        headers = {**user_headers(client, email), **key}
        assert _expense(client, headers).status_code == 201


# ---------- consultation, filtres, recherche ----------


def _populate(client, headers) -> None:
    food = _category_id(client, headers, "food")
    transport = _category_id(client, headers, "transport")
    _expense(client, headers, amount="1000", category_id=food, description="Marché", occurred_on=(TODAY - timedelta(days=2)).isoformat())
    _expense(client, headers, amount="2000", category_id=transport, description="Taxi moto", occurred_on=(TODAY - timedelta(days=1)).isoformat())
    _expense(client, headers, amount="3000", category_id=food, description="Restaurant", occurred_on=TODAY.isoformat())
    _income(client, headers, amount="40000", source="Papa", occurred_on=TODAY.isoformat())
    _income(
        client,
        headers,
        amount="25000",
        source="Bourse",
        status="EXPECTED",
        occurred_on=(TODAY + timedelta(days=10)).isoformat(),
    )


def test_list_is_sorted_from_newest_to_oldest(client, seed) -> None:
    headers = user_headers(client)
    _populate(client, headers)
    body = client.get(URL, headers=headers).json()
    dates = [item["occurred_on"] for item in body["items"]]
    assert body["total"] == 5
    assert dates == sorted(dates, reverse=True)


def test_filters(client, seed) -> None:
    headers = user_headers(client)
    _populate(client, headers)
    food = _category_id(client, headers, "food")

    assert client.get(f"{URL}?type=INCOME", headers=headers).json()["total"] == 2
    assert client.get(f"{URL}?type=EXPENSE", headers=headers).json()["total"] == 3
    assert client.get(f"{URL}?status=EXPECTED", headers=headers).json()["total"] == 1
    assert client.get(f"{URL}?category_id={food}", headers=headers).json()["total"] == 2

    start = (TODAY - timedelta(days=1)).isoformat()
    in_range = client.get(f"{URL}?date_from={start}&date_to={TODAY.isoformat()}&type=EXPENSE", headers=headers)
    assert in_range.json()["total"] == 2


def test_search_by_keyword(client, seed) -> None:
    headers = user_headers(client)
    _populate(client, headers)
    assert client.get(f"{URL}?q=taxi", headers=headers).json()["total"] == 1  # description
    assert client.get(f"{URL}?q=papa", headers=headers).json()["total"] == 1  # source
    assert client.get(f"{URL}?q=transport", headers=headers).json()["total"] == 1  # nom de catégorie
    assert client.get(f"{URL}?q=%25", headers=headers).json()["total"] == 0  # "%" cherché tel quel


def test_pagination(client, seed) -> None:
    headers = user_headers(client)
    _populate(client, headers)
    page = client.get(f"{URL}?limit=2&offset=2", headers=headers).json()
    assert page["total"] == 5
    assert len(page["items"]) == 2
    assert page["limit"] == 2 and page["offset"] == 2
    assert client.get(f"{URL}?limit=0", headers=headers).status_code == 422


def test_invalid_period_is_rejected(client, seed) -> None:
    headers = user_headers(client)
    response = client.get(f"{URL}?date_from=2026-02-01&date_to=2026-01-01", headers=headers)
    assert response.status_code == 422


# ---------- isolation ----------


def test_transactions_are_private_to_their_owner(client, seed) -> None:
    alice = user_headers(client, "alice@example.com")
    bob = user_headers(client, "bob@example.com")
    created = _expense(client, alice).json()

    assert client.get(URL, headers=bob).json()["total"] == 0
    assert client.get(f"{URL}/{created['id']}", headers=bob).status_code == 404
    assert client.patch(f"{URL}/{created['id']}", json={"amount": "1"}, headers=bob).status_code == 404
    assert client.delete(f"{URL}/{created['id']}", headers=bob).status_code == 404
    # et l'opération d'Alice est intacte
    assert Decimal(client.get(f"{URL}/{created['id']}", headers=alice).json()["amount"]) == Decimal("2500")


# ---------- modification et suppression ----------


def test_update_transaction(client, seed) -> None:
    headers = user_headers(client)
    created = _expense(client, headers, description="Taxi").json()

    updated = client.patch(
        f"{URL}/{created['id']}", json={"amount": "3000", "payment_method": "MOBILE_MONEY"}, headers=headers
    )
    assert updated.status_code == 200
    assert Decimal(updated.json()["amount"]) == Decimal("3000")
    assert updated.json()["payment_method"] == "MOBILE_MONEY"
    assert updated.json()["description"] == "Taxi"  # champ non envoyé : inchangé

    cleared = client.patch(f"{URL}/{created['id']}", json={"description": None}, headers=headers)
    assert cleared.json()["description"] is None


def test_update_cannot_change_type_or_break_rules(client, seed) -> None:
    headers = user_headers(client)
    expense = _expense(client, headers).json()
    assert client.patch(f"{URL}/{expense['id']}", json={"type": "INCOME"}, headers=headers).status_code == 422
    assert client.patch(f"{URL}/{expense['id']}", json={"amount": None}, headers=headers).status_code == 422
    assert client.patch(f"{URL}/{expense['id']}", json={"category_id": None}, headers=headers).status_code == 422
    assert client.patch(f"{URL}/{expense['id']}", json={"source": "Papa"}, headers=headers).status_code == 422
    assert client.patch(f"{URL}/{expense['id']}", json={"amount": "0"}, headers=headers).status_code == 422


def test_expected_income_can_be_confirmed(client, seed) -> None:
    headers = user_headers(client)
    expected = _income(
        client, headers, status="EXPECTED", occurred_on=(TODAY + timedelta(days=10)).isoformat()
    ).json()
    # Confirmer sans corriger la date (encore dans le futur) est refusé...
    assert client.patch(f"{URL}/{expected['id']}", json={"status": "CONFIRMED"}, headers=headers).status_code == 422
    # ... il faut dire quand l'argent est réellement arrivé.
    confirmed = client.patch(
        f"{URL}/{expected['id']}",
        json={"status": "CONFIRMED", "occurred_on": TODAY.isoformat()},
        headers=headers,
    )
    assert confirmed.status_code == 200
    assert confirmed.json()["status"] == "CONFIRMED"


def test_delete_is_a_soft_delete(client, seed) -> None:
    headers = user_headers(client)
    created = _expense(client, headers).json()
    assert client.delete(f"{URL}/{created['id']}", headers=headers).status_code == 204
    assert client.get(f"{URL}/{created['id']}", headers=headers).status_code == 404
    assert client.get(URL, headers=headers).json()["total"] == 0
    assert client.delete(f"{URL}/{created['id']}", headers=headers).status_code == 404


# ---------- soldes et totaux ----------


def _set_opening_balance(client, headers, amount: str = "100000") -> None:
    response = client.patch(
        f"{API}/profile/me",
        json={"situation": "STUDENT", "opening_balance": amount, "opening_balance_date": TODAY.isoformat()},
        headers=headers,
    )
    assert response.status_code == 200


def test_balance_follows_the_rules_without_double_counting(client, seed) -> None:
    headers = user_headers(client)
    _set_opening_balance(client, headers, "100000")

    _income(client, headers, amount="50000")  # reçu : compte
    expense = _expense(client, headers, amount="20000").json()  # dépense : compte
    _expense(client, headers, amount="5000", occurred_on=(TODAY - timedelta(days=1)).isoformat())  # avant le solde : ignorée
    _income(client, headers, amount="30000", status="EXPECTED", occurred_on=(TODAY + timedelta(days=10)).isoformat())  # attendu : ne compte pas

    body = client.get(f"{URL}/balance", headers=headers).json()
    assert body["currency"] == "XAF"
    assert Decimal(body["opening_balance"]) == Decimal("100000")
    assert Decimal(body["income_confirmed"]) == Decimal("50000")
    assert Decimal(body["expense"]) == Decimal("20000")
    assert Decimal(body["balance"]) == Decimal("130000")
    assert Decimal(body["income_expected"]) == Decimal("30000")

    # Supprimer la dépense recalcule le solde.
    client.delete(f"{URL}/{expense['id']}", headers=headers)
    assert Decimal(client.get(f"{URL}/balance", headers=headers).json()["balance"]) == Decimal("150000")


def test_balance_without_profile_data_starts_from_zero(client, seed) -> None:
    headers = user_headers(client)
    _income(client, headers, amount="1000")
    body = client.get(f"{URL}/balance", headers=headers).json()
    assert Decimal(body["opening_balance"]) == Decimal("0")
    assert Decimal(body["balance"]) == Decimal("1000")


def test_summary_for_a_period(client, seed) -> None:
    headers = user_headers(client)
    _populate(client, headers)
    day = TODAY.isoformat()
    body = client.get(f"{URL}/summary?date_from={day}&date_to={day}", headers=headers).json()
    assert Decimal(body["income_confirmed"]) == Decimal("40000")
    assert Decimal(body["expense"]) == Decimal("3000")
    assert Decimal(body["net"]) == Decimal("37000")
    assert Decimal(body["income_expected"]) == Decimal("0")  # l'attendu est daté dans 10 jours
    assert body["count"] == 2


def test_balance_and_summary_are_private(client, seed) -> None:
    alice = user_headers(client, "alice@example.com")
    bob = user_headers(client, "bob@example.com")
    _income(client, alice, amount="99999")
    assert Decimal(client.get(f"{URL}/balance", headers=bob).json()["balance"]) == Decimal("0")
    assert client.get(f"{URL}/summary", headers=bob).json()["count"] == 0
