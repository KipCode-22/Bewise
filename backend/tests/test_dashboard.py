from datetime import date, timedelta
from decimal import Decimal

from tests.helpers import API, user_headers

URL = f"{API}/dashboard"
TODAY = date.today()
MONTH = TODAY.strftime("%Y-%m")
PARAMS = {"as_of": TODAY.isoformat(), "month": MONTH}


def _category_id(client, headers, code):
    return next(c["id"] for c in client.get(f"{API}/categories", headers=headers).json() if c["code"] == code)


def _expense(client, headers, amount="2500", code="food", day=TODAY):
    response = client.post(
        f"{API}/transactions",
        json={
            "type": "EXPENSE",
            "amount": amount,
            "occurred_on": day.isoformat(),
            "category_id": _category_id(client, headers, code),
        },
        headers=headers,
    )
    assert response.status_code == 201
    return response.json()


def _income(client, headers, amount="50000", status="CONFIRMED", day=TODAY):
    response = client.post(
        f"{API}/transactions",
        json={"type": "INCOME", "amount": amount, "occurred_on": day.isoformat(), "status": status},
        headers=headers,
    )
    assert response.status_code == 201
    return response.json()


def _profile(client, headers, **fields):
    assert client.patch(f"{API}/profile/me", json=fields, headers=headers).status_code == 200


def _dashboard(client, headers, **params):
    return client.get(URL, params={**PARAMS, **params}, headers=headers)


def test_dashboard_requires_authentication(client, seed) -> None:
    assert client.get(URL).status_code == 401


def test_empty_dashboard_has_zero_totals_and_no_budget(client, seed) -> None:
    headers = user_headers(client)
    body = _dashboard(client, headers).json()

    assert Decimal(body["month"]["expense"]) == 0
    assert body["expense_by_category"] == []
    assert body["budget"]["status"] == "NO_DATE"
    assert body["budget"]["per_day"] is None
    # une ligne par jour depuis le début du mois, sans jour futur
    assert len(body["daily"]) == (TODAY - TODAY.replace(day=1)).days + 1
    assert body["comparison"]["expense_change_pct"] is None


def test_month_totals_categories_and_balance(client, seed) -> None:
    headers = user_headers(client)
    _profile(
        client,
        headers,
        opening_balance="150000",
        opening_balance_date=(TODAY - timedelta(days=3)).isoformat(),
    )
    _expense(client, headers, "2500", "food")
    _expense(client, headers, "1500", "food")
    _expense(client, headers, "1000", "transport")
    _income(client, headers, "50000")
    _income(client, headers, "20000", status="EXPECTED")

    body = _dashboard(client, headers).json()

    assert Decimal(body["month"]["income_confirmed"]) == 50000
    assert Decimal(body["month"]["expense"]) == 5000
    assert Decimal(body["month"]["net"]) == 45000
    assert Decimal(body["month"]["income_expected"]) == 20000  # prévision, à part

    # Le revenu attendu n'entre pas dans le solde : 150 000 + 50 000 - 5 000
    assert Decimal(body["balance"]["balance"]) == 195000

    categories = body["expense_by_category"]
    assert [c["code"] for c in categories] == ["food", "transport"]  # triées de la plus forte à la plus faible
    assert Decimal(categories[0]["amount"]) == 4000
    assert categories[0]["share_pct"] == 80.0
    assert categories[1]["share_pct"] == 20.0


def test_comparison_with_previous_month(client, seed) -> None:
    headers = user_headers(client)
    last_day_of_previous_month = TODAY.replace(day=1) - timedelta(days=1)
    _expense(client, headers, "2000", day=last_day_of_previous_month)
    _expense(client, headers, "3000")

    body = _dashboard(client, headers).json()
    previous = body["comparison"]["previous"]

    assert previous["month"] == last_day_of_previous_month.strftime("%Y-%m")
    assert Decimal(previous["expense"]) == 2000
    assert body["comparison"]["expense_change_pct"] == 50.0


def test_daily_series_matches_the_days_with_activity(client, seed) -> None:
    headers = user_headers(client)
    _expense(client, headers, "2500")
    _income(client, headers, "10000")

    last = _dashboard(client, headers).json()["daily"][-1]

    assert last["date"] == TODAY.isoformat()
    assert Decimal(last["expense"]) == 2500
    assert Decimal(last["income"]) == 10000


def test_budget_per_day_from_balance_and_next_income(client, seed) -> None:
    headers = user_headers(client)
    _profile(
        client,
        headers,
        opening_balance="100000",
        opening_balance_date=TODAY.isoformat(),
        next_income_date=(TODAY + timedelta(days=10)).isoformat(),
    )
    _expense(client, headers, "4000")

    budget = _dashboard(client, headers).json()["budget"]

    assert budget["status"] == "OK"
    assert budget["days_left"] == 10
    assert Decimal(budget["available"]) == 96000
    assert Decimal(budget["per_day"]) == 9600
    # L'utilisateur voit ce qui n'est pas encore pris en compte.
    assert budget["assumptions"]["charges_included"] is True  # étape 5 : charges déduites
    assert Decimal(budget["assumptions"]["charges_due"]) == 0
    # Les sommes réservées pour les objectifs sont maintenant prises en compte (0 s'il n'y en a pas).
    assert budget["assumptions"]["reserved_included"] is True
    assert Decimal(budget["assumptions"]["reserved"]) == 0


def test_budget_is_exhausted_when_balance_is_negative(client, seed) -> None:
    headers = user_headers(client)
    _profile(
        client,
        headers,
        opening_balance="1000",
        opening_balance_date=TODAY.isoformat(),
        next_income_date=(TODAY + timedelta(days=5)).isoformat(),
    )
    _expense(client, headers, "2000")

    budget = _dashboard(client, headers).json()["budget"]

    assert budget["status"] == "EXHAUSTED"
    assert Decimal(budget["per_day"]) == 0


def test_budget_with_a_past_income_date_is_flagged(client, seed) -> None:
    headers = user_headers(client)
    _profile(client, headers, next_income_date=(TODAY - timedelta(days=2)).isoformat())
    assert _dashboard(client, headers).json()["budget"]["status"] == "DATE_PASSED"


def test_deleted_transactions_are_ignored(client, seed) -> None:
    headers = user_headers(client)
    created = _expense(client, headers, "2500")
    assert client.delete(f"{API}/transactions/{created['id']}", headers=headers).status_code == 204

    body = _dashboard(client, headers).json()

    assert Decimal(body["month"]["expense"]) == 0
    assert body["expense_by_category"] == []


def test_dashboard_is_private_to_each_user(client, seed) -> None:
    alice = user_headers(client, "alice@example.com")
    bob = user_headers(client, "bob@example.com")
    _expense(client, alice, "2500")

    body = _dashboard(client, bob).json()

    assert Decimal(body["month"]["expense"]) == 0
    assert body["expense_by_category"] == []


def test_invalid_parameters_are_rejected(client, seed) -> None:
    headers = user_headers(client)
    assert _dashboard(client, headers, month="2026-13").status_code == 422  # mois inexistant
    assert _dashboard(client, headers, month="novembre").status_code == 422
    next_month = (TODAY.replace(day=28) + timedelta(days=5)).strftime("%Y-%m")
    assert _dashboard(client, headers, month=next_month).status_code == 422  # mois pas commencé
    far = (TODAY + timedelta(days=10)).isoformat()
    assert _dashboard(client, headers, as_of=far).status_code == 422  # date locale invraisemblable
