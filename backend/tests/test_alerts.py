from datetime import datetime, timedelta, timezone
from decimal import Decimal

from tests.helpers import API, user_headers

URL = f"{API}/alerts"
# Date UTC, comme le serveur : les jours restants ne dépendent pas du fuseau de la machine de test.
TODAY = datetime.now(timezone.utc).date()


def _alerts(client, headers, **params):
    return client.get(URL, params={"as_of": TODAY.isoformat(), **params}, headers=headers)


def _types(client, headers, **params):
    return [a["type"] for a in _alerts(client, headers, **params).json()]


def _category_id(client, headers, code):
    return next(c["id"] for c in client.get(f"{API}/categories", headers=headers).json() if c["code"] == code)


def _charge(client, headers, name="Loyer", amount="50000", days=2):
    response = client.post(
        f"{API}/recurring-charges",
        json={
            "name": name,
            "amount": amount,
            "frequency": "MONTHLY",
            "next_due_date": (TODAY + timedelta(days=days)).isoformat(),
            "category_id": _category_id(client, headers, "housing"),
        },
        headers=headers,
    )
    assert response.status_code == 201, response.text
    return response.json()


def _fund(client, headers, balance="100000"):
    response = client.patch(
        f"{API}/profile/me",
        json={"opening_balance": balance, "opening_balance_date": TODAY.isoformat()},
        headers=headers,
    )
    assert response.status_code == 200


def _funded_user(client, email="alice@example.com", balance="500000"):
    """Utilisateur qui a de quoi payer ses charges.

    Sans solde, des charges à payer rendent le budget NÉGATIF (disponible = solde - charges dues) : l'alerte
    BUDGET_EXHAUSTED est alors LÉGITIME. Elle polluerait les tests qui veulent isoler une alerte de charge.
    Rappel : sans date de prochain revenu, le budget regarde les 30 prochains jours ; une charge mensuelle en retard
    compte donc DEUX échéances (la retardataire + celle du mois suivant), soit 2 x 50 000 = 100 000 pour un loyer.
    """
    headers = user_headers(client, email)
    _fund(client, headers, balance)
    return headers


def _spend(client, headers, amount):
    response = client.post(
        f"{API}/transactions",
        json={
            "type": "EXPENSE",
            "amount": amount,
            "occurred_on": TODAY.isoformat(),
            "category_id": _category_id(client, headers, "food"),
        },
        headers=headers,
    )
    assert response.status_code == 201, response.text


def _goal(client, headers, name="Ordinateur", target="100000", days=10):
    response = client.post(
        f"{API}/goals",
        json={"name": name, "target_amount": target, "deadline": (TODAY + timedelta(days=days)).isoformat()},
        headers=headers,
    )
    assert response.status_code == 201, response.text
    return response.json()


def test_alerts_require_authentication(client, seed) -> None:
    assert client.get(URL).status_code == 401


def test_a_new_user_has_no_alert(client, seed) -> None:
    assert _alerts(client, user_headers(client)).json() == []


def test_overdue_charge_is_a_high_alert_with_its_factors(client, seed) -> None:
    headers = _funded_user(client)
    _charge(client, headers, "Loyer", "50000", days=-3)

    alerts = _alerts(client, headers).json()

    assert [a["type"] for a in alerts] == ["CHARGE_OVERDUE"]
    alert = alerts[0]
    assert alert["severity"] == "HIGH"
    assert alert["subject_name"] == "Loyer"
    assert alert["days"] == 3
    assert Decimal(alert["amount"]) == 50000
    assert {f["code"] for f in alert["factors"]} == {"amount", "due_date", "days_overdue"}
    assert alert["dismissed"] is False


def test_charge_due_soon_but_not_a_distant_one(client, seed) -> None:
    headers = _funded_user(client)
    _charge(client, headers, "Internet", "15000", days=2)
    _charge(client, headers, "Assurance", "30000", days=10)

    alerts = _alerts(client, headers).json()

    assert [(a["type"], a["subject_name"], a["days"]) for a in alerts] == [("CHARGE_DUE_SOON", "Internet", 2)]


def test_overspent_budget_raises_a_high_alert(client, seed) -> None:
    headers = user_headers(client)
    _fund(client, headers, "1000")
    _spend(client, headers, "2000")

    alerts = _alerts(client, headers).json()

    assert [a["type"] for a in alerts] == ["BUDGET_EXHAUSTED"]
    assert Decimal(alerts[0]["amount"]) == -1000
    assert "balance" in {f["code"] for f in alerts[0]["factors"]}


def test_tight_budget_is_compared_with_usual_spending(client, seed) -> None:
    headers = user_headers(client)
    _fund(client, headers, "40000")
    _spend(client, headers, "30000")  # moyenne sur 30 jours : 1 000 par jour
    client.patch(
        f"{API}/profile/me", json={"next_income_date": (TODAY + timedelta(days=40)).isoformat()}, headers=headers
    )

    alerts = _alerts(client, headers).json()

    assert [a["type"] for a in alerts] == ["BUDGET_LOW"]  # 10 000 sur 40 jours = 250 par jour, sous la moitié de 1 000
    factors = {f["code"]: f["value"] for f in alerts[0]["factors"]}
    assert Decimal(factors["per_day"]) == 250
    assert Decimal(factors["average_daily_expense"]) == 1000


def test_goal_past_its_deadline_and_goal_at_risk(client, seed) -> None:
    headers = user_headers(client)
    _goal(client, headers, "Dépassé", days=-1)  # un jour de tolérance sur l'échéance
    _goal(client, headers, "Risque", days=10)

    alerts = {a["subject_name"]: a for a in _alerts(client, headers).json()}

    assert alerts["Dépassé"]["type"] == "GOAL_OVERDUE" and alerts["Dépassé"]["severity"] == "HIGH"
    assert alerts["Risque"]["type"] == "GOAL_AT_RISK" and alerts["Risque"]["severity"] == "MEDIUM"
    assert {f["code"] for f in alerts["Risque"]["factors"]} >= {"target", "saved", "remaining", "deadline", "progress"}


def test_goal_on_track_raises_no_alert(client, seed) -> None:
    headers = user_headers(client)
    _fund(client, headers, "500000")
    goal = _goal(client, headers, target="100000", days=10)
    client.post(
        f"{API}/goals/{goal['id']}/contributions", json={"kind": "ADD", "amount": "60000"}, headers=headers
    )

    assert _types(client, headers) == []


def test_alerts_come_most_serious_first(client, seed) -> None:
    headers = _funded_user(client)
    _charge(client, headers, "Proche", days=1)
    _charge(client, headers, "Retard", days=-2)

    alerts = _alerts(client, headers).json()

    assert [(a["severity"], a["subject_name"]) for a in alerts] == [("HIGH", "Retard"), ("MEDIUM", "Proche")]


def test_charges_without_money_exhaust_the_budget(client, seed) -> None:
    """Sans solde, des charges à payer épuisent le budget : l'alerte est voulue, elle n'est pas un défaut."""
    headers = user_headers(client)  # aucun solde de départ : solde calculé = 0
    client.patch(
        f"{API}/profile/me", json={"next_income_date": (TODAY + timedelta(days=20)).isoformat()}, headers=headers
    )
    _charge(client, headers, "Loyer", "50000", days=2)

    alerts = _alerts(client, headers).json()

    # La plus grave d'abord : le budget, puis la charge qui arrive.
    assert [a["type"] for a in alerts] == ["BUDGET_EXHAUSTED", "CHARGE_DUE_SOON"]
    factors = {f["code"]: Decimal(f["value"]) for f in alerts[0]["factors"] if f["kind"] == "money"}
    assert Decimal(alerts[0]["amount"]) == -50000
    assert factors["balance"] == 0
    assert factors["charges_due"] == 50000
    assert factors["available"] == -50000  # 0 - 50 000 - 0


def test_an_overdue_monthly_charge_counts_twice_in_thirty_days(client, seed) -> None:
    """Un loyer mensuel en retard compte DEUX échéances sur 30 jours : c'est elle qui donne -100 000, pas un bug."""
    headers = user_headers(client)  # aucun solde, aucune date de prochain revenu : horizon de 30 jours
    _charge(client, headers, "Loyer", "50000", days=-3)

    alerts = _alerts(client, headers).json()
    budget_alert = next(a for a in alerts if a["type"] == "BUDGET_EXHAUSTED")
    factors = {f["code"]: Decimal(f["value"]) for f in budget_alert["factors"] if f["kind"] == "money"}

    assert factors["charges_due"] == 100000  # le loyer en retard + celui du mois suivant (dans 27 jours)
    assert Decimal(budget_alert["amount"]) == -100000


def test_dismissed_alert_is_hidden_unless_requested(client, seed) -> None:
    headers = _funded_user(client)
    _charge(client, headers, "Loyer", days=-3)
    key = _alerts(client, headers).json()[0]["key"]

    assert client.post(f"{URL}/dismiss", json={"key": key}, headers=headers).status_code == 204
    assert client.post(f"{URL}/dismiss", json={"key": key}, headers=headers).status_code == 204  # idempotent

    assert _alerts(client, headers).json() == []
    shown = _alerts(client, headers, include_dismissed="true").json()
    assert [(a["key"], a["dismissed"]) for a in shown] == [(key, True)]


def test_alert_returns_when_the_situation_changes(client, seed) -> None:
    headers = _funded_user(client)
    charge = _charge(client, headers, "Loyer", days=-3)
    key = _alerts(client, headers).json()[0]["key"]
    client.post(f"{URL}/dismiss", json={"key": key}, headers=headers)

    # Le loyer est passé à une autre échéance (il est modifié) : c'est une nouvelle situation, donc une nouvelle alerte.
    moved = (TODAY - timedelta(days=5)).isoformat()
    assert client.patch(f"{API}/recurring-charges/{charge['id']}", json={"next_due_date": moved}, headers=headers).status_code == 200

    alerts = _alerts(client, headers).json()
    assert len(alerts) == 1 and alerts[0]["key"] != key and alerts[0]["days"] == 5


def test_paying_the_charge_clears_its_alert(client, seed) -> None:
    headers = _funded_user(client)
    charge = _charge(client, headers, "Loyer", days=-1)
    assert _types(client, headers) == ["CHARGE_OVERDUE"]

    paid = client.post(
        f"{API}/recurring-charges/{charge['id']}/pay",
        json={"occurrence_date": charge["next_due_date"]},
        headers=headers,
    )

    assert paid.status_code == 200, paid.text
    assert _types(client, headers) == []


def test_alerts_and_dismissals_are_private_to_each_user(client, seed) -> None:
    alice = _funded_user(client, "alice@example.com")
    bob = user_headers(client, "bob@example.com")
    _charge(client, alice, "Loyer", days=-3)
    key = _alerts(client, alice).json()[0]["key"]

    assert _alerts(client, bob).json() == []
    client.post(f"{URL}/dismiss", json={"key": key}, headers=bob)  # sans effet sur celles d'Alice
    assert len(_alerts(client, alice).json()) == 1


def test_invalid_inputs_are_rejected(client, seed) -> None:
    headers = user_headers(client)
    assert _alerts(client, headers, as_of=(TODAY + timedelta(days=10)).isoformat()).status_code == 422
    assert client.post(f"{URL}/dismiss", json={"key": "  "}, headers=headers).status_code == 422
    assert client.post(f"{URL}/dismiss", json={"key": "x" * 121}, headers=headers).status_code == 422
    assert client.post(f"{URL}/dismiss", json={"key": "ok", "extra": 1}, headers=headers).status_code == 422
