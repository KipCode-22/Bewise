"""Importe tous les modèles : Alembic et les tests en ont besoin pour connaître toutes les tables."""
from app.modules.admin.settings import AppSetting  # noqa: F401
from app.modules.alerts.models import AlertDismissal  # noqa: F401
from app.modules.audit.models import AuditLog  # noqa: F401
from app.modules.auth.models import PasswordResetToken, RefreshToken  # noqa: F401
from app.modules.categories.models import Category  # noqa: F401
from app.modules.debts.models import Debt, DebtInstallment, DebtPayment  # noqa: F401
from app.modules.goals.models import GoalContribution, SavingsGoal  # noqa: F401
from app.modules.profiles.models import UserProfile  # noqa: F401
from app.modules.recurring.models import RecurringCharge  # noqa: F401
from app.modules.transactions.models import Transaction  # noqa: F401
from app.modules.users.models import User  # noqa: F401
