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


DEFAULT_FROM = "beWise <no-reply@bewise.local>"


def smtp_password(config) -> str:
    """Gmail affiche le mot de passe d'application par groupes (« abcd efgh ijkl mnop ») : on retire les espaces."""
    password = config.smtp_password or ""
    return password.replace(" ", "") if "gmail" in (config.smtp_host or "").lower() else password


def sender_address(config) -> str:
    """Expéditeur : celui configuré, sinon le compte SMTP lui-même (Gmail refuse un autre expéditeur non vérifié)."""
    if config.smtp_from and config.smtp_from != DEFAULT_FROM:
        return config.smtp_from
    return f"beWise <{config.smtp_user}>" if config.smtp_user else DEFAULT_FROM


def deliver(config, message: EmailMessage) -> None:
    """Envoie vraiment (lève une exception en cas d'échec). Port 465 : SSL direct ; sinon STARTTLS (587)."""
    if config.smtp_port == 465:
        smtp = smtplib.SMTP_SSL(config.smtp_host, config.smtp_port, timeout=15)
    else:
        smtp = smtplib.SMTP(config.smtp_host, config.smtp_port, timeout=15)
    with smtp:
        if config.smtp_port != 465 and config.smtp_starttls:
            smtp.starttls()
        if config.smtp_user:
            smtp.login(config.smtp_user, smtp_password(config))
        smtp.send_message(message)


def smtp_ready(config) -> bool:
    """SMTP utilisable : un hôte, et un mot de passe si un compte est indiqué (sinon on resterait sans aucun email)."""
    return bool(config.smtp_host) and (not config.smtp_user or bool(config.smtp_password))


def describe_email_mode(config) -> str:
    """Une ligne affichée au démarrage du serveur : on voit tout de suite si les emails partent vraiment."""
    if not config.smtp_host:
        return "Emails : mode développement (aucun SMTP_HOST) - les codes sont écrits ici, dans les logs."
    if not smtp_ready(config):
        return "Emails : SMTP_PASSWORD est vide - mode développement, les codes sont écrits ici, dans les logs."
    account = config.smtp_user or "sans authentification"
    return f"Emails : envoi réel par {config.smtp_host}:{config.smtp_port} (compte {account}, expéditeur {sender_address(config)})."


class SmtpEmailSender:
    def __init__(self, config) -> None:
        self.config = config

    def send_password_reset(self, to_email: str, code: str) -> None:
        self._send(password_reset_message(sender_address(self.config), to_email, code))

    def send_password_changed(self, to_email: str) -> None:
        self._send(password_changed_message(sender_address(self.config), to_email))

    def _send(self, message: EmailMessage) -> None:
        try:
            deliver(self.config, message)
        except (OSError, smtplib.SMTPException):
            # On ne fait pas échouer la requête : la réponse doit rester identique (on ne révèle rien), et l'erreur
            # est visible dans les logs pour l'exploitant. Diagnostic : python -m app.scripts.test_email
            logger.exception("Échec de l'envoi de l'email (%s)", message["Subject"])
