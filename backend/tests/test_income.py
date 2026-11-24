"""Questions de revenus du profil, jour de paie dans le budget, et /income/insights (revenus irréguliers)."""
from datetime import datetime, timedelta, timezone
from decimal import Decimal

from app.modules.dashboard.calculations import next_payday
from tests.helpers import API, user_headers

URL = f"{API}/income/insights"
TODAY = datetime.now(timezone.utc).date()
D = Decimal


def _iso(days: int) -> str:
    return (TODAY + timedelta(days=days)).isoformat()


def _category(client, headers, code):
    return next(c["id"] for c in client.get(f"{API}/categories", headers=headers).json() if c["code"] == code)


def _tx(client, headers, type_, amount, days_ago, code):
    body = {"type": type_, "amount": amount, "occurred_on": _iso(-days_ago), "category_id": _category(client, headers, code)}
    assert client.post(f"{API}/transactions", json=body, headers=headers).status_code == 201


def _insights(client, headers):
    response = client.get(URL, params={"as_of": TODAY.isoformat()}, headers=headers)
    assert response.status_code == 200, response.text
    return response.json()


# ---------- Questions de revenus (cahier §3.2) ----------
def test_income_questions_are_saved_on_the_profile(client, seed) -> None:
    headers = user_headers(client)
    body = client.get(f"{API}/profile/me", headers=headers).json()
    assert body["income_frequency"] is None and body["income_sources"] == []

    updated = client.patch(
        f"{API}/profile/me",
        json={
            "income_frequency": "MONTHLY",
            "usual_income": "150000",
            "payday": 28,
            "income_sources": ["SALARY", "SIDE_ACTIVITY", "SALARY"],
        },
        headers=headers,
    ).json()
    assert updated["income_frequency"] == "MONTHLY"
    assert D(updated["usual_income"]) == 150000
    assert updated["payday"] == 28
    assert updated["income_sources"] == ["SALARY", "SIDE_ACTIVITY"]  # sans doublon

    cleared = client.patch(f"{API}/profile/me", json={"payday": None, "income_sources": []}, headers=headers).json()
    assert cleared["payday"] is None and cleared["income_sources"] == []


def test_invalid_income_answers_are_rejected(client, seed) -> None:
    headers = user_headers(client)

    def status(**fields):
        return client.patch(f"{API}/profile/me", json=fields, headers=headers).status_code

    assert status(income_frequency="YEARLY") == 422
    assert status(payday=32) == 422
    assert status(usual_income="-5") == 422
    assert status(income_sources=["LOTTERY"]) == 422
    assert status(income_frequency="IRREGULAR", payday=5) == 422  # jour de paie : revenu mensuel seulement


def test_the_budget_uses_the_next_payday_when_the_date_is_missing_or_past(client, seed) -> None:
    headers = user_headers(client)
    client.patch(
        f"{API}/profile/me",
        json={"opening_balance": "100000", "opening_balance_date": _iso(-5), "next_income_date": _iso(-2), "payday": 28},
        headers=headers,
    )
    budget = client.get(f"{API}/dashboard", params={"as_of": TODAY.isoformat()}, headers=headers).json()["budget"]
    assert budget["status"] == "OK"  # et non « date dépassée »
    assert budget["next_income_date"] == next_payday(TODAY, 28).isoformat()
    assert budget["assumptions"]["next_income_from_payday"] is True


# ---------- /income/insights (cahier §5.5, §5.6) ----------
def test_insights_require_authentication(client, seed) -> None:
    assert client.get(URL).status_code == 401


def test_without_history_the_declared_income_is_used_as_reference(client, seed) -> None:
    headers = user_headers(client)
    empty = _insights(client, headers)
    assert empty["sufficient_history"] is False and empty["reference"] is None
    assert any(h["code"] == "HISTORY_TOO_SHORT" for h in empty["hypotheses"])

    client.patch(f"{API}/profile/me", json={"usual_income": "120000", "income_frequency": "MONTHLY"}, headers=headers)
    declared = _insights(client, headers)
    assert declared["reference_from_declared"] is True
    assert D(declared["reference"]) == 120000
    assert D(declared["reference_daily_budget"]) == 4000  # 120 000 / 30, rien d'essentiel encore


def test_irregular_income_reference_essentials_reserve_and_goal_plan(client, seed) -> None:
    headers = user_headers(client)
    client.patch(
        f"{API}/profile/me",
        json={"situation": "ENTREPRENEUR", "income_frequency": "IRREGULAR", "income_sources": ["BUSINESS"]},
        headers=headers,
    )
    # 4 mois d'encaissements très variables (un par bloc de 30 jours) : 220 000, 40 000, 130 000, 90 000.
    for days_ago, amount in ((5, "90000"), (35, "130000"), (65, "40000"), (95, "220000")):
        _tx(client, headers, "INCOME", amount, days_ago, "business")
    # Essentiel : un loyer déclaré (50 000 par mois) et l'alimentation (10 000 tous les 10 jours ≈ 30 000 par mois).
    client.post(
        f"{API}/recurring-charges",
        json={
            "name": "Loyer",
            "amount": "50000",
            "frequency": "MONTHLY",
            "next_due_date": _iso(10),
            "category_id": _category(client, headers, "housing"),
        },
        headers=headers,
    )
    for days_ago in range(9, 120, 10):  # du 9e au 119e jour : 120 jours d'historique, 4 blocs complets
        _tx(client, headers, "EXPENSE", "10000", days_ago, "food")
    # Deux objectifs à échéance, priorité haute puis basse.
    school = client.post(
        f"{API}/goals",
        json={"name": "Scolarité", "target_amount": "60000", "deadline": _iso(60), "priority": "HIGH"},
        headers=headers,
    ).json()
    trip = client.post(
        f"{API}/goals",
        json={"name": "Voyage", "target_amount": "90000", "deadline": _iso(60), "priority": "LOW"},
        headers=headers,
    ).json()

    body = _insights(client, headers)
    assert body["sufficient_history"] is True
    assert body["situation"] == "ENTREPRENEUR" and body["income_sources"] == ["BUSINESS"]
    assert len(body["months"]) == 4
    assert D(body["reference"]) == 90000  # le 2e plus bas
    assert body["regularity"] == "VERY_VARIABLE"
    assert body["low_income_period"] is False  # le dernier mois (90 000) n'est pas sous 70 % de la référence

    kinds = [(e["kind"], e["label"], e["covered"]) for e in body["essentials"]]
    assert kinds[0] == ("CHARGE", "Loyer", True)
    assert ("SPENDING", "Alimentation", True) in kinds
    essential = D(body["essential_monthly"])
    assert 79000 <= essential <= 81000
    assert body["reserve"]["months"] == 6
    assert D(body["reserve"]["target"]) == (essential * 6).quantize(D("1"))

    plan = body["goal_plan"]
    # Capacité : 90 000 − 80 000 d'essentiel = 10 000 par mois, pour 75 000 d'effort demandé (30 000 + 45 000).
    assert plan["fits"] is False
    assert D(plan["capacity"]) == 10000 and D(plan["required"]) == 75000
    # La scolarité (priorité haute) reçoit les 10 000 : on propose 6 mois à 10 000 au lieu de 2 mois à 30 000.
    # Le voyage (priorité basse) ne reçoit plus rien : pas de proposition chiffrée possible.
    [proposal] = plan["proposals"]
    assert proposal["goal_id"] == school["id"]
    assert D(proposal["proposed_monthly"]) == 10000
    assert proposal["proposed_deadline"] == _iso(180)
    assert any(h["code"] == "GOALS_NEED_CONSENT" for h in body["hypotheses"])
    # Rien n'a changé tant que l'utilisateur n'a rien accepté.
    assert client.get(f"{API}/goals/{trip['id']}", headers=headers).json()["deadline"] == _iso(60)


def test_a_low_income_month_is_flagged(client, seed) -> None:
    headers = user_headers(client)
    for days_ago, amount in ((5, "20000"), (35, "150000"), (65, "150000"), (95, "150000")):
        _tx(client, headers, "INCOME", amount, days_ago, "salary")
    body = _insights(client, headers)
    assert D(body["reference"]) == 150000
    assert body["low_income_period"] is True  # 20 000 ce mois-ci, bien sous 70 % de 150 000


def test_insights_are_private(client, seed) -> None:
    alice = user_headers(client, "alice@example.com")
    bob = user_headers(client, "bob@example.com")
    for days_ago in (5, 35):
        _tx(client, alice, "INCOME", "100000", days_ago, "salary")
    assert _insights(client, bob)["months"] == []
