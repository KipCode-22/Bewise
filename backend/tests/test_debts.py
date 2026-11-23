"""Routes /debts : dettes, créances, remboursements, et leur intégration (solde, budget, tableau de bord, alertes)."""
from datetime import datetime, timedelta, timezone
from decimal import Decimal

from tests.helpers import API, user_headers

URL = f"{API}/debts"
# Date UTC, comme le serveur : les retards et jours restants ne dépendent pas du fuseau de la machine de test.
TODAY = datetime.now(timezone.utc).date()
D = Decimal


def _iso(days: int) -> str:
    return (TODAY + timedelta(days=days)).isoformat()


def _fund(client, headers, balance="100000", since_days=-90, next_income_days=None):
    body = {"opening_balance": balance, "opening_balance_date": _iso(since_days)}
    if next_income_days is not None:
        body["next_income_date"] = _iso(next_income_days)
    assert client.patch(f"{API}/profile/me", json=body, headers=headers).status_code == 200


def _create(client, headers, key=None, **fields):
    body = {
        "direction": "OWED",
        "counterparty": "Banque Atlantique",
        "counterparty_type": "BANK",
        "principal": "100000",
        "borrowed_on": _iso(-30),
        "repayment_mode": "LUMP_SUM",
        "due_date": _iso(60),
        **fields,
    }
    extra = {"Idempotency-Key": key} if key else {}
    response = client.post(URL, json=body, headers={**headers, **extra})
    assert response.status_code == 201, response.text
    return response.json()


def _pay(client, headers, debt_id, capital, interest="0", key=None, **fields):
    extra = {"Idempotency-Key": key} if key else {}
    return client.post(
        f"{URL}/{debt_id}/payments",
        json={"capital": capital, "interest": interest, **fields},
        headers={**headers, **extra},
    )


def _balance(client, headers) -> Decimal:
    return D(client.get(f"{API}/transactions/balance", headers=headers).json()["balance"])


def _dashboard(client, headers):
    params = {"as_of": TODAY.isoformat(), "month": TODAY.strftime("%Y-%m")}
    return client.get(f"{API}/dashboard", params=params, headers=headers).json()


def _alerts(client, headers):
    return client.get(f"{API}/alerts", params={"as_of": TODAY.isoformat()}, headers=headers).json()


# ---------- Accès ----------
def test_debts_require_authentication(client, seed) -> None:
    assert client.get(URL).status_code == 401


def test_another_users_debt_is_not_found(client, seed) -> None:
    alice = user_headers(client, "alice@example.com")
    bob = user_headers(client, "bob@example.com")
    debt = _create(client, alice)

    assert client.get(f"{URL}/{debt['id']}", headers=bob).status_code == 404
    assert client.patch(f"{URL}/{debt['id']}", json={"note": "x"}, headers=bob).status_code == 404
    assert _pay(client, bob, debt["id"], "1000").status_code == 404
    assert client.delete(f"{URL}/{debt['id']}", headers=bob).status_code == 404
    assert client.get(URL, headers=bob).json() == []


# ---------- Création ----------
def test_create_lump_sum_debt_computes_its_state(client, seed) -> None:
    headers = user_headers(client)
    _fund(client, headers)
    debt = _create(client, headers, interest_rate_pct="12", note="  Frais de scolarité  ")

    assert debt["status"] == "ACTIVE"
    assert D(debt["remaining_capital"]) == 100000
    assert debt["note"] == "Frais de scolarité"
    # 90 jours d'intérêt simple à 12 % : 100 000 × 0,12 × 90 / 365 = 2 958,90
    assert D(debt["expected_interest"]) == D("2958.90")
    assert len(debt["schedule"]) == 1
    assert D(debt["schedule"][0]["amount"]) == D("102958.90")
    assert debt["next_due_date"] == _iso(60)
    assert debt["counted_in_balance"] is True
    assert debt["payments"] == []


def test_creation_is_idempotent(client, seed) -> None:
    headers = user_headers(client)
    first = _create(client, headers, key="dette-1")
    again = client.post(
        URL,
        json={"direction": "OWED", "counterparty": "Autre", "principal": "5", "borrowed_on": _iso(0), "due_date": _iso(1)},
        headers={**headers, "Idempotency-Key": "dette-1"},
    )
    assert again.status_code == 200
    assert again.json()["id"] == first["id"]
    assert len(client.get(URL, headers=headers).json()) == 1


def test_invalid_creations_are_rejected(client, seed) -> None:
    headers = user_headers(client)
    base = {"direction": "OWED", "counterparty": "Ami", "principal": "10000", "borrowed_on": _iso(-10)}

    def post(**fields):
        return client.post(URL, json={**base, **fields}, headers=headers).status_code

    assert post(repayment_mode="LUMP_SUM") == 422  # pas de date limite
    assert post(borrowed_on=_iso(5), due_date=_iso(30)) == 422  # emprunt dans le futur
    assert post(due_date=_iso(-20)) == 422  # date limite avant l'emprunt
    assert post(principal="0", due_date=_iso(30)) == 422
    assert post(interest_rate_pct="500", due_date=_iso(30)) == 422
    assert post(repayment_mode="INSTALLMENTS") == 422  # pas d'échéancier
    assert post(due_date=_iso(30), schedule={"generate": {"count": 2, "first_due_date": _iso(10)}}) == 422
    assert post(due_date=_iso(30), role="ADMIN") == 422  # champ inconnu refusé
    assert post(repayment_mode="FLEXIBLE") == 201  # souple : la date limite est facultative


# ---------- Échéanciers ----------
def test_generated_schedule_of_equal_installments(client, seed) -> None:
    headers = user_headers(client)
    debt = _create(
        client,
        headers,
        repayment_mode="INSTALLMENTS",
        due_date=None,
        principal="90000",
        schedule={"generate": {"count": 3, "frequency": "MONTHLY", "first_due_date": _iso(10)}},
    )
    assert [D(r["amount"]) for r in debt["schedule"]] == [D("30000")] * 3
    assert debt["due_date"] == debt["schedule"][-1]["due_date"]  # date limite = dernière échéance
    assert D(debt["expected_interest"]) == 0


def test_manual_schedule_is_sorted_and_must_cover_the_capital(client, seed) -> None:
    headers = user_headers(client)
    debt = _create(
        client,
        headers,
        repayment_mode="INSTALLMENTS",
        due_date=None,
        principal="50000",
        schedule={
            "installments": [
                {"due_date": _iso(40), "amount": "30000"},
                {"due_date": _iso(10), "amount": "25000"},
            ]
        },
    )
    assert [r["due_date"] for r in debt["schedule"]] == [_iso(10), _iso(40)]
    assert D(debt["expected_interest"]) == 5000  # l'échéancier demande 5 000 de plus que le capital

    too_small = client.post(
        URL,
        json={
            "direction": "OWED",
            "counterparty": "Ami",
            "principal": "50000",
            "borrowed_on": _iso(-1),
            "repayment_mode": "INSTALLMENTS",
            "schedule": {"installments": [{"due_date": _iso(10), "amount": "20000"}]},
        },
        headers=headers,
    )
    assert too_small.status_code == 422


def test_replacing_the_schedule_reimputes_the_payments(client, seed) -> None:
    headers = user_headers(client)
    _fund(client, headers)
    debt = _create(client, headers, principal="60000", due_date=_iso(30))
    assert _pay(client, headers, debt["id"], "20000").status_code == 201

    response = client.put(
        f"{URL}/{debt['id']}/schedule",
        json={
            "repayment_mode": "INSTALLMENTS",
            "schedule": {"generate": {"count": 3, "first_due_date": _iso(5)}},
        },
        headers=headers,
    )
    assert response.status_code == 200, response.text
    body = response.json()
    assert body["repayment_mode"] == "INSTALLMENTS"
    assert [r["state"] for r in body["schedule"]] == ["PAID", "PENDING", "PENDING"]

    # Puis on revient à un remboursement souple : l'échéancier disparaît, le reste à payer ne change pas.
    flexible = client.put(f"{URL}/{debt['id']}/schedule", json={"repayment_mode": "FLEXIBLE"}, headers=headers).json()
    assert flexible["schedule"] == []
    assert D(flexible["remaining_capital"]) == 40000


# ---------- Remboursements ----------
def test_a_payment_separates_capital_and_interest_and_creates_no_transaction(client, seed) -> None:
    headers = user_headers(client)
    _fund(client, headers, balance="50000")
    debt = _create(client, headers, interest_rate_pct="10")
    assert _balance(client, headers) == 150000  # 50 000 + 100 000 empruntés

    response = _pay(client, headers, debt["id"], "30000", "2000", note="Premier versement")
    assert response.status_code == 201, response.text
    body = response.json()
    assert D(body["remaining_capital"]) == 70000  # seul le capital réduit le reste à payer
    assert D(body["capital_paid"]) == 30000
    assert D(body["interest_paid"]) == 2000
    assert body["payments"][0]["note"] == "Premier versement"
    assert body["progress_pct"] == 30.0

    assert _balance(client, headers) == 118000  # le solde baisse du total versé
    # Aucune opération créée : ni dépense, ni catégorie, ni moyenne de dépenses faussée.
    assert client.get(f"{API}/transactions", headers=headers).json()["items"] == []
    month = _dashboard(client, headers)
    assert D(month["month"]["expense"]) == 0
    assert month["expense_by_category"] == []
    assert D(month["debts"]["owed"]["interest_month"]) == 2000


def test_payment_is_idempotent(client, seed) -> None:
    headers = user_headers(client)
    debt = _create(client, headers)
    assert _pay(client, headers, debt["id"], "10000", key="versement-1").status_code == 201
    again = _pay(client, headers, debt["id"], "10000", key="versement-1")
    assert again.status_code == 200
    assert D(again.json()["remaining_capital"]) == 90000
    assert len(again.json()["payments"]) == 1


def test_invalid_payments_are_rejected(client, seed) -> None:
    headers = user_headers(client)
    debt = _create(client, headers)

    assert _pay(client, headers, debt["id"], "0", "0").status_code == 422
    assert _pay(client, headers, debt["id"], "100001").status_code == 422  # plus que le reste
    assert _pay(client, headers, debt["id"], "100", paid_on=_iso(5)).status_code == 422  # futur
    assert _pay(client, headers, debt["id"], "100", paid_on=_iso(-40)).status_code == 422  # avant l'emprunt

    settled = _pay(client, headers, debt["id"], "100000").json()
    assert settled["status"] == "SETTLED"
    assert _pay(client, headers, debt["id"], "0", "500").status_code == 409  # déjà soldée


def test_cancelling_a_payment_restores_the_balance(client, seed) -> None:
    headers = user_headers(client)
    _fund(client, headers)
    debt = _create(client, headers)
    paid = _pay(client, headers, debt["id"], "25000").json()
    assert _balance(client, headers) == 175000

    restored = client.delete(f"{URL}/{debt['id']}/payments/{paid['payments'][0]['id']}", headers=headers)
    assert restored.status_code == 200
    assert D(restored.json()["remaining_capital"]) == 100000
    assert _balance(client, headers) == 200000


# ---------- Solde : la règle de la date du solde de départ ----------
def test_a_loan_given_reduces_the_balance_and_its_repayments_bring_it_back(client, seed) -> None:
    headers = user_headers(client)
    _fund(client, headers)
    loan = _create(client, headers, direction="LENT", counterparty="Paul", counterparty_type="INDIVIDUAL", principal="30000")
    assert _balance(client, headers) == 70000

    _pay(client, headers, loan["id"], "10000")
    assert _balance(client, headers) == 80000  # remboursement REÇU : le solde remonte


def test_an_ongoing_loan_declared_at_start_does_not_inflate_the_balance(client, seed) -> None:
    """Emprunt en cours déclaré à la première utilisation : il est antérieur au solde de départ, donc déjà inclus."""
    headers = user_headers(client)
    _fund(client, headers, since_days=-5)
    debt = _create(
        client,
        headers,
        borrowed_on=_iso(-200),
        principal="500000",
        repaid_before_tracking="200000",
        repayment_mode="FLEXIBLE",
        due_date=None,
    )
    assert debt["counted_in_balance"] is False
    assert D(debt["remaining_capital"]) == 300000
    assert debt["progress_pct"] == 40.0
    assert _balance(client, headers) == 100000  # inchangé

    _pay(client, headers, debt["id"], "50000")
    assert _balance(client, headers) == 50000  # ses remboursements, eux, font baisser le solde


def test_already_repaid_is_refused_for_a_loan_taken_after_the_opening_balance(client, seed) -> None:
    headers = user_headers(client)
    _fund(client, headers, since_days=-90)
    response = client.post(
        URL,
        json={
            "direction": "OWED",
            "counterparty": "Ami",
            "principal": "50000",
            "borrowed_on": _iso(-10),
            "repayment_mode": "FLEXIBLE",
            "repaid_before_tracking": "10000",
        },
        headers=headers,
    )
    assert response.status_code == 422


def test_deleting_a_debt_removes_its_effects(client, seed) -> None:
    headers = user_headers(client)
    _fund(client, headers)
    debt = _create(client, headers)
    _pay(client, headers, debt["id"], "10000")
    assert _balance(client, headers) == 190000

    assert client.delete(f"{URL}/{debt['id']}", headers=headers).status_code == 204
    assert _balance(client, headers) == 100000
    assert client.get(URL, headers=headers).json() == []
    assert client.get(f"{URL}/{debt['id']}", headers=headers).status_code == 404


# ---------- Budget du jour ----------
def test_installments_due_before_the_next_income_reduce_the_available_budget(client, seed) -> None:
    headers = user_headers(client)
    _fund(client, headers, balance="100000", next_income_days=20)
    _create(
        client,
        headers,
        borrowed_on=_iso(-60),
        principal="60000",
        repayment_mode="INSTALLMENTS",
        due_date=None,
        schedule={"generate": {"count": 3, "first_due_date": _iso(-5)}},  # une en retard, une dans ~25 jours
    )
    budget = _dashboard(client, headers)["budget"]
    # Solde : 100 000 + 60 000 empruntés = 160 000. Dû avant le prochain revenu : l'échéance en retard (20 000).
    assert D(budget["assumptions"]["balance"]) == 160000
    assert D(budget["assumptions"]["debts_due"]) == 20000
    assert budget["assumptions"]["debts_included"] is True
    assert D(budget["available"]) == 140000


def test_a_receivable_is_never_counted_as_available_money(client, seed) -> None:
    headers = user_headers(client)
    _fund(client, headers, balance="100000", next_income_days=10)
    _create(client, headers, direction="LENT", counterparty="Paul", principal="40000", due_date=_iso(3))

    dashboard = _dashboard(client, headers)
    assert D(dashboard["budget"]["available"]) == 60000  # l'argent prêté est sorti, et n'est pas « disponible »
    assert D(dashboard["budget"]["assumptions"]["debts_due"]) == 0
    assert D(dashboard["debts"]["lent"]["remaining"]) == 40000
    assert D(dashboard["debts"]["owed"]["remaining"]) == 0


def test_dashboard_summary_of_both_sides(client, seed) -> None:
    headers = user_headers(client)
    _fund(client, headers)
    _create(client, headers, principal="100000", due_date=_iso(20))
    _create(client, headers, counterparty="Tontine", principal="20000", borrowed_on=_iso(-40), due_date=_iso(-2))
    _create(client, headers, direction="LENT", counterparty="Paul", principal="15000", due_date=_iso(5))

    debts = client.get(f"{URL}/summary", headers=headers).json()
    assert debts["owed"]["count"] == 2
    assert D(debts["owed"]["remaining"]) == 120000
    assert debts["owed"]["overdue_count"] == 1
    assert D(debts["owed"]["overdue_amount"]) == 20000
    assert debts["owed"]["next_due_date"] == _iso(-2)
    assert debts["lent"]["count"] == 1
    assert debts["lent"]["next_due_date"] == _iso(5)


# ---------- Alertes ----------
def test_overdue_and_due_soon_alerts_for_debts_and_receivables(client, seed) -> None:
    headers = user_headers(client)
    _fund(client, headers, balance="500000")
    late = _create(client, headers, counterparty="Tontine", borrowed_on=_iso(-40), due_date=_iso(-3), principal="20000")
    _create(client, headers, counterparty="Banque", due_date=_iso(5), principal="10000")
    _create(client, headers, direction="LENT", counterparty="Paul", borrowed_on=_iso(-40), due_date=_iso(-1), principal="5000")
    _create(client, headers, direction="LENT", counterparty="Awa", due_date=_iso(2), principal="3000")

    alerts = {a["type"]: a for a in _alerts(client, headers)}
    assert alerts["DEBT_OVERDUE"]["severity"] == "HIGH"
    assert alerts["DEBT_OVERDUE"]["subject_name"] == "Tontine"
    assert alerts["DEBT_OVERDUE"]["days"] == 3
    assert {f["code"] for f in alerts["DEBT_OVERDUE"]["factors"]} == {"overdue_amount", "due_date", "days_overdue", "remaining"}
    assert alerts["DEBT_DUE_SOON"]["days"] == 5
    assert alerts["RECEIVABLE_OVERDUE"]["severity"] == "MEDIUM"
    assert alerts["RECEIVABLE_DUE_SOON"]["subject_name"] == "Awa"

    # Rembourser la dette en retard fait disparaître l'alerte d'elle-même.
    _pay(client, headers, late["id"], "20000")
    assert "DEBT_OVERDUE" not in {a["type"] for a in _alerts(client, headers)}


def test_dismissed_debt_alert_comes_back_for_the_next_late_installment(client, seed) -> None:
    headers = user_headers(client)
    _fund(client, headers, balance="500000")
    debt = _create(
        client,
        headers,
        borrowed_on=_iso(-90),
        principal="30000",
        repayment_mode="INSTALLMENTS",
        due_date=None,
        schedule={"installments": [{"due_date": _iso(-40), "amount": "10000"}, {"due_date": _iso(-10), "amount": "20000"}]},
    )
    first = next(a for a in _alerts(client, headers) if a["type"] == "DEBT_OVERDUE")
    assert D(first["amount"]) == 30000  # deux échéances en retard
    assert client.post(f"{API}/alerts/dismiss", json={"key": first["key"]}, headers=headers).status_code in (200, 204)
    assert "DEBT_OVERDUE" not in {a["type"] for a in _alerts(client, headers)}

    _pay(client, headers, debt["id"], "10000")  # la plus ancienne est couverte, la suivante reste en retard
    again = next(a for a in _alerts(client, headers) if a["type"] == "DEBT_OVERDUE")
    assert again["key"] != first["key"]
    assert again["date"] == _iso(-10)


# ---------- Modification ----------
def test_patch_is_partial_and_null_clears_optional_fields(client, seed) -> None:
    headers = user_headers(client)
    debt = _create(client, headers, interest_rate_pct="12", note="Note")

    updated = client.patch(
        f"{URL}/{debt['id']}", json={"counterparty": "BICEC", "interest_rate_pct": None, "note": None}, headers=headers
    )
    assert updated.status_code == 200, updated.text
    body = updated.json()
    assert body["counterparty"] == "BICEC"
    assert body["interest_rate_pct"] is None
    assert body["note"] is None
    assert body["expected_interest"] is None
    assert body["principal"] == debt["principal"]  # inchangé

    assert client.patch(f"{URL}/{debt['id']}", json={"direction": "LENT"}, headers=headers).status_code == 422
    assert client.patch(f"{URL}/{debt['id']}", json={"counterparty": None}, headers=headers).status_code == 422
    assert client.patch(f"{URL}/{debt['id']}", json={"due_date": None}, headers=headers).status_code == 422  # en une fois


def test_principal_cannot_drop_below_what_was_repaid(client, seed) -> None:
    headers = user_headers(client)
    debt = _create(client, headers)
    _pay(client, headers, debt["id"], "60000")
    assert client.patch(f"{URL}/{debt['id']}", json={"principal": "50000"}, headers=headers).status_code == 422
    assert client.patch(f"{URL}/{debt['id']}", json={"principal": "80000"}, headers=headers).status_code == 200


# ---------- Liste ----------
def test_list_filters_and_puts_overdue_first(client, seed) -> None:
    headers = user_headers(client)
    soon = _create(client, headers, counterparty="Banque", due_date=_iso(30))
    late = _create(client, headers, counterparty="Tontine", borrowed_on=_iso(-40), due_date=_iso(-1))
    lent = _create(client, headers, direction="LENT", counterparty="Paul")
    settled = _create(client, headers, counterparty="Ami", principal="1000")
    _pay(client, headers, settled["id"], "1000")

    ids = [d["id"] for d in client.get(URL, params={"direction": "OWED"}, headers=headers).json()]
    assert ids == [late["id"], soon["id"], settled["id"]]
    open_only = client.get(URL, params={"direction": "OWED", "include_settled": "false"}, headers=headers).json()
    assert [d["id"] for d in open_only] == [late["id"], soon["id"]]
    assert [d["id"] for d in client.get(URL, params={"direction": "LENT"}, headers=headers).json()] == [lent["id"]]


# ---------- Stratégies ----------
def test_strategy_compares_avalanche_and_snowball(client, seed) -> None:
    headers = user_headers(client)
    _create(client, headers, counterparty="Banque", principal="100000", interest_rate_pct="24")
    _create(client, headers, counterparty="Ami", principal="20000", interest_rate_pct="5")
    _create(client, headers, counterparty="Microfinance", principal="50000", interest_rate_pct="36")
    _create(client, headers, direction="LENT", counterparty="Paul", principal="99999")  # une créance n'y entre pas

    plain = client.get(f"{URL}/strategy", headers=headers).json()
    assert [s["counterparty"] for s in plain["avalanche"]["order"]] == ["Microfinance", "Banque", "Ami"]
    assert [s["counterparty"] for s in plain["snowball"]["order"]] == ["Ami", "Microfinance", "Banque"]
    assert plain["cheapest"] is None

    simulated = client.get(f"{URL}/strategy", params={"monthly_budget": "30000"}, headers=headers).json()
    assert simulated["avalanche"]["feasible"] and simulated["snowball"]["feasible"]
    assert simulated["cheapest"] == "AVALANCHE"
    assert D(simulated["interest_saved"]) > 0
    assert simulated["avalanche"]["months"] is not None


# ---------- Doubles comptages possibles et question de départ ----------
def test_a_debt_signals_recurring_repayment_charges(client, seed) -> None:
    headers = user_headers(client)
    category = next(c["id"] for c in client.get(f"{API}/categories", headers=headers).json() if c["code"] == "debt_repayment")
    charge = client.post(
        f"{API}/recurring-charges",
        json={"name": "Prêt banque", "amount": "25000", "frequency": "MONTHLY", "next_due_date": _iso(10), "category_id": category},
        headers=headers,
    ).json()

    debt = _create(client, headers)
    assert [c["id"] for c in debt["similar_charges"]] == [charge["id"]]
    lent = _create(client, headers, direction="LENT", counterparty="Paul")
    assert lent["similar_charges"] == []  # une créance n'est jamais payée par une charge


def test_debts_question_on_the_profile(client, seed) -> None:
    headers = user_headers(client)
    assert client.get(f"{API}/profile/me", headers=headers).json()["debts_question_answered"] is False

    answered = client.patch(f"{API}/profile/me", json={"debts_question_answered": True}, headers=headers).json()
    assert answered["debts_question_answered"] is True
    assert answered["onboarding_completed"] is False  # question à part : l'onboarding n'en dépend pas

    reset = client.patch(f"{API}/profile/me", json={"debts_question_answered": False}, headers=headers).json()
    assert reset["debts_question_answered"] is False

    _create(client, headers)  # saisir une dette répond de fait à la question
    assert client.get(f"{API}/profile/me", headers=headers).json()["debts_question_answered"] is True
