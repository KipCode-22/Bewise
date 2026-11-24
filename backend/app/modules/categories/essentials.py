"""Catégories communes considérées comme ESSENTIELLES (validé avec le porteur du projet, étape 7).

Elles servent au ton des messages, jamais à juger l'utilisateur (cahier §5.3) :
- un achat essentiel n'est jamais « déconseillé » : il est « à prévoir », et beWise montre comment le faire tenir ;
- un scénario d'économie sur une catégorie essentielle rappelle que réduire peut être difficile.
"""

ESSENTIAL_CODES: frozenset[str] = frozenset(
    {
        "food",  # Alimentation
        "housing",  # Logement et loyer
        "utilities",  # Électricité et eau
        "health",  # Santé
        "education",  # Éducation et scolarité
        "transport",  # Transport
        "debt_repayment",  # Remboursements
    }
)


def is_essential(code: str | None) -> bool:
    return code is not None and code in ESSENTIAL_CODES
