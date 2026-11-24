from fastapi import APIRouter, Depends, Request
from sqlalchemy.orm import Session

from app.core.email import EmailSender
from app.core.http import client_ip
from app.db.session import get_db
from app.modules.auth import service
from app.modules.auth.dependencies import get_current_user, get_email_sender
from app.modules.auth.schemas import (
    ForgotPasswordRequest,
    LoginRequest,
    MessageResponse,
    RefreshRequest,
    RegisterRequest,
    ResetPasswordRequest,
    TokenResponse,
    TwoFactorCode,
    TwoFactorSetup,
    TwoFactorStatus,
)
from app.modules.users.models import User
from app.modules.users.schemas import UserRead

router = APIRouter(prefix="/auth", tags=["auth"])


@router.post("/register", response_model=UserRead, status_code=201)
def register(payload: RegisterRequest, request: Request, db: Session = Depends(get_db)) -> User:
    return service.register(db, payload.email, payload.password, client_ip(request))


@router.post("/login", response_model=TokenResponse)
def login(payload: LoginRequest, request: Request, db: Session = Depends(get_db)) -> TokenResponse:
    return service.login(db, payload.email, payload.password, client_ip(request), payload.otp)


@router.post("/refresh", response_model=TokenResponse)
def refresh(payload: RefreshRequest, request: Request, db: Session = Depends(get_db)) -> TokenResponse:
    return service.refresh(db, payload.refresh_token, client_ip(request))


@router.post("/logout", response_model=MessageResponse)
def logout(payload: RefreshRequest, db: Session = Depends(get_db)) -> MessageResponse:
    service.logout(db, payload.refresh_token)
    return MessageResponse(message="Déconnexion effectuée.")


@router.post("/forgot-password", response_model=MessageResponse)
def forgot_password(
    payload: ForgotPasswordRequest,
    request: Request,
    db: Session = Depends(get_db),
    email_sender: EmailSender = Depends(get_email_sender),
) -> MessageResponse:
    service.forgot_password(db, payload.email, email_sender, client_ip(request))
    return MessageResponse(message=service.FORGOT_PASSWORD_MESSAGE)


@router.post("/reset-password", response_model=MessageResponse)
def reset_password(
    payload: ResetPasswordRequest,
    request: Request,
    db: Session = Depends(get_db),
    email_sender: EmailSender = Depends(get_email_sender),
) -> MessageResponse:
    service.reset_password(db, payload.email, payload.code, payload.new_password, client_ip(request), email_sender)
    return MessageResponse(message="Mot de passe mis à jour. Veuillez vous reconnecter.")


# ---------- Double authentification (étape 12) ----------
@router.get("/2fa", response_model=TwoFactorStatus)
def two_factor_status(user: User = Depends(get_current_user)) -> TwoFactorStatus:
    return service.two_factor_status(user)


@router.post("/2fa/setup", response_model=TwoFactorSetup)
def two_factor_setup(user: User = Depends(get_current_user), db: Session = Depends(get_db)) -> TwoFactorSetup:
    return service.two_factor_setup(db, user)


@router.post("/2fa/enable", response_model=TwoFactorStatus)
def two_factor_enable(
    payload: TwoFactorCode, request: Request, user: User = Depends(get_current_user), db: Session = Depends(get_db)
) -> TwoFactorStatus:
    return service.two_factor_enable(db, user, payload.code, client_ip(request))


@router.post("/2fa/disable", response_model=TwoFactorStatus)
def two_factor_disable(
    payload: TwoFactorCode, request: Request, user: User = Depends(get_current_user), db: Session = Depends(get_db)
) -> TwoFactorStatus:
    return service.two_factor_disable(db, user, payload.code, client_ip(request))
