"""Analyse des comportements financiers (cahier §5.3, §4.2) : fonctions pures, sans base de données.

Règles de ton (cahier §5.3) : les constats sont compréhensibles, concrets et NON culpabilisants ; les catégories
essentielles (alimentation, logement, santé...) ne reçoivent jamais de piste d'économie ; toute économie est une
estimation, jamais un résultat garanti.
"""
import re
import unicodedata
from dataclasses import dataclass
from datetime import date, timedelta
from decimal import ROUND_CEILING, ROUND_FLOOR, ROUND_HALF_UP, Decimal
from statistics import median

ZERO = Decimal("0")
UNIT = Decimal("1")

WINDOW_DAYS = 90
MIN_HISTORY_DAYS = 30
TOP_CATEGORIES = 5

# Dépenses qui reviennent (non déclarées comme charges récurrentes)
RECURRING_MIN_COUNT = 3
RECURRING_MAX_VARIATION = Decimal("0.15")  # montants à ±15 % autour de leur moyenne
WEEKLY_GAP = (5, 9)  # écart médian entre deux dates, en jours
MONTHLY_GAP = (25, 35)

# Petits achats répétés
SMALL_PERCENTILE = 0.25  # « petit » = dans le quart des dépenses les moins chères
SMALL_MIN_PER_MONTH = 6  # au moins 6 par mois dans une même catégorie

# Dépense inhabituelle : plus de 3 fois le montant habituel de sa catégorie (au moins 5 dépenses pour comparer)
UNUSUAL_FACTOR = Decimal("3")
UNUSUAL_MIN_SAMPLES = 5
UNUSUAL_RECENT_DAYS = 30

# Pistes d'économie : catégories non essentielles d'au moins 5 % des dépenses ; estimation à −10 %
OPPORTUNITY_MIN_SHARE = Decimal("0.05")
OPPORTUNITY_PCT = 10


def round_unit(value: Decimal) -> Decimal:
    return value.quantize(UNIT, rounding=ROUND_HALF_UP)


def floor_unit(value: Decimal) -> Decimal:
    return value.quantize(UNIT, rounding=ROUND_FLOOR)


def ceil_unit(value: Decimal) -> Decimal:
    return value.quantize(UNIT, rounding=ROUND_CEILING)


def monthly(amount: Decimal, days: int) -> Decimal:
    """Montant observé sur `days` jours, ramené à 30 jours."""
    return amount / Decimal(max(days, 1)) * Decimal(30)


def normalize_label(text: str | None) -> str:
    """« Taxi  Moto ! » et « taxi moto » désignent la même dépense : minuscules, sans accents ni ponctuation."""
    if not text:
        return ""
    plain = unicodedata.normalize("NFKD", text).encode("ascii", "ignore").decode("ascii").lower()
    return " ".join(re.sub(r"[^a-z0-9]+", " ", plain).split())


@dataclass(frozen=True)
class Expense:
    day: date
    amount: Decimal
    category_id: object
    code: str | None
    name: str | None
    description: str | None
    from_recurring_charge: bool  # payée depuis une charge récurrente déclarée


@dataclass(frozen=True)
class CategorySpend:
    category_id: object
    code: str | None
    name: str | None
    amount: Decimal
    share_pct: float
    monthly: Decimal
    essential: bool


def top_categories(expenses: list[Expense], days: int, essential_codes: frozenset[str]) -> list[CategorySpend]:
    totals: dict[object, list] = {}
    for e in expenses:
        entry = totals.setdefault(e.category_id, [e.code, e.name, ZERO])
        entry[2] += e.amount
    grand = sum((v[2] for v in totals.values()), ZERO)
    rows = [
        CategorySpend(
            cid,
            code,
            name,
            amount,
            round(float(amount / grand * 100), 1) if grand > 0 else 0.0,
            round_unit(monthly(amount, days)),
            code in essential_codes if code else False,
        )
        for cid, (code, name, amount) in totals.items()
    ]
    return sorted(rows, key=lambda r: r.amount, reverse=True)[:TOP_CATEGORIES]


@dataclass(frozen=True)
class Averages:
    daily: Decimal
    weekly: Decimal
    monthly: Decimal


def averages(total: Decimal, days: int) -> Averages:
    per_day = total / Decimal(max(days, 1))
    return Averages(round_unit(per_day), round_unit(per_day * 7), round_unit(per_day * 30))


@dataclass(frozen=True)
class MonthBlock:
    date_from: date
    date_to: date
    income: Decimal
    expense: Decimal


def evolution(blocks: list[MonthBlock]) -> tuple[list[MonthBlock], float | None]:
    """Blocs de 30 jours du plus ancien au plus récent, et la variation des dépenses entre les deux derniers (en %)."""
    ordered = sorted(blocks, key=lambda b: b.date_from)
    change = None
    if len(ordered) >= 2 and ordered[-2].expense > 0:
        change = round(float((ordered[-1].expense - ordered[-2].expense) / ordered[-2].expense * 100), 1)
    return ordered, change


@dataclass(frozen=True)
class RecurringPattern:
    label: str  # description telle que saisie la dernière fois (ou nom de la catégorie)
    category_id: object
    code: str | None
    name: str | None
    typical_amount: Decimal
    frequency: str  # WEEKLY | MONTHLY
    count: int
    monthly_cost: Decimal
    last_date: date


def recurring_patterns(expenses: list[Expense]) -> list[RecurringPattern]:
    """Dépenses qui reviennent à intervalle régulier avec un montant proche, et qui ne sont PAS déjà des charges
    récurrentes déclarées : beWise propose de les déclarer, pour qu'elles comptent dans le budget à venir.

    Regroupement : même catégorie + même description (normalisée). Il faut au moins 3 occurrences, des montants à ±15 %
    et un écart médian entre deux dates d'environ une semaine ou un mois.
    """
    groups: dict[tuple, list[Expense]] = {}
    for e in expenses:
        label = normalize_label(e.description)
        if e.from_recurring_charge or not label:
            continue
        groups.setdefault((e.category_id, label), []).append(e)

    patterns = []
    for items in groups.values():
        if len(items) < RECURRING_MIN_COUNT:
            continue
        items.sort(key=lambda e: e.day)
        amounts = [e.amount for e in items]
        mean = sum(amounts, ZERO) / len(amounts)
        if mean <= 0 or any(abs(a - mean) > mean * RECURRING_MAX_VARIATION for a in amounts):
            continue
        gaps = [(b.day - a.day).days for a, b in zip(items, items[1:], strict=False)]
        gap = median(gaps)
        if WEEKLY_GAP[0] <= gap <= WEEKLY_GAP[1]:
            frequency, per_month, band = "WEEKLY", Decimal(52) / Decimal(12), WEEKLY_GAP
        elif MONTHLY_GAP[0] <= gap <= MONTHLY_GAP[1]:
            frequency, per_month, band = "MONTHLY", Decimal(1), MONTHLY_GAP
        else:
            continue
        # La médiane seule ne suffit pas (2 et 15 jours donnent 8,5) : au moins deux écarts sur trois doivent
        # vraiment tomber dans la bande. Une semaine manquée de temps en temps reste tolérée.
        regular = sum(1 for g in gaps if band[0] <= g <= band[1])
        if regular * 3 < len(gaps) * 2:
            continue
        typical = round_unit(Decimal(median(amounts)))
        last = items[-1]
        patterns.append(
            RecurringPattern(
                label=(last.description or "").strip(),
                category_id=last.category_id,
                code=last.code,
                name=last.name,
                typical_amount=typical,
                frequency=frequency,
                count=len(items),
                monthly_cost=round_unit(typical * per_month),
                last_date=last.day,
            )
        )
    return sorted(patterns, key=lambda p: p.monthly_cost, reverse=True)


@dataclass(frozen=True)
class SmallPurchases:
    category_id: object
    code: str | None
    name: str | None
    threshold: Decimal  # « petit » = au plus ce montant
    per_month: Decimal  # nombre d'achats par mois (arrondi)
    monthly_total: Decimal
    typical_amount: Decimal


def small_threshold(expenses: list[Expense]) -> Decimal:
    """Le quart des dépenses les moins chères de l'utilisateur : ce qui est « petit » dépend de chacun."""
    amounts = sorted(e.amount for e in expenses)
    if not amounts:
        return ZERO
    index = max(int(len(amounts) * SMALL_PERCENTILE) - 1, 0)
    return ceil_unit(amounts[index])


def small_repeated(expenses: list[Expense], days: int) -> list[SmallPurchases]:
    """Petits achats répétés (cahier §4.2) : au moins 6 par mois dans une même catégorie, chacun sous le seuil."""
    threshold = small_threshold(expenses)
    groups: dict[object, list[Expense]] = {}
    for e in expenses:
        if not e.from_recurring_charge and e.amount <= threshold:
            groups.setdefault(e.category_id, []).append(e)
    rows = []
    for cid, items in groups.items():
        per_month = Decimal(len(items)) / Decimal(max(days, 1)) * Decimal(30)
        if per_month < SMALL_MIN_PER_MONTH:
            continue
        total = sum((e.amount for e in items), ZERO)
        rows.append(
            SmallPurchases(
                cid,
                items[0].code,
                items[0].name,
                threshold,
                round_unit(per_month),
                round_unit(monthly(total, days)),
                round_unit(Decimal(median([e.amount for e in items]))),
            )
        )
    return sorted(rows, key=lambda r: r.monthly_total, reverse=True)


@dataclass(frozen=True)
class UnusualExpense:
    day: date
    amount: Decimal
    category_id: object
    code: str | None
    name: str | None
    description: str | None
    usual_amount: Decimal  # montant habituel (médiane) de la catégorie
    times: float  # combien de fois le montant habituel


def unusual_expenses(expenses: list[Expense], as_of: date) -> list[UnusualExpense]:
    """Dépenses des 30 derniers jours au moins 3 fois plus élevées que le montant habituel de leur catégorie.

    Ce n'est qu'un constat, pas un reproche : un achat ponctuel important est souvent normal.
    """
    by_category: dict[object, list[Expense]] = {}
    for e in expenses:
        by_category.setdefault(e.category_id, []).append(e)
    found = []
    recent_from = as_of - timedelta(days=UNUSUAL_RECENT_DAYS - 1)
    for items in by_category.values():
        if len(items) < UNUSUAL_MIN_SAMPLES:
            continue
        usual = Decimal(median([e.amount for e in items]))
        if usual <= 0:
            continue
        for e in items:
            if e.day >= recent_from and e.amount >= usual * UNUSUAL_FACTOR:
                found.append(
                    UnusualExpense(
                        e.day,
                        e.amount,
                        e.category_id,
                        e.code,
                        e.name,
                        e.description,
                        round_unit(usual),
                        round(float(e.amount / usual), 1),
                    )
                )
    return sorted(found, key=lambda u: u.day, reverse=True)


@dataclass(frozen=True)
class SavingOpportunity:
    category_id: object
    code: str | None
    name: str | None
    monthly: Decimal
    reduction_pct: int
    estimated_saving: Decimal  # par mois, arrondi à l'unité INFÉRIEURE (estimation prudente)


def saving_opportunities(
    expenses: list[Expense], days: int, essential_codes: frozenset[str]
) -> list[SavingOpportunity]:
    """Pistes d'économie : seulement des catégories NON essentielles, d'au moins 5 % des dépenses courantes.
    Les charges récurrentes déclarées en sont exclues (on ne réduit pas un loyer de 10 %)."""
    variable = [e for e in expenses if not e.from_recurring_charge]
    total = sum((e.amount for e in variable), ZERO)
    by_category: dict[object, list] = {}
    for e in variable:
        entry = by_category.setdefault(e.category_id, [e.code, e.name, ZERO])
        entry[2] += e.amount
    rows = []
    for cid, (code, name, amount) in by_category.items():
        if code in essential_codes or total <= 0 or amount < total * OPPORTUNITY_MIN_SHARE:
            continue
        # L'économie se calcule sur le montant mensuel AFFICHÉ (arrondi) : 10 000 par mois donne bien 1 000.
        per_month = round_unit(monthly(amount, days))
        rows.append(
            SavingOpportunity(cid, code, name, per_month, OPPORTUNITY_PCT, floor_unit(per_month * OPPORTUNITY_PCT / 100))
        )
    return sorted(rows, key=lambda r: r.monthly, reverse=True)
