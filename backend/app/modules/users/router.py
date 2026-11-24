from fastapi import APIRouter, Depends, Request
from sqlalchemy.orm import Session

from app.core.email import EmailSender
from app.core.http import client_ip
from app.db.session import get_db
from app.modules.auth import service as auth_service
from app.modules.auth.dependencies import get_current_user, get_email_sender
from app.modules.auth.schemas import ChangePasswordRequest, MessageResponse, TokenResponse
from app.modules.users.models import User
from app.modules.users.schemas import UserRead

router = APIRouter(prefix="/users", tags=["users"])


@router.get("/me", response_model=UserRead)
def read_me(current_user: User = Depends(get_current_user)) -> User:
    return current_user


@router.post("/me/password", response_model=TokenResponse)
def change_password(
    payload: ChangePasswordRequest,
    request: Request,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
    email_sender: EmailSender = Depends(get_email_sender),
) -> TokenResponse:
    """Changer son mot de passe. Renvoie de nouveaux jetons : ce téléphone reste connecté, les autres sont déconnectés."""
    return auth_service.change_password(
        db,
        current_user,
        payload.new_password,
        client_ip(request),
        email_sender,
        current_password=payload.current_password,
        code=payload.code,
    )


@router.post("/me/password/code", response_model=MessageResponse)
def send_password_code(
    request: Request,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
    email_sender: EmailSender = Depends(get_email_sender),
) -> MessageResponse:
    """Mot de passe actuel oublié : un code à 6 chiffres est envoyé à l'adresse du compte."""
    auth_service.request_password_code(db, current_user, email_sender, client_ip(request))
    return MessageResponse(message="Un code a été envoyé à votre adresse email.")
