"""Envoi d'emails.

- En développement (pas de SMTP_HOST) : le message est simplement affiché dans les logs.
- En production : un vrai serveur SMTP (celui de l'hébergeur, Brevo, Mailjet, Gmail...), configuré par variables
  d'environnement. Bibliothèque standard uniquement (smtplib, email).
"""
import logging
import smtplib
from email.message import EmailMessage
from typing import Protocol

logger = logging.getLogger(__name__)


class EmailSender(Protocol):
    def send_password_reset(self, to_email: str, token: str) -> None: ...


class ConsoleEmailSender:
    """Développement : le jeton apparaît dans les logs du serveur."""

    def send_password_reset(self, to_email: str, token: str) -> None:
        logger.warning("[DEV] Réinitialisation du mot de passe pour %s | jeton : %s", to_email, token)


def password_reset_message(sender: str, to_email: str, token: str) -> EmailMessage:
    """Message bilingue : on ne connaît pas forcément la langue de la personne qui a oublié son mot de passe."""
    message = EmailMessage()
    message["Subject"] = "beWise : réinitialisation du mot de passe / password reset"
    message["From"] = sender
    message["To"] = to_email
    message.set_content(
        "Bonjour,\n\n"
        "Vous avez demandé à réinitialiser votre mot de passe beWise. Dans l'application, ouvrez "
        "« Mot de passe oublié », puis « J'ai déjà un code », et saisissez ce code (valable 30 minutes) :\n\n"
        f"    {token}\n\n"
        "Si vous n'êtes pas à l'origine de cette demande, ignorez ce message : votre mot de passe ne change pas.\n\n"
        "---\n\n"
        "Hello,\n\n"
        "You asked to reset your beWise password. In the app, open \"Forgot password\", then \"I already have a code\", "
        "and enter this code (valid for 30 minutes):\n\n"
        f"    {token}\n\n"
        "If you did not ask for this, ignore this message: your password stays the same.\n"
    )
    return message


class SmtpEmailSender:
    def __init__(self, config) -> None:
        self.config = config

    def send_password_reset(self, to_email: str, token: str) -> None:
        c = self.config
        message = password_reset_message(c.smtp_from, to_email, token)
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
