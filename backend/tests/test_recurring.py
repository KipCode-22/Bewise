from datetime import date, timedelta
from decimal import Decimal

from tests.helpers import API, user_headers

URL = f"{API}/recurring-charges"
TODAY = date.today()
DASHBOARD = {"as_of": TODAY.isoformat(), "month": TODAY.strftime("%Y-%m")}


def _category_id(client, headers, code="housing"):
    return next(c["id"] for c in client.get(f"{API}/categories", headers=headers).json() if c["code"] == code)


def _charge(client, headers, **overrides):
    body = {
        "name": "Loyer",
        "amount": "50000",
        "frequency": "MONTHLY",
        "next_due_date": (TODAY + timedelta(days=3)).isoformat(),
        "category_id": _category_id(client, headers),
        **overrides,
    }
    return client.post(URL, json=body, headers=headers)


def _created(client, headers, **overrides):
    response = _charge(client, headers, **overrides)
    assert response.status_code == 201, response.text
    return response.json()


def _pay(client, headers, charge, **extra):
    return client.post(
        f"{URL}/{charge['id']}/pay",
        json={"occurrence_date": charge["next_due_date"], "paid_on": TODAY.isoformat(), **extra},
        headers=headers,
    )


def _budget(client, headers):
    return client.get(f"{API}/dashboard", params=DASHBOARD, headers=headers).json()["budget"]


def _setup_budget(client, headers, balance="100000", income_in=10):
    response = client.patch(
        f"{API}/profile/me",
        json={
            "opening_balance": balance,
            "opening_balance_date": TODAY.isoformat(),
            "next_income_date": (TODAY + timedelta(days=income_in)).isoformat(),
        },
        headers=headers,
    )
    assert response.status_code == 200


def test_requires_authentication(client, seed) -> None:
    assert client.get(URL).status_code == 401


# ---------------------------------------------------------------- création et validation
def test_create_and_read_a_charge(client, seed) -> None:
    headers = user_headers(client)
    created = _created(client, headers, description="Appartement")

    assert created["name"] == "Loyer"
    assert Decimal(created["amount"]) == 50000
    assert created["frequency"] == "MONTHLY"
    assert created["category"]["code"] == "housing"
    assert created["is_active"] is True
    assert client.get(f"{URL}/{created['id']}", headers=headers).json()["description"] == "Appartement"


def test_invalid_charges_are_rejected(client, seed) -> None:
    headers = user_headers(client)
    assert _charge(client, headers, amount="0").status_code == 422
    assert _charge(client, headers, name="   ").status_code == 422
    assert _charge(client, headers, frequency="DAILY").status_code == 422
    assert _charge(client, headers, role="ADMIN").status_code == 422  # champ inconnu
    far = (TODAY + timedelta(days=3000)).isoformat()
    assert _charge(client, headers, next_due_date=far).status_code == 422
    # une catégorie de revenu ne convient pas à une charge
    assert _charge(client, headers, category_id=_category_id(client, headers, "salary")).status_code == 422
    assert _charge(client, headers, category_id="00000000-0000-0000-0000-000000000000").status_code == 422


def test_another_users_category_cannot_be_used(client, seed) -> None:
    alice = user_headers(client, "alice@example.com")
    bob = user_headers(client, "bob@example.com")
    personal = client.post(f"{API}/categories", json={"name": "Coiffure", "type": "EXPENSE"}, headers=alice).json()
    assert _charge(client, bob, category_id=personal["id"]).status_code == 422


def test_list_is_sorted_by_due_date_and_hides_inactive_charges(client, seed) -> None:
    headers = user_headers(client)
    late = _created(client, headers, name="Internet", next_due_date=(TODAY + timedelta(days=20)).isoformat())
    soon = _created(client, headers, name="Loyer", next_due_date=(TODAY + timedelta(days=2)).isoformat())
    paused = _created(client, headers, name="Salle de sport")
    client.patch(f"{URL}/{paused['id']}", json={"is_active": False}, headers=headers)

    names = [c["name"] for c in client.get(URL, headers=headers).json()]
    assert names == [soon["name"], late["name"]]
    with_inactive = [c["name"] for c in client.get(URL, params={"include_inactive": True}, headers=headers).json()]
    assert "Salle de sport" in with_inactive


def test_charges_are_private_to_each_user(client, seed) -> None:
    alice = user_headers(client, "alice@example.com")
    bob = user_headers(client, "bob@example.com")
    charge = _created(client, alice)

    assert client.get(URL, headers=bob).json() == []
    assert client.get(f"{URL}/{charge['id']}", headers=bob).status_code == 404
    assert client.patch(f"{URL}/{charge['id']}", json={"name": "X"}, headers=bob).status_code == 404
    assert client.delete(f"{URL}/{charge['id']}", headers=bob).status_code == 404
    assert _pay(client, bob, charge).status_code == 404


# ---------------------------------------------------------------- modification et suppression
def test_update_changes_only_sent_fields(client, seed) -> None:
    headers = user_headers(client)
    charge = _created(client, headers, description="Appartement")

    updated = client.patch(f"{URL}/{charge['id']}", json={"amount": "55000"}, headers=headers).json()
    assert Decimal(updated["amount"]) == 55000
    assert updated["name"] == "Loyer"
    assert updated["description"] == "Appartement"

    cleared = client.patch(f"{URL}/{charge['id']}", json={"description": None}, headers=headers).json()
    assert cleared["description"] is None
    assert client.patch(f"{URL}/{charge['id']}", json={"name": None}, headers=headers).status_code == 422


def test_delete_hides_the_charge(client, seed) -> None:
    headers = user_headers(client)
    charge = _created(client, headers)
    assert client.delete(f"{URL}/{charge['id']}", headers=headers).status_code == 204
    assert client.get(f"{URL}/{charge['id']}", headers=headers).status_code == 404
    assert client.get(URL, headers=headers).json() == []


# ---------------------------------------------------------------- paiement et échéances passées
def test_paying_creates_a_linked_expense_and_advances_the_due_date(client, seed) -> None:
    headers = user_headers(client)
    charge = _created(client, headers, next_due_date=TODAY.isoformat())

    response = _pay(client, headers, charge)

    assert response.status_code == 200
    body = response.json()
    expense = body["transaction"]
    assert expense["type"] == "EXPENSE"
    assert Decimal(expense["amount"]) == 50000
    assert expense["description"] == "Loyer"
    assert expense["category"]["code"] == "housing"
    assert expense["recurring_charge_id"] == charge["id"]
    assert body["charge"]["next_due_date"] > charge["next_due_date"]  # le mois suivant
    listed = client.get(f"{API}/transactions", headers=headers).json()
    assert listed["total"] == 1


def test_paying_can_use_the_real_amount_and_date(client, seed) -> None:
    headers = user_headers(client)
    charge = _created(client, headers, name="Électricité", category_id=_category_id(client, headers, "utilities"))
    yesterday = (TODAY - timedelta(days=1)).isoformat()

    response = _pay(client, headers, charge, amount="18250", paid_on=yesterday)

    expense = response.json()["transaction"]
    assert Decimal(expense["amount"]) == 18250  # la facture réelle, pas le montant prévu
    assert expense["occurred_on"] == yesterday


def test_the_same_occurrence_cannot_be_paid_twice(client, seed) -> None:
    headers = user_headers(client)
    charge = _created(client, headers)

    assert _pay(client, headers, charge).status_code == 200
    again = _pay(client, headers, charge)  # double appui ou nouvel essai après une coupure réseau

    assert again.status_code == 409
    assert client.get(f"{API}/transactions", headers=headers).json()["total"] == 1  # une seule dépense


def test_a_one_time_charge_ends_after_payment(client, seed) -> None:
    headers = user_headers(client)
    charge = _created(client, headers, name="Frais de scolarité", frequency="ONCE")

    paid = _pay(client, headers, charge).json()["charge"]

    assert paid["is_active"] is False
    assert paid["next_due_date"] == charge["next_due_date"]
    assert _pay(client, headers, charge).status_code == 409


def test_a_paused_charge_cannot_be_paid(client, seed) -> None:
    headers = user_headers(client)
    charge = _created(client, headers)
    client.patch(f"{URL}/{charge['id']}", json={"is_active": False}, headers=headers)
    assert _pay(client, headers, charge).status_code == 409


def test_a_failed_payment_changes_nothing(client, seed) -> None:
    headers = user_headers(client)
    personal = client.post(f"{API}/categories", json={"name": "Coiffure", "type": "EXPENSE"}, headers=headers).json()
    charge = _created(client, headers, category_id=personal["id"])
    client.patch(f"{API}/categories/{personal['id']}", json={"is_active": False}, headers=headers)

    assert _pay(client, headers, charge).status_code == 422  # catégorie désactivée

    after = client.get(f"{URL}/{charge['id']}", headers=headers).json()
    assert after["next_due_date"] == charge["next_due_date"]  # l'échéance n'a pas avancé
    assert client.get(f"{API}/transactions", headers=headers).json()["total"] == 0


def test_a_payment_in_the_future_is_refused(client, seed) -> None:
    headers = user_headers(client)
    charge = _created(client, headers)
    future = (TODAY + timedelta(days=5)).isoformat()
    assert _pay(client, headers, charge, paid_on=future).status_code == 422
    assert client.get(f"{URL}/{charge['id']}", headers=headers).json()["next_due_date"] == charge["next_due_date"]


def test_skipping_advances_without_creating_an_expense(client, seed) -> None:
    headers = user_headers(client)
    charge = _created(client, headers)

    skipped = client.post(f"{URL}/{charge['id']}/skip", json={"occurrence_date": charge["next_due_date"]}, headers=headers)

    assert skipped.status_code == 200
    assert skipped.json()["next_due_date"] > charge["next_due_date"]
    assert client.get(f"{API}/transactions", headers=headers).json()["total"] == 0
    wrong = client.post(f"{URL}/{charge['id']}/skip", json={"occurrence_date": charge["next_due_date"]}, headers=headers)
    assert wrong.status_code == 409  # cette échéance est déjà passée


# ---------------------------------------------------------------- budget du jour
def test_upcoming_charges_are_deducted_from_the_daily_budget(client, seed) -> None:
    headers = user_headers(client)
    _setup_budget(client, headers, balance="100000", income_in=10)
    _created(client, headers, amount="30000", next_due_date=(TODAY + timedelta(days=3)).isoformat())

    budget = _budget(client, headers)

    assert budget["status"] == "OK"
    assert Decimal(budget["assumptions"]["charges_due"]) == 30000
    assert budget["assumptions"]["charges_included"] is True
    assert budget["assumptions"]["charges_until"] == (TODAY + timedelta(days=10)).isoformat()
    assert Decimal(budget["available"]) == 70000
    assert Decimal(budget["per_day"]) == 7000


def test_charges_after_the_next_income_and_paused_ones_are_not_deducted(client, seed) -> None:
    headers = user_headers(client)
    _setup_budget(client, headers, balance="100000", income_in=10)
    _created(client, headers, name="Après le revenu", next_due_date=(TODAY + timedelta(days=15)).isoformat())
    paused = _created(client, headers, name="Suspendue", next_due_date=(TODAY + timedelta(days=2)).isoformat())
    client.patch(f"{URL}/{paused['id']}", json={"is_active": False}, headers=headers)

    assert Decimal(_budget(client, headers)["assumptions"]["charges_due"]) == 0


def test_a_weekly_charge_counts_every_due_date_before_the_next_income(client, seed) -> None:
    headers = user_headers(client)
    _setup_budget(client, headers, income_in=10)
    _created(
        client, headers, name="Transport", amount="1000", frequency="WEEKLY",
        next_due_date=(TODAY + timedelta(days=2)).isoformat(),
    )  # fmt: skip

    assert Decimal(_budget(client, headers)["assumptions"]["charges_due"]) == 2000  # J+2 et J+9


def test_an_overdue_charge_is_counted_once(client, seed) -> None:
    headers = user_headers(client)
    _setup_budget(client, headers, income_in=10)
    _created(
        client, headers, name="Transport", amount="1000", frequency="WEEKLY",
        next_due_date=(TODAY - timedelta(days=20)).isoformat(),
    )  # fmt: skip

    # 1 échéance en retard + J+1 et J+8 : trois fois 1 000, et non une par semaine manquée
    assert Decimal(_budget(client, headers)["assumptions"]["charges_due"]) == 3000


def test_paying_a_charge_does_not_count_it_twice(client, seed) -> None:
    headers = user_headers(client)
    _setup_budget(client, headers, balance="100000", income_in=10)
    charge = _created(client, headers, amount="30000", next_due_date=(TODAY + timedelta(days=3)).isoformat())
    before = _budget(client, headers)
    assert Decimal(before["available"]) == 70000  # 100 000 - 30 000 de charge à venir

    assert _pay(client, headers, charge).status_code == 200
    after = _budget(client, headers)

    # La charge est devenue une dépense payée : le solde baisse de 30 000 et la charge à venir disparaît.
    # Le budget disponible ne change pas (pas de déduction en double).
    assert Decimal(after["assumptions"]["balance"]) == 70000
    assert Decimal(after["assumptions"]["charges_due"]) == 0
    assert Decimal(after["available"]) == 70000


def test_without_next_income_date_charges_of_the_next_30_days_are_shown(client, seed) -> None:
    headers = user_headers(client)
    client.patch(
        f"{API}/profile/me",
        json={"opening_balance": "100000", "opening_balance_date": TODAY.isoformat()},
        headers=headers,
    )
    _created(client, headers, amount="20000", next_due_date=(TODAY + timedelta(days=5)).isoformat())

    budget = _budget(client, headers)

    assert budget["status"] == "NO_DATE"
    assert budget["per_day"] is None
    assert Decimal(budget["assumptions"]["charges_due"]) == 20000
    assert budget["assumptions"]["charges_until"] == (TODAY + timedelta(days=30)).isoformat()
