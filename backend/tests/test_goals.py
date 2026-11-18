from datetime import datetime, timedelta, timezone
from decimal import Decimal

from tests.helpers import API, user_headers

URL = f"{API}/goals"
# Date UTC, comme le serveur : les jours restants et les efforts ne dépendent pas du fuseau de la machine de test.
TODAY = datetime.now(timezone.utc).date()
DASHBOARD_PARAMS = {"as_of": TODAY.isoformat(), "month": TODAY.strftime("%Y-%m")}


def _create(client, headers, **fields):
    body = {"name": "Ordinateur", "target_amount": "300000", **fields}
    response = client.post(URL, json=body, headers=headers)
    assert response.status_code == 201, response.text
    return response.json()


def _contribute(client, headers, goal_id, amount, kind="ADD", key=None, **fields):
    extra = {"Idempotency-Key": key} if key else {}
    return client.post(
        f"{URL}/{goal_id}/contributions",
        json={"kind": kind, "amount": amount, **fields},
        headers={**headers, **extra},
    )


def _fund(client, headers, balance="100000"):
    """Donne un solde de départ : on ne peut mettre de côté que de l'argent qu'on a."""
    response = client.patch(
        f"{API}/profile/me",
        json={"opening_balance": balance, "opening_balance_date": TODAY.isoformat()},
        headers=headers,
    )
    assert response.status_code == 200


def _budget(client, headers):
    return client.get(f"{API}/dashboard", params=DASHBOARD_PARAMS, headers=headers).json()["budget"]


def test_goals_require_authentication(client, seed) -> None:
    assert client.get(URL).status_code == 401


def test_create_goal_returns_progress_fields(client, seed) -> None:
    headers = user_headers(client)
    goal = _create(client, headers, priority="HIGH", description="  Pour les cours  ")

    assert Decimal(goal["saved_amount"]) == 0
    assert Decimal(goal["remaining_amount"]) == 300000
    assert goal["progress_pct"] == 0.0
    assert goal["state"] == "IN_PROGRESS"
    assert goal["status"] == "ACTIVE"
    assert goal["priority"] == "HIGH"
    assert goal["description"] == "Pour les cours"
    assert goal["weekly_effort"] is None  # pas d'échéance : pas d'effort à calculer
    assert goal["contributions"] == []


def test_effort_is_computed_from_the_deadline(client, seed) -> None:
    headers = user_headers(client)
    goal = _create(client, headers, target_amount="120000", deadline=(TODAY + timedelta(days=60)).isoformat())

    assert goal["days_left"] == 60
    assert Decimal(goal["weekly_effort"]) == 13334
    assert Decimal(goal["monthly_effort"]) == 60000


def test_contributions_build_the_saved_amount_and_history(client, seed) -> None:
    headers = user_headers(client)
    _fund(client, headers)
    goal = _create(client, headers)

    assert _contribute(client, headers, goal["id"], "30000", note="Prime").status_code == 201
    after_withdraw = _contribute(client, headers, goal["id"], "10000", kind="WITHDRAW").json()

    assert Decimal(after_withdraw["saved_amount"]) == 20000
    assert Decimal(after_withdraw["remaining_amount"]) == 280000
    assert after_withdraw["progress_pct"] == 6.7
    assert [c["kind"] for c in after_withdraw["contributions"]] == ["WITHDRAW", "ADD"]  # le plus récent d'abord
    assert after_withdraw["contributions"][1]["note"] == "Prime"


def test_reaching_the_target_marks_the_goal_reached(client, seed) -> None:
    headers = user_headers(client)
    _fund(client, headers, "500000")
    goal = _create(client, headers, target_amount="100000", deadline=(TODAY + timedelta(days=30)).isoformat())

    body = _contribute(client, headers, goal["id"], "100000").json()

    assert body["state"] == "REACHED"
    assert Decimal(body["remaining_amount"]) == 0
    assert body["progress_pct"] == 100.0
    assert body["weekly_effort"] is None


def test_cannot_withdraw_more_than_what_is_set_aside(client, seed) -> None:
    headers = user_headers(client)
    _fund(client, headers)
    goal = _create(client, headers)
    _contribute(client, headers, goal["id"], "5000")

    assert _contribute(client, headers, goal["id"], "5001", kind="WITHDRAW").status_code == 422
    assert _contribute(client, headers, goal["id"], "5000", kind="WITHDRAW").status_code == 201


def test_cannot_set_aside_money_that_is_not_available(client, seed) -> None:
    headers = user_headers(client)
    _fund(client, headers, "100000")
    first = _create(client, headers, name="Ordinateur")
    second = _create(client, headers, name="Voyage")

    assert _contribute(client, headers, first["id"], "60000").status_code == 201
    # Il ne reste que 40 000 de disponibles : la réservation d'un autre objectif compte aussi.
    assert _contribute(client, headers, second["id"], "40001").status_code == 422
    assert _contribute(client, headers, second["id"], "40000").status_code == 201


def test_reserved_money_is_deducted_from_the_daily_budget_but_not_from_the_balance(client, seed) -> None:
    headers = user_headers(client)
    _fund(client, headers, "100000")
    client.patch(
        f"{API}/profile/me", json={"next_income_date": (TODAY + timedelta(days=10)).isoformat()}, headers=headers
    )
    assert Decimal(_budget(client, headers)["per_day"]) == 10000

    goal = _create(client, headers)
    _contribute(client, headers, goal["id"], "30000")
    dashboard = client.get(f"{API}/dashboard", params=DASHBOARD_PARAMS, headers=headers).json()
    budget = dashboard["budget"]

    assert Decimal(budget["available"]) == 70000
    assert Decimal(budget["per_day"]) == 7000
    assert Decimal(budget["assumptions"]["reserved"]) == 30000
    assert budget["assumptions"]["reserved_included"] is True
    # Le solde, lui, ne bouge pas : rien n'est sorti, l'argent est seulement mis de côté.
    assert Decimal(dashboard["balance"]["balance"]) == 100000


def test_archiving_a_goal_releases_the_reservation(client, seed) -> None:
    headers = user_headers(client)
    _fund(client, headers, "100000")
    client.patch(
        f"{API}/profile/me", json={"next_income_date": (TODAY + timedelta(days=10)).isoformat()}, headers=headers
    )
    goal = _create(client, headers)
    _contribute(client, headers, goal["id"], "30000")
    assert Decimal(_budget(client, headers)["per_day"]) == 7000

    archived = client.patch(f"{URL}/{goal['id']}", json={"status": "ARCHIVED"}, headers=headers)

    assert archived.status_code == 200
    assert Decimal(_budget(client, headers)["per_day"]) == 10000  # plus de double comptage une fois l'achat fait
    assert _contribute(client, headers, goal["id"], "1000").status_code == 409  # plus de mise de côté possible


def test_deleting_a_goal_releases_the_reservation_and_hides_it(client, seed) -> None:
    headers = user_headers(client)
    _fund(client, headers)
    goal = _create(client, headers)
    _contribute(client, headers, goal["id"], "30000")

    assert client.delete(f"{URL}/{goal['id']}", headers=headers).status_code == 204

    assert client.get(f"{URL}/{goal['id']}", headers=headers).status_code == 404
    assert client.get(URL, headers=headers).json() == []
    assert Decimal(_budget(client, headers)["assumptions"]["reserved"]) == 0


def test_same_idempotency_key_sets_the_money_aside_once(client, seed) -> None:
    headers = user_headers(client)
    _fund(client, headers)
    goal = _create(client, headers)

    first = _contribute(client, headers, goal["id"], "10000", key="abc-123")
    retry = _contribute(client, headers, goal["id"], "10000", key="abc-123")

    assert first.status_code == 201
    assert retry.status_code == 200  # déjà traitée
    assert Decimal(retry.json()["saved_amount"]) == 10000  # comptée une seule fois
    assert len(retry.json()["contributions"]) == 1


def test_list_orders_by_priority_then_deadline_and_hides_archived(client, seed) -> None:
    headers = user_headers(client)
    _create(client, headers, name="Faible", priority="LOW")
    _create(client, headers, name="Urgent", priority="HIGH", deadline=(TODAY + timedelta(days=90)).isoformat())
    _create(client, headers, name="Urgent bientôt", priority="HIGH", deadline=(TODAY + timedelta(days=10)).isoformat())
    old = _create(client, headers, name="Ancien")
    client.patch(f"{URL}/{old['id']}", json={"status": "ARCHIVED"}, headers=headers)

    names = [g["name"] for g in client.get(URL, headers=headers).json()]
    assert names == ["Urgent bientôt", "Urgent", "Faible"]

    with_archived = [g["name"] for g in client.get(f"{URL}?include_archived=true", headers=headers).json()]
    assert with_archived[-1] == "Ancien"  # les objectifs archivés passent en dernier


def test_update_goal_partially_and_clear_the_deadline(client, seed) -> None:
    headers = user_headers(client)
    goal = _create(client, headers, deadline=(TODAY + timedelta(days=30)).isoformat())

    updated = client.patch(
        f"{URL}/{goal['id']}", json={"name": "Laptop", "target_amount": "250000", "deadline": None}, headers=headers
    ).json()

    assert updated["name"] == "Laptop"
    assert Decimal(updated["target_amount"]) == 250000
    assert updated["deadline"] is None
    assert updated["priority"] == "MEDIUM"  # champ non envoyé : inchangé
    assert client.patch(f"{URL}/{goal['id']}", json={"name": None}, headers=headers).status_code == 422


def test_goals_are_private_to_each_user(client, seed) -> None:
    alice = user_headers(client, "alice@example.com")
    bob = user_headers(client, "bob@example.com")
    _fund(client, alice)
    goal = _create(client, alice)

    assert client.get(URL, headers=bob).json() == []
    assert client.get(f"{URL}/{goal['id']}", headers=bob).status_code == 404
    assert client.patch(f"{URL}/{goal['id']}", json={"name": "Piraté"}, headers=bob).status_code == 404
    assert client.delete(f"{URL}/{goal['id']}", headers=bob).status_code == 404
    assert _contribute(client, bob, goal["id"], "1000").status_code == 404


def test_invalid_inputs_are_rejected(client, seed) -> None:
    headers = user_headers(client)
    goal = _create(client, headers)
    _fund(client, headers)

    def post(**fields):
        return client.post(URL, json={"name": "X", "target_amount": "1000", **fields}, headers=headers)

    assert post(target_amount="0").status_code == 422
    assert post(target_amount="-5").status_code == 422
    assert post(name="   ").status_code == 422
    assert post(priority="URGENT").status_code == 422
    assert post(deadline=(TODAY - timedelta(days=30)).isoformat()).status_code == 422
    assert post(unknown="x").status_code == 422
    assert _contribute(client, headers, goal["id"], "-10").status_code == 422
    assert _contribute(client, headers, goal["id"], "0").status_code == 422
    future = (TODAY + timedelta(days=10)).isoformat()
    assert _contribute(client, headers, goal["id"], "1000", contributed_on=future).status_code == 422
