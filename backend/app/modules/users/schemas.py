import uuid
from datetime import datetime

from pydantic import BaseModel, ConfigDict

from app.modules.users.models import UserRole


class UserRead(BaseModel):
    """Ce que l'API renvoie d'un utilisateur. Le hash du mot de passe n'y figure JAMAIS."""

    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    email: str
    role: UserRole
    is_active: bool
    created_at: datetime
