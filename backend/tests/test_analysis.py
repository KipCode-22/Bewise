"""Route /analysis : constats sur les habitudes, privés, non culpabilisants, sans rien enregistrer."""
from datetime import datetime, timedelta, timezone
from decimal import Decimal

from tests.helpers import API, user_headers

URL = f"{API}/analysis"
TODAY = datetime.now(timezone.utc).date()
D = Decimal


def _iso(days: int) -> str:
    return (TODAY + timedelta(days=days)).isoformat()


def _category(client, headers, code):
    return next(c["id"] for c in client.get(f"{API}/categories", headers=headers).json() if c["code"] == code)


def _expense(client, headers, amount, days_ago, code="food", description=None):
    body = {"type": "EXPENSE", "amount": amount, "occurred_on": _iso(-days_ago), "category_id": _category(client, headers, code)}
    if description:
        body["description"] = description
    assert client.post(f"{API}/transactions", json=body, headers=headers).status_code == 201


def _analysis(client, headers):
    response = client.get(URL, params={"as_of": TODAY.isoformat()}, headers=headers)
    assert response.status_code == 200, response.text
    return response.json()


def test_analysis_requires_authentication(client, seed) -> None:
    assert client.get(URL).status_code == 401


def test_without_a_month_of_history_nothing_is_concluded(client, seed) -> None:
    headers = user_headers(client)
    _expense(client, headers, "5000", 2)
    body = _analysis(client, headers)
    assert body["sufficient_history"] is False
    assert body["averages"] is None
    assert body["top_categories"] == [] and body["saving_opportunities"] == []
    assert any(h["code"] == "HISTORY_TOO_SHORT" for h in body["hypotheses"])


def test_full_analysis(client, seed) -> None:
    headers = user_headers(client)
    # 90 jours : alimentation tous les 3 jours, un taxi chaque semaine, des loisirs, une grosse dépense récente.
    for days_ago in range(2, 92, 3):
        _expense(client, headers, "3000", days_ago, "food")
    for days_ago in (3, 10, 17, 24, 31, 38):
        _expense(client, headers, "1000", days_ago, "transport", "Taxi moto")
    for days_ago in (5, 35, 65):
        _expense(client, headers, "12000", days_ago, "leisure")
    _expense(client, headers, "15000", 1, "food", "Fête de famille")

    body = _analysis(client, headers)
    assert body["sufficient_history"] is True
    assert body["window_days"] == 90
    assert D(body["total_spent"]) == 90000 + 6000 + 36000 + 15000

    top = body["top_categories"]
    assert top[0]["code"] == "food" and top[0]["essential"] is True
    assert {c["code"] for c in top} == {"food", "leisure", "transport"}
    assert D(body["averages"]["monthly"]) == 49000  # 147 000 sur 90 jours, ramenés à 30

    assert len(body["evolution"]) == 3
    taxi = next(p for p in body["recurring_patterns"] if p["label"] == "Taxi moto")
    assert taxi["frequency"] == "WEEKLY" and D(taxi["typical_amount"]) == 1000

    unusual = body["unusual_expenses"]
    assert [u["description"] for u in unusual] == ["Fête de famille"]
    assert D(unusual[0]["usual_amount"]) == 3000

    # Pistes : jamais l'alimentation (essentielle), seulement les loisirs.
    assert [o["code"] for o in body["saving_opportunities"]] == ["leisure"]
    assert D(body["saving_opportunities"][0]["monthly"]) == 12000  # 3 × 12 000 sur 90 jours
    assert D(body["saving_opportunities"][0]["estimated_saving"]) == 1200  # 10 % de 12 000 par mois
    codes = {h["code"] for h in body["hypotheses"]}
    assert {"ESSENTIALS_PROTECTED", "ESTIMATE_NOT_GUARANTEED"} <= codes


def test_analysis_is_private(client, seed) -> None:
    alice = user_headers(client, "alice@example.com")
    bob = user_headers(client, "bob@example.com")
    for days_ago in range(2, 92, 3):
        _expense(client, alice, "3000", days_ago)
    assert _analysis(client, bob)["history_days"] == 0
