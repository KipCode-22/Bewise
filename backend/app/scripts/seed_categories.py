"""Ajoute les catégories communes manquantes (idempotent).

Usage : docker compose exec api python -m app.scripts.seed_categories
La migration 0002 les crée déjà ; ce script sert si de nouvelles catégories par défaut sont ajoutées plus tard.
"""
from app.db.session import SessionLocal
from app.modules.categories.seed import seed_common_categories


def main() -> None:
    with SessionLocal() as db:
        created = seed_common_categories(db)
    print(f"{created} catégorie(s) commune(s) ajoutée(s).")


if __name__ == "__main__":
    main()
