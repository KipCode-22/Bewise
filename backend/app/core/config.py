"""Configuration centralisée de l'application.

Les valeurs viennent des variables d'environnement (ou d'un fichier .env en local).
On ne met JAMAIS de secret en dur dans le code.
"""
from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    app_name: str = "beWise API"
    app_version: str = "0.5.0"

    # Driver "psycopg" (v3) pour PostgreSQL. L'URL réelle est fournie par docker-compose.
    database_url: str = "postgresql+psycopg://bewise:bewise@localhost:5432/bewise_db"

    # Clé qui signe les jetons JWT. En production : valeur longue, aléatoire, secrète.
    secret_key: str = "dev-only-secret-key-change-me-in-production-0123456789"
    jwt_algorithm: str = "HS256"

    # Durées de vie des jetons.
    access_token_expire_minutes: int = 15
    refresh_token_expire_days: int = 30
    password_reset_expire_minutes: int = 30

    # Valeurs par défaut d'un nouveau profil.
    default_currency: str = "XAF"
    default_language: str = "fr"

    model_config = SettingsConfigDict(env_file=".env", extra="ignore")


settings = Settings()
