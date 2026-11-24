"""Point d'entrée de l'API."""
import logging

from fastapi import APIRouter, FastAPI

from app.core.config import settings
from app.core.email import describe_email_mode
from app.core.exceptions import register_exception_handlers
from app.modules.admin.categories_router import router as admin_categories_router
from app.modules.admin.router import router as admin_router
from app.modules.alerts.router import router as alerts_router
from app.modules.analysis.router import router as analysis_router
from app.modules.auth.router import router as auth_router
from app.modules.categories.router import router as categories_router
from app.modules.dashboard.router import router as dashboard_router
from app.modules.debts.router import router as debts_router
from app.modules.forecasts.router import router as forecasts_router
from app.modules.goals.router import router as goals_router
from app.modules.health.router import router as health_router
from app.modules.income.router import router as income_router
from app.modules.profiles.router import router as profiles_router
from app.modules.recurring.router import router as recurring_router
from app.modules.simulator.router import router as simulator_router
from app.modules.transactions.router import router as transactions_router
from app.modules.users.router import router as users_router


def create_app() -> FastAPI:
    app = FastAPI(title=settings.app_name, version=settings.app_version)
    logging.getLogger("app").warning(describe_email_mode(settings))
    register_exception_handlers(app)

    app.include_router(health_router)

    api_v1 = APIRouter(prefix="/api/v1")
    api_v1.include_router(auth_router)
    api_v1.include_router(users_router)
    api_v1.include_router(profiles_router)
    api_v1.include_router(categories_router)
    api_v1.include_router(transactions_router)
    api_v1.include_router(recurring_router)
    api_v1.include_router(dashboard_router)
    api_v1.include_router(goals_router)
    api_v1.include_router(debts_router)
    api_v1.include_router(alerts_router)
    api_v1.include_router(simulator_router)
    api_v1.include_router(forecasts_router)
    api_v1.include_router(analysis_router)
    api_v1.include_router(income_router)
    api_v1.include_router(admin_router)
    api_v1.include_router(admin_categories_router)
    app.include_router(api_v1)
    return app


app = create_app()
