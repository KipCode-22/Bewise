"""Routes /simulator : achat simulé et scénario d'économie, cohérents avec le budget du jour. Rien n'est enregistré."""
from datetime import datetime, timedelta, timezone
from decimal import Decimal

from tests.helpers import API, user_headers

URL = f"{API}/simulator"
# Date UTC, comme le serveur.
TODAY = datetime.now(timezone.utc).date()
D = Decimal


def _iso(days: int) -> str:
    return (TODAY + timedelta(days=days)).isoformat()


def _fund(client, headers, balance="100000", next_income_days=10, since_days=-120):
    body = {"opening_balance": balance, "opening_balance_date": _iso(since_days)}
    if next_income_days is not None:
        body["next_income_date"] = _iso(next_income_days)
    assert client.patch(f"{API}/profile/me", json=body, headers=headers).status_code == 200


def _category(client, headers, code):
    return next(c["id"] for c in client.get(f"{API}/categories", headers=headers).json() if c["code"] == code)


def _expense(client, headers, amount, days_ago, code="food"):
    response = client.post(
        f"{API}/transactions",
        json={
            "type": "EXPENSE",
            "amount": amount,
            "occurred_on": _iso(-days_ago),
            "category_id": _category(client, headers, code),
        },
        headers=headers,
    )
    assert response.status_code == 201, response.text


def _goal(client, headers, name="Ordinateur", target="300000", saved=None, deadline_days=None):
    body = {"name": name, "target_amount": target}
    if deadline_days is not None:
        body["deadline"] = _iso(deadline_days)
    goal = client.post(f"{API}/goals", json=body, headers=headers).json()
    if saved:
        response = client.post(f"{API}/goals/{goal['id']}/contributions", json={"amount": saved}, headers=headers)
        assert response.status_code == 201, response.text
    return goal


def _simulate(client, headers, **fields):
    body = {"name": "Téléphone", "amount": "30000", **fields}
    return client.post(f"{URL}/purchase", json=body, params={"as_of": TODAY.isoformat()}, headers=headers)


def _ok(client, headers, **fields):
    response = _simulate(client, headers, **fields)
    assert response.status_code == 200, response.text
    return response.json()


# ---------- Accès et validation ----------
def test_simulator_requires_authentication(client, seed) -> None:
    assert client.post(f"{URL}/purchase", json={"name": "x", "amount": "1"}).status_code == 401
    assert client.post(f"{URL}/savings", json={}).status_code == 401


def test_invalid_requests_are_rejected(client, seed) -> None:
    headers = user_headers(client)
    other = user_headers(client, "bob@example.com")
    bob_goal = _goal(client, other)

    def status(**fields):
        return _simulate(client, headers, **fields).status_code

    assert status(purchase_date=_iso(-3)) == 422  # date passée
    assert status(purchase_date=_iso(800)) == 422  # trop loin
    assert status(options=[{"kind": "INSTALLMENTS"}]) == 422  # nombre d'échéances manquant
    assert status(options=[{"kind": "CASH", "count": 3}]) == 422  # champ inutile
    assert status(options=[{"kind": "GOAL"}]) == 422  # objectif manquant
    assert status(options=[{"kind": "GOAL", "goal_id": bob_goal["id"]}]) == 422  # objectif d'un autre
    assert status(options=[{"kind": "CASH"}] * 4) == 422  # trois options au plus
    assert status(category_id=_category(client, headers, "salary")) == 422  # catégorie de revenu
    assert status(amount="0") == 422
    assert status(surprise=True) == 422  # champ inconnu
    bad_date = client.post(
        f"{URL}/purchase", json={"name": "x", "amount": "1"}, params={"as_of": _iso(-5)}, headers=headers
    )
    assert bad_date.status_code == 422


# ---------- Cohérence avec le budget du jour ----------
def test_the_baseline_is_exactly_the_daily_budget(client, seed) -> None:
    headers = user_headers(client)
    _fund(client, headers, balance="200000", next_income_days=10)
    client.post(
        f"{API}/recurring-charges",
        json={
            "name": "Loyer",
            "amount": "50000",
            "frequency": "MONTHLY",
            "next_due_date": _iso(3),
            "category_id": _category(client, headers, "housing"),
        },
        headers=headers,
    )
    client.post(
        f"{API}/debts",
        json={"direction": "OWED", "counterparty": "Ami", "principal": "20000", "borrowed_on": _iso(-30), "due_date": _iso(5)},
        headers=headers,
    )
    _goal(client, headers, saved="10000")

    budget = client.get(f"{API}/dashboard", params={"as_of": TODAY.isoformat()}, headers=headers).json()["budget"]
    sim = _ok(client, headers)
    baseline = sim["baseline"]
    assert D(baseline["available"]) == D(budget["available"])
    assert D(baseline["per_day"]) == D(budget["per_day"])
    assert D(baseline["charges_due"]) == 50000
    assert D(baseline["debts_due"]) == 20000
    assert D(baseline["reserved"]) == 10000
    assert sim["horizon"] == _iso(10)
    assert sim["horizon_is_next_income"] is True


def test_a_comfortable_purchase_compares_now_and_later_without_storing_anything(client, seed) -> None:
    headers = user_headers(client)
    _fund(client, headers, balance="100000", next_income_days=10)
    sim = _ok(client, headers)

    option = sim["options"][0]
    assert option["kind"] == "CASH"
    assert option["immediate"]["assessment"] == "COMFORTABLE"
    assert D(option["immediate"]["available_after"]) == 70000
    assert D(option["immediate"]["per_day_after"]) == 7000
    assert option["deferred"]["purchase_date"] == _iso(10)  # après le prochain revenu, par défaut
    assert D(option["deferred"]["available_after"]) == 100000
    assert D(option["deferred"]["prepare_per_day"]) == 3000
    assert sim["suggestions"] == []
    codes = {h["code"] for h in sim["hypotheses"]}
    assert {"BALANCE_FROM_RECORDS", "HORIZON_NEXT_INCOME", "COMMITMENTS_INCLUDED"} <= codes
    # Rien n'a été enregistré : ni opération, ni changement de solde.
    assert client.get(f"{API}/transactions", headers=headers).json()["items"] == []
    assert D(client.get(f"{API}/transactions/balance", headers=headers).json()["balance"]) == 100000


def test_a_big_purchase_gets_suggestions(client, seed) -> None:
    headers = user_headers(client)
    _fund(client, headers, balance="100000", next_income_days=10)
    _goal(client, headers, name="Épargne", target="500000", saved="90000")
    sim = _ok(client, headers, amount="80000")

    assert sim["options"][0]["immediate"]["assessment"] == "DIFFICULT"  # 10 000 disponibles - 80 000
    codes = [s["code"] for s in sim["suggestions"]]
    assert "DEFER" in codes
    assert "USE_GOAL" in codes  # l'objectif « Épargne » a 90 000 de côté
    create = next(s for s in sim["suggestions"] if s["code"] == "CREATE_GOAL")
    assert D(create["amount"]) == 80000
    assert create["weekly"] is not None


def test_essential_purchases_are_never_called_difficult(client, seed) -> None:
    headers = user_headers(client)
    _fund(client, headers, balance="50000", next_income_days=10)
    _goal(client, headers, saved="20000")  # disponible : 50 000 - 20 000 réservés = 30 000
    food = _category(client, headers, "food")

    # 40 000 : le solde suffit, mais le disponible deviendrait négatif (-10 000).
    derived = _ok(client, headers, amount="40000", purchase_date=_iso(1), category_id=food)
    assert derived["essential"] is True  # déduit de la catégorie Alimentation
    assert derived["category"]["code"] == "food"
    assert derived["options"][0]["immediate"]["assessment"] == "TO_PLAN"

    forced = _ok(client, headers, amount="40000", category_id=food, essential=False)
    assert forced["essential"] is False
    assert forced["options"][0]["immediate"]["assessment"] == "DIFFICULT"


def test_impossible_when_paying_more_than_the_balance(client, seed) -> None:
    headers = user_headers(client)
    _fund(client, headers, balance="20000")
    sim = _ok(client, headers, amount="30000")
    assert sim["options"][0]["immediate"]["assessment"] == "IMPOSSIBLE"


def test_up_to_three_payment_options_are_compared(client, seed) -> None:
    headers = user_headers(client)
    _fund(client, headers, balance="100000", next_income_days=10)
    goal = _goal(client, headers, target="100000", saved="20000")
    sim = _ok(
        client,
        headers,
        amount="60000",
        options=[
            {"kind": "CASH"},
            {"kind": "INSTALLMENTS", "count": 3, "interest_rate_pct": "12"},
            {"kind": "GOAL", "goal_id": goal["id"]},
        ],
    )
    cash, credit, from_goal = sim["options"]
    assert D(cash["total_cost"]) == 60000
    assert credit["count"] == 3
    assert D(credit["interest"]) > 0
    assert D(credit["total_cost"]) == D("60000") + D(credit["interest"])
    assert D(credit["immediate"]["paid_before_horizon"]) == D(credit["installment_amount"])
    assert D(from_goal["goal_used"]) == 20000
    assert from_goal["goal_name"] == "Ordinateur"
    assert from_goal["goal_progress_after"] == 0.0
    # Payer avec l'objectif : l'argent réservé est utilisé, le disponible ne baisse que du reste (40 000).
    assert D(from_goal["immediate"]["available_after"]) == D(cash["immediate"]["available_after"]) + 20000
    assert any(h["code"] == "SIMPLE_INTEREST" for h in sim["hypotheses"])
    # La simulation n'a rien retiré de l'objectif.
    assert D(client.get(f"{API}/goals/{goal['id']}", headers=headers).json()["saved_amount"]) == 20000


def test_goals_whose_plan_no_longer_fits_are_listed(client, seed) -> None:
    headers = user_headers(client)
    _fund(client, headers, balance="100000", next_income_days=10)
    _goal(client, headers, name="Scolarité", target="90000", deadline_days=30)  # 30 000 à mettre de côté d'ici 10 jours
    sim = _ok(client, headers, amount="80000")
    impact = sim["options"][0]["immediate"]["goals"][0]
    assert impact["name"] == "Scolarité"
    assert D(impact["effort_before_horizon"]) == 30000
    assert impact["fits_before"] is True
    assert impact["fits_after"] is False


def test_without_next_income_date_the_horizon_is_30_days(client, seed) -> None:
    headers = user_headers(client)
    _fund(client, headers, next_income_days=None)
    sim = _ok(client, headers)
    assert sim["horizon"] == _iso(30)
    assert sim["horizon_is_next_income"] is False
    assert any(h["code"] == "HORIZON_30_DAYS" for h in sim["hypotheses"])


def test_a_custom_deferred_date(client, seed) -> None:
    headers = user_headers(client)
    _fund(client, headers)
    sim = _ok(client, headers, deferred_date=_iso(45))
    assert sim["deferred_date"] == _iso(45)
    assert sim["options"][0]["deferred"]["purchase_date"] == _iso(45)
    assert any(h["code"] == "NEXT_INCOME_UNKNOWN" for h in sim["hypotheses"])


# ---------- Scénario d'économie ----------
def test_savings_scenario_needs_a_month_of_history(client, seed) -> None:
    headers = user_headers(client)
    _fund(client, headers)
    _expense(client, headers, "5000", days_ago=3)
    response = client.post(
        f"{URL}/savings",
        json={"category_id": _category(client, headers, "food"), "reduction_pct": 15},
        params={"as_of": TODAY.isoformat()},
        headers=headers,
    )
    assert response.status_code == 200, response.text
    body = response.json()
    assert body["sufficient_history"] is False
    assert body["history_days"] == 4
    assert D(body["monthly_saving"]) == 0
    assert any(h["code"] == "HISTORY_TOO_SHORT" for h in body["hypotheses"])


def test_savings_scenario_estimates_the_monthly_saving(client, seed) -> None:
    headers = user_headers(client)
    _fund(client, headers)
    _goal(client, headers, name="Ordinateur", target="20000")
    _expense(client, headers, "30000", days_ago=100)  # hors de la fenêtre de 90 jours
    _expense(client, headers, "45000", days_ago=80, code="food")
    _expense(client, headers, "45000", days_ago=10, code="food")
    _expense(client, headers, "99999", days_ago=10, code="leisure")  # autre catégorie : ignorée

    body = client.post(
        f"{URL}/savings",
        json={"category_id": _category(client, headers, "food"), "reduction_pct": 15, "purchase_amount": "45000"},
        params={"as_of": TODAY.isoformat()},
        headers=headers,
    ).json()
    assert body["sufficient_history"] is True
    assert body["window_days"] == 90
    assert D(body["category_spent"]) == 90000
    assert D(body["monthly_average"]) == 30000
    assert D(body["monthly_saving"]) == 4500
    assert body["essential"] is True  # l'alimentation est essentielle : l'application le rappellera
    assert body["goals"] == [{"goal_id": body["goals"][0]["goal_id"], "name": "Ordinateur", "remaining": "20000.00", "months": 5}]
    assert body["purchase_months"] == 10


def test_savings_scenario_rejects_invalid_categories(client, seed) -> None:
    headers = user_headers(client)
    bob = user_headers(client, "bob@example.com")
    personal = client.post(f"{API}/categories", json={"name": "Coiffure", "type": "EXPENSE"}, headers=bob).json()

    def status(**fields):
        body = {"category_id": _category(client, headers, "food"), "reduction_pct": 15, **fields}
        return client.post(f"{URL}/savings", json=body, headers=headers).status_code

    assert status(category_id=_category(client, headers, "salary")) == 422
    assert status(category_id=personal["id"]) == 422  # catégorie d'un autre utilisateur
    assert status(reduction_pct=0) == 422
    assert status(reduction_pct=95) == 422
