"""Routes réservées au rôle ADMIN. Elles donnent accès aux comptes et à des statistiques agrégées, jamais aux finances
des utilisateurs (cahier §7.3)."""
import uuid

from fastapi import APIRouter, Depends, Query, Request
from sqlalchemy.orm import Session

from app.core.http import client_ip
from app.db.session import get_db
from app.modules.admin import service
from app.modules.admin.schemas import (
    AdminStats,
    AdminUserRead,
    AuditLogRead,
    SettingRead,
    SettingsUpdate,
    SupportAccessRequest,
    SupportInfo,
    UserStatusUpdate,
)
from app.modules.auth.dependencies import require_admin
from app.modules.users.models import User, UserRole
from app.modules.users.schemas import UserRead

# dependencies=[...] applique la vérification du rôle à TOUTES les routes de ce router.
router = APIRouter(prefix="/admin", tags=["admin"], dependencies=[Depends(require_admin)])


@router.get("/stats", response_model=AdminStats)
def read_stats(db: Session = Depends(get_db)) -> AdminStats:
    return service.stats(db)


@router.get("/users", response_model=list[AdminUserRead])
def list_users(
    q: str | None = Query(default=None, max_length=100),  # recherche dans l'email
    active: bool | None = None,
    role: UserRole | None = None,
    limit: int = Query(50, ge=1, le=100),
    offset: int = Query(0, ge=0),
    db: Session = Depends(get_db),
) -> list[AdminUserRead]:
    return service.search_users(db, q, active, role, limit, offset)


@router.patch("/users/{user_id}/status", response_model=UserRead)
def update_user_status(
    user_id: uuid.UUID,
    payload: UserStatusUpdate,
    request: Request,
    db: Session = Depends(get_db),
    admin: User = Depends(require_admin),
) -> User:
    return service.set_user_status(db, admin, user_id, payload.is_active, client_ip(request))


@router.post("/users/{user_id}/support-access", response_model=SupportInfo)
def support_access(
    user_id: uuid.UUID,
    payload: SupportAccessRequest,
    request: Request,
    db: Session = Depends(get_db),
    admin: User = Depends(require_admin),
) -> SupportInfo:
    return service.support_access(db, admin, user_id, payload.reason, client_ip(request))


@router.get("/audit-logs", response_model=list[AuditLogRead])
def list_audit_logs(
    action: str | None = Query(default=None, max_length=64),
    limit: int = Query(50, ge=1, le=200),
    offset: int = Query(0, ge=0),
    db: Session = Depends(get_db),
) -> list[AuditLogRead]:
    return service.audit_logs(db, action, limit, offset)


@router.get("/settings", response_model=list[SettingRead])
def read_settings(db: Session = Depends(get_db)) -> list[SettingRead]:
    return service.list_settings(db)


@router.patch("/settings", response_model=list[SettingRead])
def update_settings(
    payload: SettingsUpdate,
    request: Request,
    db: Session = Depends(get_db),
    admin: User = Depends(require_admin),
) -> list[SettingRead]:
    return service.update_settings(db, admin, payload.values, client_ip(request))
