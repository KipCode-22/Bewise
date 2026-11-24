"""Écriture dans le journal d'audit.

record() n'appelle PAS commit : l'écriture du journal et l'action auditée sont validées
ensemble dans la même transaction (les deux réussissent, ou aucune des deux).
"""
import uuid

from sqlalchemy.orm import Session

from app.modules.audit.models import AuditLog

USER_REGISTERED = "USER_REGISTERED"
LOGIN_SUCCESS = "LOGIN_SUCCESS"
LOGIN_FAILED = "LOGIN_FAILED"
LOGIN_BLOCKED = "LOGIN_BLOCKED"
REFRESH_REUSE_DETECTED = "REFRESH_REUSE_DETECTED"
PASSWORD_RESET_REQUESTED = "PASSWORD_RESET_REQUESTED"
PASSWORD_RESET_COMPLETED = "PASSWORD_RESET_COMPLETED"
ADMIN_USER_STATUS_CHANGED = "ADMIN_USER_STATUS_CHANGED"
ADMIN_ACCOUNT_CREATED = "ADMIN_ACCOUNT_CREATED"
ADMIN_CATEGORY_CREATED = "ADMIN_CATEGORY_CREATED"
ADMIN_CATEGORY_UPDATED = "ADMIN_CATEGORY_UPDATED"
ADMIN_SUPPORT_ACCESS = "ADMIN_SUPPORT_ACCESS"  # accès exceptionnel aux informations d'un compte (cahier §7.3)
ADMIN_SETTINGS_UPDATED = "ADMIN_SETTINGS_UPDATED"
# Étape 12 : renforcement
LOGIN_RATE_LIMITED = "LOGIN_RATE_LIMITED"
REFRESH_REUSE_GRACE = "REFRESH_REUSE_GRACE"  # rejeu juste après une rotation : refusé, sans couper les sessions
PASSWORD_RESET_THROTTLED = "PASSWORD_RESET_THROTTLED"
PASSWORD_RESET_FAILED = "PASSWORD_RESET_FAILED"
PASSWORD_CHANGED = "PASSWORD_CHANGED"  # changé par l'utilisateur connecté
PASSWORD_CHANGE_FAILED = "PASSWORD_CHANGE_FAILED"  # mot de passe actuel incorrect  # mauvais code de réinitialisation
TWO_FACTOR_ENABLED = "TWO_FACTOR_ENABLED"
TWO_FACTOR_DISABLED = "TWO_FACTOR_DISABLED"


def record(
    db: Session,
    action: str,
    *,
    actor_id: uuid.UUID | None = None,
    target_user_id: uuid.UUID | None = None,
    details: dict | None = None,
    ip: str | None = None,
) -> None:
    db.add(
        AuditLog(
            action=action,
            actor_id=actor_id,
            target_user_id=target_user_id,
            details=details,
            ip_address=ip,
        )
    )
