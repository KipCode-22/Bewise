"""Route /forecasts : prévisions indicatives, cohérentes avec le solde, sans rien enregistrer."""
from datetime import datetime, timedelta, timezone
from decimal import Decimal

from tests.helpers import API, user_headers

URL = f"{API}/forecasts"
TODAY = datetime.now(timezone.utc).date()  # date UTC, comme le serveur
D = Decimal


def _iso(days: int) -> str:
    return (TODAY + timedelta(days=days)).isoformat()


def _category(client, headers, code):
    return next(c["id"] for c in client.get(f"{API}/categories", headers=headers).json() if c["code"] == code)


def _tx(client, headers, type_, amount, days, code=None, status="CONFIRMED"):
    body = {"type": type_, "amount": amount, "occurred_on": _iso(days), "status": status}
    if code:
        body["category_id"] = _category(client, headers, code)
    response = client.post(f"{API}/transactions", json=body, headers=headers)
    assert response.status_code == 201, response.text
    return response.json()


def _forecast(client, headers):
    response = client.get(URL, params={"as_of": TODAY.isoformat()}, headers=headers)
    assert response.status_code == 200, response.text
    return response.json()


def _fund(client, headers, next_income_days=None):
    body = {"opening_balance": "500000", "opening_balance_date": _iso(-120)}
    if next_income_days is not None:
        body["next_income_date"] = _iso(next_income_days)
    assert client.patch(f"{API}/profile/me", json=body, headers=headers).status_code == 200


def _three_months_of_food(client, headers, amount="3000"):
    """Une dépense d'alimentation tous les 3 jours pendant 90 jours : 1 000 par jour en moyenne."""
    for days_ago in range(2, 92, 3):  # du 2e au 89e jour en arrière : 90 jours d'historique
        _tx(client, headers, "EXPENSE", amount, -days_ago, "food")


def test_forecasts_require_authentication(client, seed) -> None:
    assert client.get(URL).status_code == 401


def test_invalid_reference_date(client, seed) -> None:
    headers = user_headers(client)
    assert client.get(URL, params={"as_of": _iso(-5)}, headers=headers).status_code == 422


def test_without_a_month_of_history_no_figure_is_given(client, seed) -> None:
    headers = user_headers(client)
    _fund(client, headers)
    _tx(client, headers, "EXPENSE", "5000", -3, "food")
    body = _forecast(client, headers)
    assert body["sufficient_history"] is False
    assert body["history_days"] == 4
    for field in ("week", "month", "balance", "savings_capacity", "daily_average", "uncertainty"):
        assert body[field] is None, field
    assert any(h["code"] == "HISTORY_TOO_SHORT" for h in body["hypotheses"])


def test_full_forecast(client, seed) -> None:
    headers = user_headers(client)
    _fund(client, headers, next_income_days=12)
    _three_months_of_food(client, headers)
    for days_ago in (85, 55, 25):
        _tx(client, headers, "INCOME", "150000", -days_ago, "salary")
    # Une charge déjà payée (dépense liée à la charge) : elle n'entre PAS dans le rythme des dépenses courantes.
    charge = client.post(
        f"{API}/recurring-charges",
        json={
            "name": "Loyer",
            "amount": "50000",
            "frequency": "MONTHLY",
            "next_due_date": _iso(-10),
            "category_id": _category(client, headers, "housing"),
        },
        headers=headers,
    ).json()
    paid = client.post(
        f"{API}/recurring-charges/{charge['id']}/pay", json={"occurrence_date": _iso(-10)}, headers=headers
    )
    assert paid.status_code in (200, 201), paid.text
    # Dette avec une échéance dans 4 jours ; revenu attendu dans 6 jours.
    client.post(
        f"{API}/debts",
        json={"direction": "OWED", "counterparty": "Ami", "principal": "20000", "borrowed_on": _iso(-30), "due_date": _iso(4)},
        headers=headers,
    )
    _tx(client, headers, "INCOME", "40000", 6, "other_income", status="EXPECTED")

    body = _forecast(client, headers)
    assert body["sufficient_history"] is True
    assert body["window_days"] == 90
    assert D(body["daily_average"]) == 1000  # le loyer payé n'est pas compté comme dépense courante
    assert body["uncertainty"] in {"LOW", "MEDIUM", "HIGH"}

    # Semaine : dépenses courantes estimées + la dette due dans 4 jours (le loyer revient dans ~20 jours).
    week = body["week"]
    assert week["date_from"] == _iso(1) and week["date_to"] == _iso(7)
    assert D(week["scheduled"]) == 20000
    assert D(week["variable"]["mid"]) == 7000
    assert D(week["total"]["mid"]) == 27000

    # Mois : ce qui est déjà sorti ce mois-ci est repris tel quel.
    month = body["month"]
    assert D(month["total"]["low"]) <= D(month["total"]["mid"]) <= D(month["total"]["high"])
    assert D(month["already_spent"]) >= 0

    # Solde : part du solde actuel ; la dette baisse la courbe à sa date ; le revenu attendu n'est que dans `with_expected`.
    balance = body["balance"]
    current = D(client.get(f"{API}/transactions/balance", headers=headers).json()["balance"])
    assert D(balance["start"]) == current
    points = {p["date"]: p for p in balance["points"]}
    assert len(points) == 30
    assert D(points[_iso(4)]["mid"]) == current - 20000 - 4000
    assert D(points[_iso(6)]["mid"]) == current - 20000 - 6000
    assert D(points[_iso(6)]["with_expected"]) == D(points[_iso(6)]["mid"]) + 40000
    assert balance["risk"] == "NONE"

    # Capacité d'épargne : 150 000 reçus par mois en moyenne, moins les dépenses et le loyer.
    capacity = body["savings_capacity"]
    assert D(capacity["income"]) == 150000
    assert D(capacity["monthly"]["low"]) <= D(capacity["monthly"]["mid"]) <= D(capacity["monthly"]["high"])

    codes = {h["code"] for h in body["hypotheses"]}
    assert {"SCHEDULED_AT_DATE", "NO_EXPECTED_INCOME_IN_MAIN_CURVE", "EXPECTED_INFLOWS", "UNCERTAINTY"} <= codes
    # Le prochain revenu (dans 12 jours) n'a pas de montant connu : la courbe principale ne l'ajoute pas.
    assert "NEXT_INCOME_AMOUNT_UNKNOWN" in codes
    # Rien n'a été enregistré.
    assert D(client.get(f"{API}/transactions/balance", headers=headers).json()["balance"]) == current


def test_a_category_that_starts_rising_is_reported(client, seed) -> None:
    headers = user_headers(client)
    _fund(client, headers)
    _three_months_of_food(client, headers)
    for days_ago in (2, 9, 16, 23):  # loisirs : rien avant, 12 000 ce mois-ci
        _tx(client, headers, "EXPENSE", "3000", -days_ago, "leisure")
    trends = _forecast(client, headers)["rising_categories"]
    assert [t["code"] for t in trends] == ["leisure"]
    assert trends[0]["change_pct"] is None  # nouvelle catégorie
    assert D(trends[0]["recent_monthly"]) == 12000


def test_a_balance_that_will_run_out_is_flagged(client, seed) -> None:
    headers = user_headers(client)
    assert client.patch(
        f"{API}/profile/me", json={"opening_balance": "120000", "opening_balance_date": _iso(-120)}, headers=headers
    ).status_code == 200
    _three_months_of_food(client, headers)  # 90 000 dépensés : il reste 30 000, soit un mois à 1 000 par jour
    client.post(
        f"{API}/recurring-charges",
        json={
            "name": "Scolarité",
            "amount": "25000",
            "frequency": "ONCE",
            "next_due_date": _iso(10),
            "category_id": _category(client, headers, "education"),
        },
        headers=headers,
    )
    balance = _forecast(client, headers)["balance"]
    assert balance["risk"] == "LIKELY"
    assert balance["risk_date"] <= _iso(10)
    assert D(balance["lowest"]) < 0


def test_forecasts_are_private(client, seed) -> None:
    alice = user_headers(client, "alice@example.com")
    bob = user_headers(client, "bob@example.com")
    _fund(client, alice)
    _three_months_of_food(client, alice)
    body = _forecast(client, bob)
    assert body["sufficient_history"] is False
    assert body["history_days"] == 0
