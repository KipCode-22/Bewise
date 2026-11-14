"""Catégories communes de départ (cahier des charges §3.3), avec un identifiant technique stable."""
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.modules.categories.models import Category, CategoryType

_EXPENSES = [
    ("food", "Alimentation"),
    ("transport", "Transport"),
    ("housing", "Logement et loyer"),
    ("utilities", "Électricité et eau"),
    ("communication", "Communication"),
    ("health", "Santé"),
    ("education", "Éducation et scolarité"),
    ("subscriptions", "Abonnements"),
    ("bills", "Factures"),
    ("leisure", "Loisirs"),
    ("debt_repayment", "Remboursements"),
    ("other_expense", "Achats divers"),
]
_INCOMES = [
    ("salary", "Salaire"),
    ("scholarship", "Bourse ou allocation"),
    ("family_support", "Aide familiale"),
    ("business", "Activité commerciale ou indépendante"),
    ("side_activity", "Activité secondaire"),
    ("other_income", "Autres revenus"),
]


def _build(items: list[tuple[str, str]], type_: str) -> list[dict]:
    return [
        {"code": code, "name": name, "type": type_, "sort_order": (index + 1) * 10}
        for index, (code, name) in enumerate(items)
    ]


DEFAULT_COMMON_CATEGORIES: list[dict] = _build(_EXPENSES, "EXPENSE") + _build(_INCOMES, "INCOME")


def seed_common_categories(db: Session) -> int:
    """Ajoute les catégories communes manquantes. Idempotent : peut être relancé sans risque."""
    existing = set(db.scalars(select(Category.code).where(Category.code.is_not(None))).all())
    created = 0
    for item in DEFAULT_COMMON_CATEGORIES:
        if item["code"] in existing:
            continue
        db.add(
            Category(
                user_id=None,
                code=item["code"],
                name=item["name"],
                type=CategoryType(item["type"]),
                is_active=True,
                sort_order=item["sort_order"],
            )
        )
        created += 1
    db.commit()
    return created
