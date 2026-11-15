from datetime import date
from decimal import Decimal
from typing import Annotated, Literal

from pydantic import BaseModel, ConfigDict, Field, StringConstraints

from app.modules.profiles.models import UserSituation


# Espaces de début/fin retirés ; 60 caractères au maximum. Une chaîne vide efface le nom (voir le service).
DisplayName = Annotated[str, StringConstraints(strip_whitespace=True, max_length=60)]


class ProfileRead(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    display_name: str | None
    situation: UserSituation | None
    currency: str
    language: str
    # Les montants sont renvoyés sous forme de texte ("150000.00") : pas d'erreur d'arrondi côté mobile.
    opening_balance: Decimal | None
    opening_balance_date: date | None
    next_income_date: date | None
    onboarding_completed: bool


class ProfileUpdate(BaseModel):
    """Mise à jour partielle : seuls les champs envoyés sont modifiés."""

    # extra="forbid" : tout champ inconnu (ex. "role") est refusé au lieu d'être ignoré.
    model_config = ConfigDict(extra="forbid")

    display_name: DisplayName | None = None
    situation: UserSituation | None = None
    currency: str | None = Field(default=None, pattern=r"^[A-Z]{3}$")
    language: Literal["fr", "en"] | None = None
    opening_balance: Decimal | None = Field(default=None, max_digits=16, decimal_places=2)
    opening_balance_date: date | None = None
    next_income_date: date | None = None
