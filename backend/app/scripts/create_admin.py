"""Crée (ou promeut) un compte ADMIN depuis la ligne de commande.

Usage (avec Docker) :
    docker compose exec api python -m app.scripts.create_admin

C'est volontairement un script serveur : aucune route de l'API ne permet de devenir ADMIN.
"""
import getpass
import sys

from app.db.session import SessionLocal
from app.modules.auth import service


def main() -> int:
    email = input("Email de l'administrateur : ").strip()
    password = getpass.getpass("Mot de passe (8 caractères minimum) : ")
    confirm = getpass.getpass("Confirmez le mot de passe : ")

    if not email or "@" not in email:
        print("Email invalide.")
        return 1
    if len(password) < 8 or password != confirm:
        print("Mot de passe trop court ou différent de la confirmation.")
        return 1

    with SessionLocal() as db:
        user = service.create_admin(db, email, password)
        print(f"Compte ADMIN prêt : {user.email}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
