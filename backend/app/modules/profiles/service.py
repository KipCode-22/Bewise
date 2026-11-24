import uuid
from datetime import timedelta

from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app.core.clock import utcnow
from app.core.exceptions import AppError
from app.modules.admin import settings as admin_settings
from app.modules.profiles import repository
from app.modules.profiles.models import UserProfile
from app.modules.profiles.schemas import ProfileUpdate

BALANCE_PAIR = "Le solde de départ et sa date doivent être renseignés ensemble."
BALANCE_IN_FUTURE = "La date du solde de départ ne peut pas être dans le futur."
PAYDAY_MONTHLY_ONLY = "Le jour de paie ne s'applique qu'à un revenu mensuel."


def get_or_create(db: Session, user_id: uuid.UUID) -> UserProfile:
    """Le profil est créé à la première lecture : aucun impact sur l'inscription."""
    profile = repository.get_by_user_id(db, user_id)
    if profile is not None:
        return profile

    # Devise et langue par défaut : celles choisies par l'administrateur (paramètres généraux), sinon la configuration.
    values = admin_settings.get_all(db)
    profile = UserProfile(
        user_id=user_id,
        currency=values["default_currency"],
        language=values["default_language"],
    )
    db.add(profile)
    try:
        db.commit()
    except IntegrityError:  # deux requêtes simultanées : l'autre a déjà créé le profil
        db.rollback()
        existing = repository.get_by_user_id(db, user_id)
        if existing is None:
            raise
        return existing
    return profile


def update_profile(db: Session, user_id: uuid.UUID, payload: ProfileUpdate) -> UserProfile:
    profile = get_or_create(db, user_id)
    data = payload.model_dump(exclude_unset=True)  # uniquement les champs réellement envoyés

    if "display_name" in data:
        data["display_name"] = data["display_name"] or None  # "" ou null : on efface le nom

    for field in ("currency", "language"):
        if field in data and data[field] is None:
            raise AppError(422, f"Le champ « {field} » ne peut pas être vide.")

    # On valide l'état FINAL (valeurs envoyées + valeurs existantes) avant de modifier quoi que ce soit.
    balance = data.get("opening_balance", profile.opening_balance)
    balance_date = data.get("opening_balance_date", profile.opening_balance_date)
    if (balance is None) != (balance_date is None):
        raise AppError(422, BALANCE_PAIR)
    # Tolérance d'un jour : l'utilisateur est peut-être à l'est de l'UTC.
    if balance_date is not None and balance_date > utcnow().date() + timedelta(days=1):
        raise AppError(422, BALANCE_IN_FUTURE)

    if "debts_question_answered" in data:
        answered = data.pop("debts_question_answered")
        if answered is None:
            raise AppError(422, "Le champ « debts_question_answered » ne peut pas être vide.")
        if not answered:
            profile.debts_declared_at = None
        elif profile.debts_declared_at is None:
            profile.debts_declared_at = utcnow()

    if "income_sources" in data:
        sources = data.pop("income_sources") or []
        # Sans doublon, dans un ordre stable : la colonne est un simple texte séparé par des virgules.
        profile.income_sources = ",".join(dict.fromkeys(sources)) or None
    final_frequency = data.get("income_frequency", profile.income_frequency)
    final_payday = data.get("payday", profile.payday)
    if final_payday is not None and final_frequency not in (None, "MONTHLY"):
        raise AppError(422, PAYDAY_MONTHLY_ONLY)

    for key, value in data.items():
        setattr(profile, key, value)
    db.commit()
    return profile
