"""Classe de base de tous les modèles SQLAlchemy.

Alembic s'appuie sur Base.metadata pour générer les migrations.
Les modèles de chaque module devront être importés dans alembic/env.py.
"""
from sqlalchemy.orm import DeclarativeBase


class Base(DeclarativeBase):
    pass
