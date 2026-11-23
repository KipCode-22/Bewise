"""Calculs des dettes et des créances : fonctions pures, sans base de données.

Vocabulaire :
- dette (OWED)   : de l'argent que JE dois rembourser (à une personne, une banque, une microfinance...) ;
- créance (LENT) : de l'argent que j'ai PRÊTÉ et qu'on doit me rendre.

Règles appliquées ici, à un seul endroit :
- Le reste à payer, le statut et le retard sont CALCULÉS à partir des remboursements, jamais stockés : ils ne
  peuvent pas se contredire avec l'historique.
- Capital et intérêts sont séparés : seul le capital réduit le « reste à rembourser ». Les intérêts sont suivis à
  part (ce sont un coût, mais ni une dépense du quotidien ni un remboursement de capital).
- Un remboursement est imputé à l'échéance la plus ANCIENNE d'abord.
- Les intérêts sont SIMPLES et annuels (taux × capital × jours / 365) : c'est une estimation indicative, facile à
  expliquer. L'intérêt réellement payé est celui que l'utilisateur saisit à chaque remboursement.
"""
from dataclasses import dataclass
from datetime import date, timedelta
from decimal import ROUND_CEILING, ROUND_HALF_UP, Decimal

from app.modules.recurring.calculations import add_months

ZERO = Decimal("0")
CENT = Decimal("0.01")
UNIT = Decimal("1")

# --- Statuts calculés ---
ACTIVE = "ACTIVE"  # en cours, rien en retard
OVERDUE = "OVERDUE"  # au moins une échéance dépassée non couverte
SETTLED = "SETTLED"  # capital entièrement remboursé

# --- États d'une échéance ---
PAID = "PAID"
PARTIAL = "PARTIAL"  # en partie couverte, pas encore échue
PENDING = "PENDING"  # rien de payé, pas encore échue
LATE = "LATE"  # échue et pas entièrement couverte

WEEKLY = "WEEKLY"
MONTHLY = "MONTHLY"

MAX_INSTALLMENTS = 360  # 30 ans de mensualités : au-delà, donnée anormale
MAX_SIMULATION_MONTHS = 600  # garde-fou de la simulation des stratégies (50 ans)


def money(value: Decimal) -> Decimal:
    """Arrondi monétaire au centime (au plus proche)."""
    return value.quantize(CENT, rounding=ROUND_HALF_UP)


@dataclass(frozen=True)
class Installment:
    seq: int
    due_date: date
    amount: Decimal  # montant à payer à cette échéance (capital + intérêts prévus)


@dataclass(frozen=True)
class Payment:
    paid_on: date
    capital: Decimal
    interest: Decimal


@dataclass(frozen=True)
class InstallmentState:
    seq: int
    due_date: date
    amount: Decimal
    paid: Decimal
    remaining: Decimal
    state: str  # PAID | PARTIAL | PENDING | LATE


@dataclass(frozen=True)
class DebtState:
    status: str  # ACTIVE | OVERDUE | SETTLED
    remaining_at_entry: Decimal  # capital restant au moment où la dette a été saisie dans beWise
    capital_paid: Decimal
    interest_paid: Decimal
    remaining_capital: Decimal  # « reste à rembourser » (capital)
    expected_interest: Decimal | None  # intérêts prévus (estimation), None si aucun taux ni échéancier
    progress_pct: float  # part du capital déjà remboursée
    schedule: tuple[InstallmentState, ...]
    overdue_amount: Decimal  # somme des échéances dépassées non couvertes
    oldest_overdue_date: date | None
    days_overdue: int | None
    next_due_date: date | None  # prochaine échéance (dépassée ou à venir) non entièrement couverte
    next_due_amount: Decimal | None


def simple_interest(capital: Decimal, rate_pct: Decimal | None, start: date, end: date) -> Decimal:
    """Intérêt simple annuel : capital × taux/100 × jours/365, arrondi au centime. 0 sans taux ou sans durée."""
    if rate_pct is None or rate_pct <= 0 or capital <= 0 or end <= start:
        return ZERO
    days = (end - start).days
    return money(capital * rate_pct / Decimal("100") * Decimal(days) / Decimal("365"))


def installment_dates(first_due: date, count: int, frequency: str) -> list[date]:
    """Dates d'un échéancier régulier. Mensuel : on garde le jour voulu (le 31 donne le 28 février puis le 31 mars)."""
    if frequency == WEEKLY:
        return [first_due + timedelta(days=7 * i) for i in range(count)]
    return [add_months(first_due, i, first_due.day) for i in range(count)]


def generate_schedule(
    *,
    capital: Decimal,
    rate_pct: Decimal | None,
    start: date,
    first_due: date,
    count: int,
    frequency: str,
    installment_amount: Decimal | None = None,
) -> list[Installment]:
    """Échéancier à échéances égales.

    - Avec `installment_amount` (le montant annoncé par le prêteur) : `count` échéances de ce montant.
    - Sinon : total = capital + intérêt simple (de `start` à la dernière échéance), réparti en parts égales
      arrondies à l'unité SUPÉRIEURE (une dette s'estime par prudence vers le haut) ; la dernière échéance
      absorbe l'écart, si bien que la somme vaut exactement le total.
    """
    dates = installment_dates(first_due, count, frequency)
    if installment_amount is not None:
        return [Installment(i + 1, d, installment_amount) for i, d in enumerate(dates)]

    total = capital + simple_interest(capital, rate_pct, start, dates[-1])
    part = (total / count).quantize(UNIT, rounding=ROUND_CEILING)
    amounts = [part] * (count - 1) + [total - part * (count - 1)]
    if amounts[-1] <= 0:  # très petits montants : on retombe sur des parts au centime
        part = money(total / count)
        amounts = [part] * (count - 1) + [total - part * (count - 1)]
    return [Installment(i + 1, d, a) for i, (d, a) in enumerate(zip(dates, amounts, strict=True))]


def implicit_installment(
    *, remaining_at_entry: Decimal, rate_pct: Decimal | None, borrowed_on: date, due_date: date | None
) -> list[Installment]:
    """Remboursement en une fois (ou souple avec une date limite) : une seule échéance, à la date limite.

    Elle n'est pas stockée : elle se déduit du capital, du taux et de la date limite.
    """
    if due_date is None:
        return []
    amount = remaining_at_entry + simple_interest(remaining_at_entry, rate_pct, borrowed_on, due_date)
    return [Installment(1, due_date, amount)]


def compute_state(
    *,
    principal: Decimal,
    repaid_before_tracking: Decimal,
    installments: list[Installment],
    expected_interest: Decimal | None,
    payments: list[Payment],
    as_of: date,
) -> DebtState:
    """État complet d'une dette ou d'une créance à la date `as_of`.

    Imputation : le total versé (capital + intérêts) couvre les échéances dans l'ordre, la plus ancienne d'abord.
    Une dette dont le capital est entièrement remboursé est SOLDÉE, même si des intérêts prévus n'ont pas été
    payés (le prêteur a pu y renoncer) : ses échéances sont alors toutes considérées comme couvertes.
    """
    remaining_at_entry = principal - repaid_before_tracking
    capital_paid = sum((p.capital for p in payments), ZERO)
    interest_paid = sum((p.interest for p in payments), ZERO)
    remaining_capital = max(remaining_at_entry - capital_paid, ZERO)
    settled = remaining_capital == 0

    already_repaid = repaid_before_tracking + capital_paid
    progress = round(min(float(already_repaid / principal * 100), 100.0), 1) if principal > 0 else 0.0

    budget = capital_paid + interest_paid  # ce qui a été versé depuis la saisie, à imputer
    rows: list[InstallmentState] = []
    for item in sorted(installments, key=lambda i: (i.due_date, i.seq)):
        if settled:
            covered = item.amount
        else:
            covered = min(budget, item.amount)
            budget -= covered
        left = item.amount - covered
        if left == 0:
            state = PAID
        elif item.due_date < as_of:
            state = LATE
        elif covered > 0:
            state = PARTIAL
        else:
            state = PENDING
        rows.append(InstallmentState(item.seq, item.due_date, item.amount, covered, left, state))

    late = [r for r in rows if r.state == LATE]
    overdue_amount = sum((r.remaining for r in late), ZERO)
    oldest = late[0].due_date if late else None
    upcoming = next((r for r in rows if r.remaining > 0), None)

    if settled:
        status = SETTLED
    elif late:
        status = OVERDUE
    else:
        status = ACTIVE

    return DebtState(
        status=status,
        remaining_at_entry=remaining_at_entry,
        capital_paid=capital_paid,
        interest_paid=interest_paid,
        remaining_capital=remaining_capital,
        expected_interest=expected_interest,
        progress_pct=progress,
        schedule=tuple(rows),
        overdue_amount=overdue_amount,
        oldest_overdue_date=oldest,
        days_overdue=(as_of - oldest).days if oldest else None,
        next_due_date=upcoming.due_date if upcoming else None,
        next_due_amount=upcoming.remaining if upcoming else None,
    )


def due_before(state: DebtState, horizon: date) -> Decimal:
    """Montant à verser AVANT `horizon` (exclu) : échéances dépassées + échéances à venir d'ici là.

    Contrairement à une charge récurrente (dont une échéance manquée est comptée une fois), chaque échéance
    d'une dette est un montant distinct réellement dû : elles sont toutes comptées.
    """
    if state.status == SETTLED:
        return ZERO
    return sum((r.remaining for r in state.schedule if r.due_date < horizon), ZERO)


# ---------------------------------------------------------------------------------------------------------
# Stratégies de remboursement
# ---------------------------------------------------------------------------------------------------------

AVALANCHE = "AVALANCHE"  # taux le plus élevé d'abord : minimise les intérêts payés
SNOWBALL = "SNOWBALL"  # plus petite dette d'abord : des victoires rapides, qui motivent


@dataclass(frozen=True)
class StrategyDebt:
    id: object  # uuid.UUID, laissé générique pour garder ce module sans dépendance
    name: str
    remaining: Decimal  # capital restant
    rate_pct: Decimal  # taux annuel simple (0 si inconnu)
    minimum_monthly: Decimal  # versement mensuel minimum (échéancier), 0 si souple


@dataclass(frozen=True)
class PayoffStep:
    id: object
    name: str
    remaining: Decimal
    rate_pct: Decimal
    paid_off_month: int | None  # mois (1 = le premier) où la dette est soldée, None sans simulation


@dataclass(frozen=True)
class StrategyResult:
    strategy: str
    order: tuple[PayoffStep, ...]
    months: int | None  # nombre de mois pour tout rembourser
    total_interest: Decimal | None  # intérêts estimés payés pendant le remboursement
    feasible: bool  # False si le budget mensuel ne couvre pas les minimums (ou ne fait pas baisser les dettes)


def order_debts(debts: list[StrategyDebt], strategy: str) -> list[StrategyDebt]:
    """Ordre de priorité. Avalanche : taux décroissant (à taux égal, la plus petite). Boule de neige : la plus petite
    d'abord (à montant égal, le taux le plus élevé)."""
    if strategy == AVALANCHE:
        return sorted(debts, key=lambda d: (-d.rate_pct, d.remaining, d.name))
    return sorted(debts, key=lambda d: (d.remaining, -d.rate_pct, d.name))


def simulate(debts: list[StrategyDebt], strategy: str, monthly_budget: Decimal | None) -> StrategyResult:
    """Simulation mois par mois (estimation explicable).

    Chaque mois : 1) les intérêts simples du mois s'ajoutent (capital restant × taux / 12) ; 2) chaque dette reçoit
    son minimum ; 3) tout le reste du budget va à la dette prioritaire ; quand elle est soldée, ce qu'elle recevait
    passe à la suivante (effet « boule de neige »).
    """
    ordered = order_debts(debts, strategy)
    if monthly_budget is None or not ordered:
        steps = tuple(PayoffStep(d.id, d.name, d.remaining, d.rate_pct, None) for d in ordered)
        return StrategyResult(strategy, steps, None if ordered else 0, None if ordered else ZERO, True)

    minimums = sum((d.minimum_monthly for d in ordered), ZERO)
    if monthly_budget < minimums:
        steps = tuple(PayoffStep(d.id, d.name, d.remaining, d.rate_pct, None) for d in ordered)
        return StrategyResult(strategy, steps, None, None, False)

    balances = [d.remaining for d in ordered]
    paid_off: list[int | None] = [None] * len(ordered)
    total_interest = ZERO
    month = 0
    while any(b > 0 for b in balances):
        month += 1
        before = sum(balances, ZERO)

        for i, d in enumerate(ordered):
            if balances[i] > 0:
                interest = money(balances[i] * d.rate_pct / Decimal("1200"))
                balances[i] += interest
                total_interest += interest

        available = monthly_budget
        for i, d in enumerate(ordered):  # minimums d'abord
            if balances[i] > 0:
                pay = min(d.minimum_monthly, balances[i], available)
                balances[i] -= pay
                available -= pay
        for i in range(len(ordered)):  # le reste, dans l'ordre de priorité
            if available <= 0:
                break
            if balances[i] > 0:
                pay = min(balances[i], available)
                balances[i] -= pay
                available -= pay
        for i in range(len(ordered)):
            if balances[i] <= 0 and paid_off[i] is None:
                paid_off[i] = month
        # Si un mois entier ne fait pas baisser le total dû (les intérêts dépassent les versements), les dettes ne
        # seront jamais remboursées avec ce budget : inutile de continuer.
        stuck = sum(balances, ZERO) >= before or month >= MAX_SIMULATION_MONTHS
        if stuck and any(b > 0 for b in balances):
            steps = tuple(PayoffStep(d.id, d.name, d.remaining, d.rate_pct, None) for d in ordered)
            return StrategyResult(strategy, steps, None, None, False)

    steps = tuple(PayoffStep(d.id, d.name, d.remaining, d.rate_pct, paid_off[i]) for i, d in enumerate(ordered))
    return StrategyResult(strategy, steps, month, total_interest, True)


def monthly_minimum(installments: list[Installment], remaining_capital: Decimal) -> Decimal:
    """Versement mensuel minimum estimé d'après l'échéancier : montant moyen d'une échéance ramené au mois.

    Échéances hebdomadaires : × 52 / 12. Sans échéancier (souple ou en une fois) : 0, rien n'est imposé chaque mois.
    """
    if len(installments) < 2 or remaining_capital <= 0:
        return ZERO
    ordered = sorted(installments, key=lambda i: i.due_date)
    average = sum((i.amount for i in ordered), ZERO) / len(ordered)
    gap_days = (ordered[-1].due_date - ordered[0].due_date).days / (len(ordered) - 1)
    if gap_days <= 10:  # hebdomadaire
        average = average * Decimal(52) / Decimal(12)
    return min(money(average), remaining_capital)
