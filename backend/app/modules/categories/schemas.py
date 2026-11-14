import uuid
from typing import Annotated

from pydantic import BaseModel, ConfigDict, Field, StringConstraints

from app.modules.categories.models import CategoryType

# Supprime les espaces en début/fin, puis exige 1 à 60 caractères.
CategoryName = Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=60)]


class CategoryRead(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    code: str | None
    name: str
    type: CategoryType
    is_active: bool
    sort_order: int
    is_common: bool


class CategoryCreate(BaseModel):
    model_config = ConfigDict(extra="forbid")

    name: CategoryName
    type: CategoryType


class CategoryUpdate(BaseModel):
    """Le type d'une catégorie n'est pas modifiable (extra="forbid" refuse le champ "type")."""

    model_config = ConfigDict(extra="forbid")

    name: CategoryName | None = None
    is_active: bool | None = None
    sort_order: int | None = Field(default=None, ge=0, le=10000)
