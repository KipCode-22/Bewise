"""Vérifier l'envoi d'emails (Gmail ou autre) sans passer par l'application.

    docker compose exec api python -m app.scripts.test_email ton.adresse@gmail.com

Affiche la configuration lue (sans le mot de passe), envoie un email de test et, en cas d'échec, explique la cause
la plus probable et comment la corriger.
"""
import smtplib
import socket
import sys
from email.message import EmailMessage

from app.core.config import settings
from app.core.email import deliver, describe_email_mode, sender_address, smtp_password


def _hint(error: Exception) -> str:
    gmail = "gmail" in (settings.smtp_host or "").lower()
    if isinstance(error, smtplib.SMTPAuthenticationError):
        if gmail:
            return (
                "Gmail refuse l'identifiant ou le mot de passe. Il faut un MOT DE PASSE D'APPLICATION (16 lettres), pas "
                "le mot de passe habituel du compte Google :\n"
                "  1. https://myaccount.google.com/security : activez la « Validation en deux étapes » ;\n"
                "  2. https://myaccount.google.com/apppasswords : créez un mot de passe d'application nommé « beWise » ;\n"
                "  3. copiez-le dans SMTP_PASSWORD (.env), vérifiez que SMTP_USER est l'adresse Gmail complète ;\n"
                "  4. relancez : docker compose up -d"
            )
        return "Le serveur SMTP refuse l'identifiant ou le mot de passe (SMTP_USER / SMTP_PASSWORD)."
    if isinstance(error, smtplib.SMTPSenderRefused):
        return "Expéditeur refusé : mettez votre adresse Gmail dans SMTP_FROM, ou laissez SMTP_FROM vide."
    if isinstance(error, smtplib.SMTPNotSupportedError):
        return "Le serveur exige une connexion chiffrée : SMTP_PORT=587 avec SMTP_STARTTLS=true (ou SMTP_PORT=465)."
    if isinstance(error, (socket.timeout, TimeoutError, ConnectionRefusedError, socket.gaierror, OSError)):
        return (
            f"Impossible de joindre {settings.smtp_host}:{settings.smtp_port}. Vérifiez SMTP_HOST (smtp.gmail.com), "
            "SMTP_PORT (587), la connexion internet de la machine, et qu'aucun pare-feu/antivirus ne bloque le port 587."
        )
    return "Erreur inattendue : voir le message ci-dessus."


def main() -> int:
    if len(sys.argv) != 2 or "@" not in sys.argv[1]:
        print("Usage : python -m app.scripts.test_email destinataire@exemple.com")
        return 2
    to = sys.argv[1]
    print(describe_email_mode(settings))
    if not settings.smtp_host:
        print(
            "\nSMTP_HOST est vide : le serveur ne lit pas votre configuration. Vérifiez que les lignes SMTP_* sont dans "
            "le fichier .env À LA RACINE du projet (à côté de docker-compose.yml), puis relancez : docker compose up -d"
        )
        return 1
    if settings.smtp_user and not settings.smtp_password:
        print("\nSMTP_PASSWORD est vide : collez le mot de passe d'application Gmail dans .env, puis docker compose up -d")
        return 1
    print(f"Mot de passe : {'renseigné (' + str(len(smtp_password(settings))) + ' caractères)' if settings.smtp_password else 'VIDE'}")

    message = EmailMessage()
    message["Subject"] = "beWise : email de test / test email"
    message["From"] = sender_address(settings)
    message["To"] = to
    message.set_content("Si vous lisez ce message, l'envoi d'emails de beWise fonctionne.\n\nbeWise email sending works.\n")
    try:
        deliver(settings, message)
    except Exception as error:  # noqa: BLE001 - on veut expliquer toute erreur à l'utilisateur
        print(f"\nÉCHEC : {type(error).__name__}: {error}\n\n{_hint(error)}")
        return 1
    print(f"\nEmail de test envoyé à {to}. Regardez aussi dans « Spam » / « Courrier indésirable ».")
    return 0


if __name__ == "__main__":
    sys.exit(main())
