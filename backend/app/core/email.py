"""Envoi d'emails. En développement, le message est simplement affiché dans les logs."""
import logging
from typing import Protocol

logger = logging.getLogger(__name__)


class EmailSender(Protocol):
    def send_password_reset(self, to_email: str, token: str) -> None: ...


class ConsoleEmailSender:
    """Remplaçable plus tard par un vrai fournisseur (SMTP, Brevo, etc.)."""

    def send_password_reset(self, to_email: str, token: str) -> None:
        logger.warning("[DEV] Réinitialisation du mot de passe pour %s | jeton : %s", to_email, token)
