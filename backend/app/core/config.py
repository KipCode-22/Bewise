"""Configuration centralisée de l'application.

Les valeurs viennent des variables d'environnement (ou d'un fichier .env en local).
On ne met JAMAIS de secret en dur dans le code.
"""
from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    app_name: str = "beWise API"
    app_version: str = "0.8.0"

    # Driver "psycopg" (v3) pour PostgreSQL. L'URL réelle est fournie par docker-compose.
    database_url: str = "postgresql+psycopg://bewise:bewise@localhost:5432/bewise_db"

    # Clé qui signe les jetons JWT. En production : valeur longue, aléatoire, secrète.
    secret_key: str = "dev-only-secret-key-change-me-in-production-0123456789"
    jwt_algorithm: str = "HS256"

    # Durées de vie des jetons.
    access_token_expire_minutes: int = 15
    refresh_token_expire_days: int = 30
    password_reset_expire_minutes: int = 30

    # Limitation des tentatives (étape 12) : au-delà, le serveur répond 429 « trop de tentatives ».
    login_max_failures_per_account: int = 5
    login_max_failures_per_ip: int = 20
    login_window_minutes: int = 15
    password_reset_max_per_hour: int = 3
    # Renouvellement de session : un ancien refresh token rejoué moins de N secondes après sa rotation est refusé
    # SANS couper toutes les sessions (nouvelle tentative réseau après un délai dépassé).
    refresh_reuse_grace_seconds: int = 30

    # Double authentification obligatoire pour les administrateurs (à activer en production : ADMIN_2FA_REQUIRED=true).
    admin_2fa_required: bool = False

    # Envoi d'emails (mot de passe oublié). Sans SMTP_HOST, les messages sont écrits dans les logs (développement).
    smtp_host: str | None = None
    smtp_port: int = 587
    smtp_user: str | None = None
    smtp_password: str | None = None
    smtp_from: str = "beWise <no-reply@bewise.local>"
    smtp_starttls: bool = True

    # Hébergement (étape 14, Vercel) :
    # - derrière le proxy de l'hébergeur, l'adresse du client est dans les en-têtes X-Real-IP / X-Forwarded-For.
    #   À n'activer QUE derrière un proxy de confiance qui écrase ces en-têtes (Vercel le fait), sinon un client
    #   pourrait inventer son adresse et contourner la limite par IP.
    trust_proxy_headers: bool = False
    # - « serverless » : une instance peut s'arrêter entre deux requêtes ; on n'y garde pas de connexions ouvertes
    #   (le pooler de Supabase s'en charge).
    db_serverless: bool = False

    # Valeurs par défaut d'un nouveau profil.
    default_currency: str = "XAF"
    default_language: str = "fr"

    model_config = SettingsConfigDict(env_file=".env", extra="ignore")


settings = Settings()
