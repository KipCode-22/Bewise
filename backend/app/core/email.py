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

    def send_password_changed(self, to_email: str) -> None: ...


class ConsoleEmailSender:
    """Développement (pas de SMTP_HOST) : le code apparaît dans les logs du serveur (`docker compose logs api`)."""

    def send_password_reset(self, to_email: str, code: str) -> None:
        logger.warning(
            "[DEV] Aucun serveur SMTP configuré : code de réinitialisation pour %s = %s (valable %s min)",
            to_email,
            code,
            settings.password_reset_expire_minutes,
        )

    def send_password_changed(self, to_email: str) -> None:
        logger.warning("[DEV] Aucun serveur SMTP configuré : email « mot de passe modifié » pour %s", to_email)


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


def password_changed_message(sender: str, to_email: str) -> EmailMessage:
    """Prévenir le titulaire du compte : si ce n'est pas lui, il peut réagir tout de suite."""
    message = EmailMessage()
    message["Subject"] = "beWise : votre mot de passe a été modifié / your password was changed"
    message["From"] = sender
    message["To"] = to_email
    message.set_content(
        "Bonjour,\n\n"
        "Le mot de passe de votre compte beWise vient d'être modifié. Vos autres appareils ont été déconnectés.\n\n"
        "Si c'est bien vous, vous n'avez rien à faire.\n"
        "Si ce n'est pas vous : dans l'application, touchez « Mot de passe oublié ? » sur l'écran de connexion pour "
        "recevoir un code et choisir un nouveau mot de passe.\n\n"
        "---\n\n"
        "Hello,\n\n"
        "The password of your beWise account has just been changed. Your other devices have been signed out.\n\n"
        "If it was you, there is nothing to do.\n"
        "If it was not you: in the app, tap \"Forgot password?\" on the sign-in screen to get a code and choose a "
        "new password.\n"
    )
    return message


class SmtpEmailSender:
    def __init__(self, config) -> None:
        self.config = config

    def send_password_reset(self, to_email: str, code: str) -> None:
        self._send(password_reset_message(self.config.smtp_from, to_email, code))

    def send_password_changed(self, to_email: str) -> None:
        self._send(password_changed_message(self.config.smtp_from, to_email))

    def _send(self, message: EmailMessage) -> None:
        c = self.config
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
            logger.exception("Échec de l'envoi de l'email (%s)", message["Subject"])
