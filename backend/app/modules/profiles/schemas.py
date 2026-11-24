from datetime import date
from decimal import Decimal
from typing import Annotated, Literal

from pydantic import BaseModel, ConfigDict, Field, StringConstraints, field_validator

from app.modules.profiles.models import UserSituation

IncomeFrequency = Literal["MONTHLY", "WEEKLY", "DAILY", "IRREGULAR", "NONE"]
IncomeSource = Literal["SALARY", "SCHOLARSHIP", "FAMILY_SUPPORT", "BUSINESS", "SIDE_ACTIVITY", "OTHER"]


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
    # La question « Avez-vous des emprunts en cours ? » a-t-elle reçu une réponse ? Elle ne fait PAS partie de
    # onboarding_completed : un compte existant n'est pas renvoyé à l'onboarding, la question est posée à part.
    debts_question_answered: bool
    # Revenus (cahier §3.2) : facultatifs, ils affinent le budget et l'analyse des revenus irréguliers.
    income_frequency: IncomeFrequency | None = None
    usual_income: Decimal | None = None
    payday: int | None = None
    income_sources: list[IncomeSource] = []

    @field_validator("income_sources", mode="before")
    @classmethod
    def _split_sources(cls, value: object) -> object:
        # En base, les sources sont un texte « SALARY,OTHER » ; l'API renvoie une liste.
        if value is None:
            return []
        if isinstance(value, str):
            return [s for s in value.split(",") if s]
        return value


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
    # true : la question a reçu une réponse (« non », ou dettes saisies). false : la poser de nouveau.
    debts_question_answered: bool | None = None
    income_frequency: IncomeFrequency | None = None
    usual_income: Decimal | None = Field(default=None, ge=0, max_digits=16, decimal_places=2)
    payday: int | None = Field(default=None, ge=1, le=31)
    income_sources: list[IncomeSource] | None = Field(default=None, max_length=6)
