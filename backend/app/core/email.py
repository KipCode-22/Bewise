"""Envoi d'emails.

- En développement (pas de SMTP_HOST) : le message est simplement affiché dans les logs.
- En production : un vrai serveur SMTP (celui de l'hébergeur, Brevo, Mailjet, Gmail...), configuré par variables
  d'environnement. Bibliothèque standard uniquement (smtplib, email).
"""
import logging
import smtplib
from email.message import EmailMessage
from typing import Protocol

from app.core.config import settings

logger = logging.getLogger(__name__)


class EmailSender(Protocol):
    def send_password_reset(self, to_email: str, code: str) -> None: ...


class ConsoleEmailSender:
    """Développement (pas de SMTP_HOST) : le code apparaît dans les logs du serveur (`docker compose logs api`)."""

    def send_password_reset(self, to_email: str, code: str) -> None:
        logger.warning(
            "[DEV] Aucun serveur SMTP configuré : code de réinitialisation pour %s = %s (valable %s min)",
            to_email,
            code,
            settings.password_reset_expire_minutes,
        )


def password_reset_message(sender: str, to_email: str, code: str) -> EmailMessage:
    """Message bilingue : on ne connaît pas forcément la langue de la personne qui a oublié son mot de passe."""
    message = EmailMessage()
    message["Subject"] = f"beWise : votre code {code} / your code {code}"
    message["From"] = sender
    message["To"] = to_email
    message.set_content(
        "Bonjour,\n\n"
        "Vous avez demandé à réinitialiser votre mot de passe beWise. Saisissez ce code dans l'application "
        f"(valable {settings.password_reset_expire_minutes} minutes) :\n\n"
        f"    {code}\n\n"
        "Si vous n'êtes pas à l'origine de cette demande, ignorez ce message : votre mot de passe ne change pas.\n\n"
        "---\n\n"
        "Hello,\n\n"
        "You asked to reset your beWise password. Enter this code in the app "
        f"(valid for {settings.password_reset_expire_minutes} minutes):\n\n"
        f"    {code}\n\n"
        "If you did not ask for this, ignore this message: your password stays the same.\n"
    )
    return message


class SmtpEmailSender:
    def __init__(self, config) -> None:
        self.config = config

    def send_password_reset(self, to_email: str, code: str) -> None:
        c = self.config
        message = password_reset_message(c.smtp_from, to_email, code)
        try:
            with smtplib.SMTP(c.smtp_host, c.smtp_port, timeout=10) as smtp:
                if c.smtp_starttls:
                    smtp.starttls()
                if c.smtp_user:
                    smtp.login(c.smtp_user, c.smtp_password or "")
                smtp.send_message(message)
        except (OSError, smtplib.SMTPException):
            # On ne fait pas échouer la requête : la réponse doit rester identique (on ne révèle rien), et l'erreur
            # est visible dans les logs pour l'exploitant.
            logger.exception("Échec de l'envoi de l'email de réinitialisation")
