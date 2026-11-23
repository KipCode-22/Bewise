"""Règles métier des dettes (à rembourser) et des créances (à recevoir).

Séparations strictes (cahier) :
- un emprunt n'est pas un revenu, un prêt n'est pas une dépense ;
- un remboursement de capital n'est pas une dépense du quotidien ; les intérêts sont suivis à part ;
- enregistrer un remboursement ne crée AUCUNE opération : il agit sur le solde par le flux des dettes
  (voir `repository.balance_flow`). Rien n'est donc compté deux fois.

Budget : les échéances des DETTES dues avant le prochain revenu sont retranchées du disponible. Les CRÉANCES ne
sont jamais comptées comme de l'argent disponible (comme un revenu attendu) : on ne dépense pas l'argent qu'on
n'a pas encore récupéré.
"""
import uuid
from datetime import date, timedelta
from decimal import Decimal

from sqlalchemy import select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app.core.clock import utcnow
from app.core.exceptions import AppError
from app.modules.categories.models import Category
from app.modules.debts import calculations as calc
from app.modules.debts import repository
from app.modules.debts.models import (
    Debt,
    DebtDirection,
    DebtInstallment,
    DebtPayment,
    RepaymentMode,
)
from app.modules.debts.schemas import (
    DebtCreate,
    DebtDetail,
    DebtRead,
    DebtSideSummary,
    DebtsSummary,
    DebtUpdate,
    InstallmentRead,
    PaymentCreate,
    PaymentRead,
    ScheduleInput,
    ScheduleReplace,
    SimilarCharge,
    StrategyComparison,
    StrategyRead,
    StrategyStep,
)
from app.modules.profiles import repository as profiles_repo
from app.modules.recurring.models import RecurringCharge
from app.modules.users.models import User

ZERO = Decimal("0")
DEBT_REPAYMENT_CODE = "debt_repayment"  # catégorie commune « Remboursements »

NOT_FOUND = "Dette ou créance introuvable."
PAYMENT_NOT_FOUND = "Remboursement introuvable."
BORROWED_FUTURE = "La date de l'emprunt (ou du prêt) ne peut pas être dans le futur."
DATE_TOO_OLD = "La date est trop ancienne."
DATE_TOO_FAR = "La date limite est trop éloignée."
DUE_BEFORE_BORROWED = "La date limite doit suivre la date de l'emprunt."
DUE_REQUIRED = "Un remboursement en une fois demande une date limite."
SCHEDULE_REQUIRED = "Un remboursement par échéances demande un échéancier."
SCHEDULE_FORBIDDEN = "Un échéancier ne s'utilise qu'avec le mode « par échéances »."
SCHEDULE_ONE_OF = "Donnez soit des échéances saisies, soit une génération automatique, pas les deux."
SCHEDULE_EMPTY = "L'échéancier doit contenir au moins une échéance."
SCHEDULE_BEFORE = "Une échéance ne peut pas précéder la date de l'emprunt."
SCHEDULE_TOO_SMALL = "L'échéancier ne couvre pas le capital restant à rembourser."
SCHEDULE_DUE_DATE = "Avec un échéancier, la date limite est celle de la dernière échéance."
REPAID_TOO_MUCH = "Le capital déjà remboursé doit être inférieur au montant emprunté."
REPAID_AFTER_START = (
    "Ce prêt date d'après votre solde de départ : enregistrez ses remboursements un par un plutôt qu'en "
    "« déjà remboursé »."
)
PRINCIPAL_TOO_LOW = "Le montant ne peut pas être inférieur au capital déjà remboursé."
PAYMENT_EMPTY = "Indiquez un montant de capital ou d'intérêts."
PAYMENT_FUTURE = "Un remboursement ne peut pas être daté dans le futur."
PAYMENT_BEFORE = "Un remboursement ne peut pas précéder la date de l'emprunt."
PAYMENT_TOO_MUCH = "Le capital versé dépasse le reste à rembourser."
ALREADY_SETTLED = "Cette dette est déjà soldée."
ALREADY_DELETED = "Ce remboursement appartient à une dette supprimée."


# ---------------------------------------------------------------------------------------------------------
# Calcul de l'état
# ---------------------------------------------------------------------------------------------------------
def _today() -> date:
    return utcnow().date()


def _remaining_at_entry(debt: Debt) -> Decimal:
    return debt.principal - debt.repaid_before_tracking


def _installments(debt: Debt) -> list[calc.Installment]:
    if debt.repayment_mode == RepaymentMode.INSTALLMENTS:
        return [calc.Installment(i.seq, i.due_date, i.amount) for i in debt.installments]
    return calc.implicit_installment(
        remaining_at_entry=_remaining_at_entry(debt),
        rate_pct=debt.interest_rate_pct,
        borrowed_on=debt.borrowed_on,
        due_date=debt.due_date,
    )


def _expected_interest(debt: Debt) -> Decimal | None:
    """Intérêts prévus. Échéancier : ce qu'il demande au-delà du capital. Sinon : intérêt simple jusqu'à la date limite."""
    if debt.repayment_mode == RepaymentMode.INSTALLMENTS:
        total = sum((i.amount for i in debt.installments), ZERO)
        return max(total - _remaining_at_entry(debt), ZERO)
    if debt.interest_rate_pct is None:
        return None
    if debt.due_date is None:
        return None  # souple sans date limite : la durée est inconnue
    return calc.simple_interest(_remaining_at_entry(debt), debt.interest_rate_pct, debt.borrowed_on, debt.due_date)


def state(debt: Debt, as_of: date | None = None) -> calc.DebtState:
    return calc.compute_state(
        principal=debt.principal,
        repaid_before_tracking=debt.repaid_before_tracking,
        installments=_installments(debt),
        expected_interest=_expected_interest(debt),
        payments=[calc.Payment(p.paid_on, p.capital, p.interest) for p in debt.payments],
        as_of=as_of or _today(),
    )


def _since(db: Session, user_id: uuid.UUID) -> date | None:
    profile = profiles_repo.get_by_user_id(db, user_id)
    return profile.opening_balance_date if profile else None


def to_read(debt: Debt, since: date | None, as_of: date | None = None) -> DebtRead:
    s = state(debt, as_of)
    return DebtRead(
        id=debt.id,
        direction=debt.direction,
        counterparty=debt.counterparty,
        counterparty_type=debt.counterparty_type,
        principal=debt.principal,
        borrowed_on=debt.borrowed_on,
        due_date=debt.due_date,
        interest_rate_pct=debt.interest_rate_pct,
        repayment_mode=debt.repayment_mode,
        repaid_before_tracking=debt.repaid_before_tracking,
        note=debt.note,
        status=s.status,
        remaining_capital=s.remaining_capital,
        capital_paid=s.capital_paid,
        interest_paid=s.interest_paid,
        expected_interest=s.expected_interest,
        progress_pct=s.progress_pct,
        overdue_amount=s.overdue_amount,
        days_overdue=s.days_overdue,
        next_due_date=s.next_due_date,
        next_due_amount=s.next_due_amount,
        counted_in_balance=since is None or debt.borrowed_on >= since,
        created_at=debt.created_at,
    )


def _similar_charges(db: Session, debt: Debt) -> list[SimilarCharge]:
    """Charges récurrentes actives classées « Remboursements » : la même mensualité risque d'être comptée deux fois
    (une fois comme charge, une fois comme échéance de la dette). On les signale, on ne décide pas à la place de
    l'utilisateur."""
    if debt.direction != DebtDirection.OWED:
        return []
    rows = db.scalars(
        select(RecurringCharge)
        .join(Category, RecurringCharge.category_id == Category.id)
        .where(
            RecurringCharge.user_id == debt.user_id,
            RecurringCharge.deleted_at.is_(None),
            RecurringCharge.is_active.is_(True),
            Category.code == DEBT_REPAYMENT_CODE,
        )
        .order_by(RecurringCharge.next_due_date)
    ).all()
    return [SimilarCharge(id=c.id, name=c.name, amount=c.amount) for c in rows]


def to_detail(db: Session, debt: Debt, since: date | None) -> DebtDetail:
    s = state(debt)
    return DebtDetail(
        **to_read(debt, since).model_dump(),
        schedule=[
            InstallmentRead(seq=r.seq, due_date=r.due_date, amount=r.amount, paid=r.paid, remaining=r.remaining, state=r.state)
            for r in s.schedule
        ],
        payments=[PaymentRead.model_validate(p) for p in debt.payments],
        similar_charges=_similar_charges(db, debt),
    )


# ---------------------------------------------------------------------------------------------------------
# Validation
# ---------------------------------------------------------------------------------------------------------
def _clean(text: str | None) -> str | None:
    return (text or "").strip() or None


def _check_dates(borrowed_on: date, due_date: date | None) -> None:
    today = _today()
    if borrowed_on > today + timedelta(days=1):  # un jour de tolérance (fuseau)
        raise AppError(422, BORROWED_FUTURE)
    if borrowed_on < today - timedelta(days=366 * 50):
        raise AppError(422, DATE_TOO_OLD)
    if due_date is not None:
        if due_date < borrowed_on:
            raise AppError(422, DUE_BEFORE_BORROWED)
        if due_date > today + timedelta(days=366 * 50):
            raise AppError(422, DATE_TOO_FAR)


def _check_repaid_before(principal: Decimal, repaid: Decimal, borrowed_on: date, since: date | None) -> None:
    if repaid >= principal:
        raise AppError(422, REPAID_TOO_MUCH)
    # « Déjà remboursé » ne vaut que pour un emprunt antérieur au suivi : sinon le solde serait faux (l'emprunt
    # compterait, mais pas ses remboursements). Sans solde de départ, on ne peut pas juger : on accepte.
    if repaid > 0 and since is not None and borrowed_on >= since:
        raise AppError(422, REPAID_AFTER_START)


def _build_schedule(
    schedule: ScheduleInput, *, remaining_at_entry: Decimal, rate: Decimal | None, borrowed_on: date
) -> list[calc.Installment]:
    if (schedule.installments is None) == (schedule.generate is None):
        raise AppError(422, SCHEDULE_ONE_OF)
    if schedule.generate is not None:
        g = schedule.generate
        if g.first_due_date < borrowed_on:
            raise AppError(422, SCHEDULE_BEFORE)
        items = calc.generate_schedule(
            capital=remaining_at_entry,
            rate_pct=rate,
            start=borrowed_on,
            first_due=g.first_due_date,
            count=g.count,
            frequency=g.frequency,
            installment_amount=g.installment_amount,
        )
    else:
        entries = sorted(schedule.installments or [], key=lambda e: e.due_date)
        if not entries:
            raise AppError(422, SCHEDULE_EMPTY)
        if entries[0].due_date < borrowed_on:
            raise AppError(422, SCHEDULE_BEFORE)
        items = [calc.Installment(i + 1, e.due_date, e.amount) for i, e in enumerate(entries)]

    if sum((i.amount for i in items), ZERO) < remaining_at_entry:
        raise AppError(422, SCHEDULE_TOO_SMALL)
    today = _today()
    if items[-1].due_date > today + timedelta(days=366 * 50):
        raise AppError(422, DATE_TOO_FAR)
    return items


def _clear_installments(db: Session, debt: Debt) -> None:
    """Supprime l'ancien échéancier AVANT d'écrire le nouveau : SQLAlchemy insère avant de supprimer, ce qui
    heurterait la contrainte d'unicité (dette, numéro d'échéance)."""
    if debt.installments:
        debt.installments = []
        db.flush()


def _apply_mode(
    db: Session, debt: Debt, mode: RepaymentMode, due_date: date | None, schedule: ScheduleInput | None
) -> None:
    """Applique un mode de remboursement (et son échéancier) à la dette, après validation."""
    if mode == RepaymentMode.INSTALLMENTS:
        if schedule is None:
            raise AppError(422, SCHEDULE_REQUIRED)
        if due_date is not None:
            raise AppError(422, SCHEDULE_DUE_DATE)
        items = _build_schedule(
            schedule,
            remaining_at_entry=_remaining_at_entry(debt),
            rate=debt.interest_rate_pct,
            borrowed_on=debt.borrowed_on,
        )
        _clear_installments(db, debt)
        debt.installments = [DebtInstallment(seq=i.seq, due_date=i.due_date, amount=i.amount) for i in items]
        debt.due_date = items[-1].due_date
    else:
        if schedule is not None:
            raise AppError(422, SCHEDULE_FORBIDDEN)
        if mode == RepaymentMode.LUMP_SUM and due_date is None:
            raise AppError(422, DUE_REQUIRED)
        _check_dates(debt.borrowed_on, due_date)
        _clear_installments(db, debt)
        debt.due_date = due_date
    debt.repayment_mode = mode


def _get(db: Session, user: User, debt_id: uuid.UUID, *, lock: bool = False) -> Debt:
    debt = repository.get(db, user.id, debt_id, lock=lock)
    if debt is None:
        raise AppError(404, NOT_FOUND)  # 404 aussi pour la dette d'un autre : on ne révèle rien
    return debt


def _mark_debts_question_answered(db: Session, user_id: uuid.UUID) -> None:
    """Saisir une dette répond de fait à la question « Avez-vous des emprunts en cours ? »."""
    profile = profiles_repo.get_by_user_id(db, user_id)
    if profile is not None and profile.debts_declared_at is None:
        profile.debts_declared_at = utcnow()


# ---------------------------------------------------------------------------------------------------------
# Opérations
# ---------------------------------------------------------------------------------------------------------
def list_debts(
    db: Session, user: User, direction: DebtDirection | None, include_settled: bool
) -> list[DebtRead]:
    since = _since(db, user.id)
    items = [to_read(d, since) for d in repository.list_for_user(db, user.id, direction)]
    if not include_settled:
        items = [d for d in items if d.status != calc.SETTLED]
    # En retard d'abord, puis la prochaine échéance la plus proche ; les soldées en dernier.
    rank = {calc.OVERDUE: 0, calc.ACTIVE: 1, calc.SETTLED: 2}
    return sorted(items, key=lambda d: (rank[d.status], d.next_due_date is None, d.next_due_date or date.max))


def get_debt(db: Session, user: User, debt_id: uuid.UUID) -> DebtDetail:
    return to_detail(db, _get(db, user, debt_id), _since(db, user.id))


def create(db: Session, user: User, payload: DebtCreate, idempotency_key: str | None) -> tuple[DebtDetail, bool]:
    """Renvoie (dette, créée ?). Avec la même clé d'idempotence, la dette n'est créée qu'une fois."""
    key = (idempotency_key or "").strip() or None
    since = _since(db, user.id)
    if key is not None:
        existing = repository.find_by_key(db, user.id, key)
        if existing is not None and existing.deleted_at is None:
            return to_detail(db, existing, since), False

    _check_dates(payload.borrowed_on, payload.due_date)
    _check_repaid_before(payload.principal, payload.repaid_before_tracking, payload.borrowed_on, since)

    debt = Debt(
        user_id=user.id,
        direction=payload.direction,
        counterparty=payload.counterparty,
        counterparty_type=payload.counterparty_type,
        principal=payload.principal,
        borrowed_on=payload.borrowed_on,
        interest_rate_pct=payload.interest_rate_pct,
        repaid_before_tracking=payload.repaid_before_tracking,
        note=_clean(payload.note),
        idempotency_key=key,
    )
    _apply_mode(db, debt, payload.repayment_mode, payload.due_date, payload.schedule)
    db.add(debt)
    _mark_debts_question_answered(db, user.id)
    try:
        db.commit()
    except IntegrityError:
        db.rollback()
        existing = repository.find_by_key(db, user.id, key) if key else None
        if existing is None:
            raise
        return to_detail(db, existing, since), False
    db.refresh(debt)
    return to_detail(db, debt, since), True


def update(db: Session, user: User, debt_id: uuid.UUID, payload: DebtUpdate) -> DebtDetail:
    debt = _get(db, user, debt_id, lock=True)
    data = payload.model_dump(exclude_unset=True)
    since = _since(db, user.id)

    for key_, value in data.items():
        if value is None and key_ not in ("due_date", "interest_rate_pct", "note"):
            raise AppError(422, f"Le champ « {key_} » ne peut pas être vide.")
    if "note" in data:
        data["note"] = _clean(data["note"])

    # On valide l'état FINAL (valeurs envoyées + valeurs existantes) avant de modifier quoi que ce soit.
    principal = data.get("principal", debt.principal)
    borrowed_on = data.get("borrowed_on", debt.borrowed_on)
    repaid = data.get("repaid_before_tracking", debt.repaid_before_tracking)
    if "due_date" in data and debt.repayment_mode == RepaymentMode.INSTALLMENTS:
        raise AppError(422, SCHEDULE_DUE_DATE)
    due_date = data.get("due_date", debt.due_date)
    if debt.repayment_mode == RepaymentMode.LUMP_SUM and due_date is None:
        raise AppError(422, DUE_REQUIRED)

    _check_dates(borrowed_on, due_date)
    installments = debt.installments if debt.repayment_mode == RepaymentMode.INSTALLMENTS else []
    if installments and installments[0].due_date < borrowed_on:
        raise AppError(422, SCHEDULE_BEFORE)
    if "repaid_before_tracking" in data or "borrowed_on" in data or "principal" in data:
        _check_repaid_before(principal, repaid, borrowed_on, since)
    capital_paid = sum((p.capital for p in debt.payments), ZERO)
    if principal - repaid < capital_paid:
        raise AppError(422, PRINCIPAL_TOO_LOW)
    if installments and sum((i.amount for i in installments), ZERO) < principal - repaid:
        raise AppError(422, SCHEDULE_TOO_SMALL)
    if any(p.paid_on < borrowed_on for p in debt.payments):
        raise AppError(422, PAYMENT_BEFORE)

    for key_, value in data.items():
        setattr(debt, key_, value)
    db.commit()
    db.refresh(debt)
    return to_detail(db, debt, since)


def replace_schedule(db: Session, user: User, debt_id: uuid.UUID, payload: ScheduleReplace) -> DebtDetail:
    """Change le mode de remboursement et/ou l'échéancier. Les remboursements déjà faits restent et sont
    ré-imputés sur le nouvel échéancier (la plus ancienne échéance d'abord)."""
    debt = _get(db, user, debt_id, lock=True)
    _apply_mode(db, debt, payload.repayment_mode, payload.due_date, payload.schedule)
    db.commit()
    db.refresh(debt)
    return to_detail(db, debt, _since(db, user.id))


def delete(db: Session, user: User, debt_id: uuid.UUID) -> None:
    """Suppression logique : la dette et ses remboursements cessent de compter (solde, budget, alertes)."""
    debt = _get(db, user, debt_id)
    debt.deleted_at = utcnow()
    db.commit()


def add_payment(
    db: Session, user: User, debt_id: uuid.UUID, payload: PaymentCreate, idempotency_key: str | None
) -> tuple[DebtDetail, bool]:
    """Enregistre un remboursement (versé pour une dette, reçu pour une créance). Ne crée AUCUNE opération."""
    key = (idempotency_key or "").strip() or None
    since = _since(db, user.id)
    if key is not None:
        existing = repository.find_payment_by_key(db, user.id, key)
        if existing is not None:
            debt = repository.get(db, user.id, existing.debt_id)
            if debt is None:
                raise AppError(409, ALREADY_DELETED)
            return to_detail(db, debt, since), False

    debt = _get(db, user, debt_id, lock=True)
    if payload.capital + payload.interest <= 0:
        raise AppError(422, PAYMENT_EMPTY)
    paid_on = payload.paid_on or _today()
    if paid_on > _today() + timedelta(days=1):
        raise AppError(422, PAYMENT_FUTURE)
    if paid_on < debt.borrowed_on:
        raise AppError(422, PAYMENT_BEFORE)
    current = state(debt)
    if current.status == calc.SETTLED:
        raise AppError(409, ALREADY_SETTLED)
    if payload.capital > current.remaining_capital:
        raise AppError(422, PAYMENT_TOO_MUCH)

    db.add(
        DebtPayment(
            debt_id=debt.id,
            user_id=user.id,
            capital=payload.capital,
            interest=payload.interest,
            paid_on=paid_on,
            note=_clean(payload.note),
            idempotency_key=key,
        )
    )
    try:
        db.commit()
    except IntegrityError:
        db.rollback()
        existing = repository.find_payment_by_key(db, user.id, key) if key else None
        if existing is None:
            raise
        refreshed = repository.get(db, user.id, existing.debt_id)
        if refreshed is None:
            raise AppError(409, ALREADY_DELETED) from None
        return to_detail(db, refreshed, since), False
    db.expire(debt)
    return to_detail(db, _get(db, user, debt_id), since), True


def delete_payment(db: Session, user: User, debt_id: uuid.UUID, payment_id: uuid.UUID) -> DebtDetail:
    """Annule un remboursement saisi par erreur (suppression logique) : le solde et le reste à payer sont recalculés."""
    debt = _get(db, user, debt_id, lock=True)
    payment = repository.get_payment(db, user.id, debt.id, payment_id)
    if payment is None:
        raise AppError(404, PAYMENT_NOT_FOUND)
    payment.deleted_at = utcnow()
    db.commit()
    db.expire(debt)
    return to_detail(db, _get(db, user, debt_id), _since(db, user.id))


# ---------------------------------------------------------------------------------------------------------
# Intégration : solde, budget, tableau de bord, stratégies
# ---------------------------------------------------------------------------------------------------------
def balance_flow(db: Session, user_id: uuid.UUID, since: date | None) -> Decimal:
    return repository.balance_flow(db, user_id, since)


def debts_due_total(db: Session, user_id: uuid.UUID, *, as_of: date, horizon: date) -> Decimal:
    """Échéances de DETTES à verser avant `horizon` (exclu), retards compris. Les créances n'y entrent jamais."""
    total = ZERO
    for debt in repository.list_for_user(db, user_id, DebtDirection.OWED):
        total += calc.due_before(state(debt, as_of), horizon)
    return total


def _side(debts: list[Debt], as_of: date, month: tuple[date, date]) -> DebtSideSummary:
    states = [(d, state(d, as_of)) for d in debts]
    open_ = [(d, s) for d, s in states if s.status != calc.SETTLED]
    overdue = [s for _, s in open_ if s.status == calc.OVERDUE]
    upcoming = sorted((s for _, s in open_ if s.next_due_date is not None), key=lambda s: s.next_due_date)
    interest = sum(
        (p.interest for d in debts for p in d.payments if month[0] <= p.paid_on <= month[1]),
        ZERO,
    )
    return DebtSideSummary(
        count=len(open_),
        remaining=sum((s.remaining_capital for _, s in open_), ZERO),
        overdue_count=len(overdue),
        overdue_amount=sum((s.overdue_amount for s in overdue), ZERO),
        next_due_date=upcoming[0].next_due_date if upcoming else None,
        next_due_amount=upcoming[0].next_due_amount if upcoming else None,
        interest_month=interest,
    )


def summary(db: Session, user_id: uuid.UUID, *, as_of: date, month: tuple[date, date]) -> DebtsSummary:
    debts = repository.list_for_user(db, user_id)
    return DebtsSummary(
        owed=_side([d for d in debts if d.direction == DebtDirection.OWED], as_of, month),
        lent=_side([d for d in debts if d.direction == DebtDirection.LENT], as_of, month),
    )


def _strategy_read(result: calc.StrategyResult) -> StrategyRead:
    return StrategyRead(
        strategy=result.strategy,
        order=[
            StrategyStep(
                debt_id=step.id,
                counterparty=step.name,
                remaining=step.remaining,
                interest_rate_pct=step.rate_pct,
                paid_off_month=step.paid_off_month,
            )
            for step in result.order
        ],
        months=result.months,
        total_interest=result.total_interest,
        feasible=result.feasible,
    )


def strategy(db: Session, user: User, monthly_budget: Decimal | None) -> StrategyComparison:
    """Compare avalanche (taux le plus élevé d'abord) et boule de neige (plus petite dette d'abord).

    Sans budget mensuel : seulement l'ordre conseillé. Avec : une simulation mois par mois (estimation).
    """
    debts: list[calc.StrategyDebt] = []
    for debt in repository.list_for_user(db, user.id, DebtDirection.OWED):
        s = state(debt)
        if s.remaining_capital <= 0:
            continue
        debts.append(
            calc.StrategyDebt(
                id=debt.id,
                name=debt.counterparty,
                remaining=s.remaining_capital,
                rate_pct=debt.interest_rate_pct or ZERO,
                minimum_monthly=calc.monthly_minimum(_installments(debt), s.remaining_capital)
                if debt.repayment_mode == RepaymentMode.INSTALLMENTS
                else ZERO,
            )
        )
    avalanche = calc.simulate(debts, calc.AVALANCHE, monthly_budget)
    snowball = calc.simulate(debts, calc.SNOWBALL, monthly_budget)

    cheapest: str | None = None
    saved: Decimal | None = None
    if monthly_budget is not None and avalanche.feasible and snowball.feasible and debts:
        a, b = avalanche.total_interest or ZERO, snowball.total_interest or ZERO
        cheapest = calc.AVALANCHE if a <= b else calc.SNOWBALL
        saved = abs(a - b)

    return StrategyComparison(
        monthly_budget=monthly_budget,
        minimum_monthly=sum((d.minimum_monthly for d in debts), ZERO),
        avalanche=_strategy_read(avalanche),
        snowball=_strategy_read(snowball),
        cheapest=cheapest,
        interest_saved=saved,
    )
