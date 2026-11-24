import uuid
from datetime import date, datetime
from typing import Annotated

from pydantic import BaseModel, ConfigDict, StringConstraints

from app.modules.users.models import UserRole


class UserStatusUpdate(BaseModel):
    is_active: bool


class AdminUserRead(BaseModel):
    """Ce que l'administrateur voit d'un compte : AUCUNE donnée financière (cahier §7.3)."""

    id: uuid.UUID
    email: str
    role: UserRole
    is_active: bool
    created_at: datetime
    last_login_at: datetime | None
    last_seen_at: datetime | None = None  # dernière activité dans l'application


class SignupsMonth(BaseModel):
    month: str  # "2026-11"
    count: int


class SecurityCounts(BaseModel):
    login_failed: int
    login_blocked: int  # tentatives bloquées (trop d'échecs)
    password_resets: int  # demandes de code « mot de passe oublié »
    password_changed: int  # changements et réinitialisations réussis


class SituationCount(BaseModel):
    situation: str  # STUDENT, EMPLOYEE... ou NONE (configuration pas terminée)
    count: int


class AdminStats(BaseModel):
    """Statistiques AGRÉGÉES (cahier §7.2, §7.3) : des nombres de comptes et d'enregistrements, jamais de montants."""

    users_total: int
    users_active: int
    users_suspended: int
    admins: int
    new_users_30d: int
    active_users_30d: int  # comptes connectés au moins une fois en 30 jours
    onboarding_completed: int
    transactions_total: int
    transactions_30d: int
    goals_active: int
    debts_open: int
    recurring_active: int
    signups_by_month: list[SignupsMonth]
    # Activité (dernière requête dans l'application)
    online_now: int  # actifs dans les 5 dernières minutes
    active_24h: int
    active_7d: int
    active_sessions: int  # appareils connectés (sessions non expirées, non révoquées)
    # Sécurité
    two_factor_enabled: int
    security_24h: SecurityCounts
    situations: list[SituationCount]


class SupportAccessRequest(BaseModel):
    """Accès exceptionnel aux informations d'un compte : il doit être justifié (cahier §7.3)."""

    model_config = ConfigDict(extra="forbid")

    reason: Annotated[str, StringConstraints(strip_whitespace=True, min_length=10, max_length=255)]


class SupportCounts(BaseModel):
    transactions: int
    goals: int
    debts: int
    recurring_charges: int


class SupportInfo(BaseModel):
    """Informations de support : l'état du compte et des NOMBRES d'enregistrements, jamais leurs montants."""

    user: AdminUserRead
    situation: str | None
    language: str | None
    currency: str | None
    onboarding_completed: bool
    debts_question_answered: bool
    counts: SupportCounts
    first_activity: date | None
    last_activity: date | None


class AuditLogRead(BaseModel):
    id: uuid.UUID
    action: str
    actor_email: str | None
    target_email: str | None
    details: dict | None
    ip_address: str | None
    created_at: datetime


class SettingRead(BaseModel):
    key: str
    kind: str  # int | bool | currency | language
    value: object
    default: object
    minimum: int | None
    maximum: int | None


class SettingsUpdate(BaseModel):
    """{clé: nouvelle valeur} ; chaque valeur est validée selon son type et ses bornes."""

    model_config = ConfigDict(extra="forbid")

    values: dict[str, object]
