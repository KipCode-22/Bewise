"""Administration (cahier §7). L'administrateur gère des COMPTES, jamais des finances (cahier §7.3)."""
import uuid
from datetime import datetime, timedelta

from sqlalchemy import Select, func, select
from sqlalchemy.orm import Session, aliased

from app.core.clock import utcnow
from app.core.exceptions import AppError
from app.modules.admin import settings as admin_settings
from app.modules.admin.schemas import (
    AdminStats,
    AdminUserRead,
    AuditLogRead,
    SecurityCounts,
    SettingRead,
    SignupsMonth,
    SituationCount,
    SupportCounts,
    SupportInfo,
)
from app.modules.audit import service as audit
from app.modules.audit.models import AuditLog
from app.modules.auth import repository as auth_repo
from app.modules.auth.models import RefreshToken
from app.modules.debts.models import Debt
from app.modules.goals.models import GoalStatus, SavingsGoal
from app.modules.profiles.models import UserProfile
from app.modules.recurring.models import RecurringCharge
from app.modules.transactions.models import Transaction
from app.modules.users import repository as users_repo
from app.modules.users.models import User, UserRole


def set_user_status(db: Session, actor: User, user_id: uuid.UUID, is_active: bool, ip: str | None) -> User:
    if actor.id == user_id:
        raise AppError(400, "Vous ne pouvez pas modifier le statut de votre propre compte.")

    target = users_repo.get_by_id(db, user_id)
    if target is None:
        raise AppError(404, "Utilisateur introuvable.")

    if target.is_active != is_active:
        target.is_active = is_active
        if not is_active:
            auth_repo.revoke_all_refresh_tokens(db, target.id)  # coupe ses sessions ouvertes
        audit.record(
            db,
            audit.ADMIN_USER_STATUS_CHANGED,
            actor_id=actor.id,
            target_user_id=target.id,
            details={"is_active": is_active},
            ip=ip,
        )
    db.commit()
    return target


# ---------------------------------------------------------------------------------------------------------
# Étape 11 : vue globale, recherche, accès exceptionnel, journal, paramètres (cahier §7)
# ---------------------------------------------------------------------------------------------------------
INVALID_SETTING = "Paramètre inconnu ou valeur invalide : {key}."


def _count(db: Session, stmt: Select) -> int:
    return int(db.scalar(stmt) or 0)


def _last_logins(db: Session, user_ids: list[uuid.UUID]) -> dict[uuid.UUID, datetime]:
    if not user_ids:
        return {}
    rows = db.execute(
        select(AuditLog.target_user_id, func.max(AuditLog.created_at))
        .where(AuditLog.action == audit.LOGIN_SUCCESS, AuditLog.target_user_id.in_(user_ids))
        .group_by(AuditLog.target_user_id)
    ).all()
    return {uid: when for uid, when in rows}


def _admin_user(user: User, last_login: datetime | None) -> AdminUserRead:
    return AdminUserRead(
        id=user.id,
        email=user.email,
        role=user.role,
        is_active=user.is_active,
        created_at=user.created_at,
        last_login_at=last_login,
        last_seen_at=user.last_seen_at,
    )


def search_users(
    db: Session, q: str | None, active: bool | None, role: UserRole | None, limit: int, offset: int
) -> list[AdminUserRead]:
    stmt = select(User)
    if q:
        stmt = stmt.where(User.email.ilike(f"%{q.strip()}%"))
    if active is not None:
        stmt = stmt.where(User.is_active.is_(active))
    if role is not None:
        stmt = stmt.where(User.role == role)
    users = list(db.scalars(stmt.order_by(User.created_at.desc()).limit(limit).offset(offset)).all())
    logins = _last_logins(db, [u.id for u in users])
    return [_admin_user(u, logins.get(u.id)) for u in users]


def stats(db: Session) -> AdminStats:
    now = utcnow()
    since = now - timedelta(days=30)
    today = now.date()
    months = []
    year, month = today.year, today.month
    for _ in range(6):
        start = datetime(year, month, 1, tzinfo=now.tzinfo)
        end = datetime(year + (month == 12), month % 12 + 1, 1, tzinfo=now.tzinfo)
        months.append(
            SignupsMonth(
                month=f"{year:04d}-{month:02d}",
                count=_count(db, select(func.count(User.id)).where(User.created_at >= start, User.created_at < end)),
            )
        )
        year, month = (year - 1, 12) if month == 1 else (year, month - 1)
    months.reverse()

    return AdminStats(
        users_total=_count(db, select(func.count(User.id))),
        users_active=_count(db, select(func.count(User.id)).where(User.is_active.is_(True))),
        users_suspended=_count(db, select(func.count(User.id)).where(User.is_active.is_(False))),
        admins=_count(db, select(func.count(User.id)).where(User.role == UserRole.ADMIN)),
        new_users_30d=_count(db, select(func.count(User.id)).where(User.created_at >= since)),
        active_users_30d=_count(
            db,
            select(func.count(func.distinct(AuditLog.target_user_id))).where(
                AuditLog.action == audit.LOGIN_SUCCESS, AuditLog.created_at >= since
            ),
        ),
        onboarding_completed=_count(
            db,
            select(func.count(UserProfile.user_id)).where(
                UserProfile.situation.is_not(None),
                UserProfile.opening_balance.is_not(None),
                UserProfile.opening_balance_date.is_not(None),
            ),
        ),
        transactions_total=_count(db, select(func.count(Transaction.id)).where(Transaction.deleted_at.is_(None))),
        transactions_30d=_count(
            db,
            select(func.count(Transaction.id)).where(Transaction.deleted_at.is_(None), Transaction.created_at >= since),
        ),
        goals_active=_count(
            db,
            select(func.count(SavingsGoal.id)).where(
                SavingsGoal.deleted_at.is_(None), SavingsGoal.status == GoalStatus.ACTIVE
            ),
        ),
        debts_open=_count(db, select(func.count(Debt.id)).where(Debt.deleted_at.is_(None))),
        recurring_active=_count(
            db,
            select(func.count(RecurringCharge.id)).where(
                RecurringCharge.deleted_at.is_(None), RecurringCharge.is_active.is_(True)
            ),
        ),
        signups_by_month=months,
        online_now=_count(db, select(func.count(User.id)).where(User.last_seen_at >= now - ONLINE_WINDOW)),
        active_24h=_count(db, select(func.count(User.id)).where(User.last_seen_at >= now - timedelta(hours=24))),
        active_7d=_count(db, select(func.count(User.id)).where(User.last_seen_at >= now - timedelta(days=7))),
        active_sessions=_count(
            db,
            select(func.count(RefreshToken.id)).where(RefreshToken.revoked_at.is_(None), RefreshToken.expires_at > now),
        ),
        two_factor_enabled=_count(db, select(func.count(User.id)).where(User.totp_enabled.is_(True))),
        security_24h=SecurityCounts(
            login_failed=_actions_since(db, audit.LOGIN_FAILED, now - timedelta(hours=24)),
            login_blocked=_actions_since(db, audit.LOGIN_RATE_LIMITED, now - timedelta(hours=24)),
            password_resets=_actions_since(db, audit.PASSWORD_RESET_REQUESTED, now - timedelta(hours=24)),
            password_changed=_actions_since(db, audit.PASSWORD_RESET_COMPLETED, now - timedelta(hours=24))
            + _actions_since(db, audit.PASSWORD_CHANGED, now - timedelta(hours=24)),
        ),
        situations=_situations(db),
    )


ONLINE_WINDOW = timedelta(minutes=5)


def _actions_since(db: Session, action: str, since: datetime) -> int:
    return _count(db, select(func.count(AuditLog.id)).where(AuditLog.action == action, AuditLog.created_at >= since))


def _situations(db: Session) -> list[SituationCount]:
    """Répartition des comptes par situation (un compte sans profil terminé compte dans NONE)."""
    rows = db.execute(
        select(UserProfile.situation, func.count(User.id))
        .select_from(User)
        .outerjoin(UserProfile, UserProfile.user_id == User.id)
        .group_by(UserProfile.situation)
    ).all()
    counts = [SituationCount(situation=s.value if s else "NONE", count=int(c)) for s, c in rows]
    return sorted(counts, key=lambda item: -item.count)


def support_access(db: Session, actor: User, user_id: uuid.UUID, reason: str, ip: str | None) -> SupportInfo:
    """Accès exceptionnel (cahier §7.3) : justifié par un motif, enregistré dans le journal AVANT de répondre, et limité
    à des informations de support (état du compte, nombres d'enregistrements). Aucun montant n'est jamais renvoyé."""
    target = users_repo.get_by_id(db, user_id)
    if target is None:
        raise AppError(404, "Utilisateur introuvable.")
    audit.record(
        db, audit.ADMIN_SUPPORT_ACCESS, actor_id=actor.id, target_user_id=target.id, details={"reason": reason}, ip=ip
    )
    db.commit()

    profile = db.get(UserProfile, target.id)
    tx_dates = db.execute(
        select(func.min(Transaction.occurred_on), func.max(Transaction.occurred_on)).where(
            Transaction.user_id == target.id, Transaction.deleted_at.is_(None)
        )
    ).one()
    return SupportInfo(
        user=_admin_user(target, _last_logins(db, [target.id]).get(target.id)),
        situation=profile.situation.value if profile and profile.situation else None,
        language=profile.language if profile else None,
        currency=profile.currency if profile else None,
        onboarding_completed=bool(profile and profile.onboarding_completed),
        debts_question_answered=bool(profile and profile.debts_question_answered),
        counts=SupportCounts(
            transactions=_count(
                db,
                select(func.count(Transaction.id)).where(
                    Transaction.user_id == target.id, Transaction.deleted_at.is_(None)
                ),
            ),
            goals=_count(
                db,
                select(func.count(SavingsGoal.id)).where(
                    SavingsGoal.user_id == target.id, SavingsGoal.deleted_at.is_(None)
                ),
            ),
            debts=_count(db, select(func.count(Debt.id)).where(Debt.user_id == target.id, Debt.deleted_at.is_(None))),
            recurring_charges=_count(
                db,
                select(func.count(RecurringCharge.id)).where(
                    RecurringCharge.user_id == target.id, RecurringCharge.deleted_at.is_(None)
                ),
            ),
        ),
        first_activity=tx_dates[0],
        last_activity=tx_dates[1],
    )


def audit_logs(db: Session, action: str | None, limit: int, offset: int) -> list[AuditLogRead]:
    actor = aliased(User)
    target = aliased(User)
    stmt = (
        select(AuditLog, actor.email, target.email)
        .outerjoin(actor, AuditLog.actor_id == actor.id)
        .outerjoin(target, AuditLog.target_user_id == target.id)
        .order_by(AuditLog.created_at.desc())
        .limit(limit)
        .offset(offset)
    )
    if action:
        stmt = stmt.where(AuditLog.action == action)
    return [
        AuditLogRead(
            id=log.id,
            action=log.action,
            actor_email=actor_email,
            target_email=target_email,
            details=log.details,
            ip_address=log.ip_address,
            created_at=log.created_at,
        )
        for log, actor_email, target_email in db.execute(stmt).all()
    ]


def list_settings(db: Session) -> list[SettingRead]:
    values = admin_settings.get_all(db)
    return [
        SettingRead(key=d.key, kind=d.kind, value=values[d.key], default=d.default, minimum=d.minimum, maximum=d.maximum)
        for d in admin_settings.DEFINITIONS.values()
    ]


def update_settings(db: Session, actor: User, values: dict[str, object], ip: str | None) -> list[SettingRead]:
    """Valide TOUTES les valeurs avant d'en écrire une seule ; l'ancienne et la nouvelle valeur sont journalisées."""
    parsed = {}
    for key, raw in values.items():
        definition = admin_settings.DEFINITIONS.get(key)
        if definition is None:
            raise AppError(422, INVALID_SETTING.format(key=key))
        try:
            parsed[key] = admin_settings.parse(definition, raw)
        except (ValueError, TypeError):
            raise AppError(422, INVALID_SETTING.format(key=key)) from None
    before = admin_settings.get_all(db)
    changes = {key: {"from": before[key], "to": value} for key, value in parsed.items() if before[key] != value}
    for key, value in parsed.items():
        admin_settings.put(db, key, value, actor.id)
    if changes:
        audit.record(db, audit.ADMIN_SETTINGS_UPDATED, actor_id=actor.id, details=changes, ip=ip)
    db.commit()
    return list_settings(db)

