"""user_profiles : questions de revenus (fréquence, montant habituel, jour de paie, sources)

Revision ID: 0009
Revises: 0008
Create Date: 2026-11-24
"""
import sqlalchemy as sa
from alembic import op

revision = "0009"
down_revision = "0008"
branch_labels = None
depends_on = None


def upgrade() -> None:
    # Colonnes facultatives : les profils existants restent valides (questions pas encore posées).
    op.add_column("user_profiles", sa.Column("income_frequency", sa.String(12), nullable=True))
    op.add_column("user_profiles", sa.Column("usual_income", sa.Numeric(18, 2), nullable=True))
    op.add_column("user_profiles", sa.Column("payday", sa.Integer(), nullable=True))
    op.add_column("user_profiles", sa.Column("income_sources", sa.String(120), nullable=True))


def downgrade() -> None:
    op.drop_column("user_profiles", "income_sources")
    op.drop_column("user_profiles", "payday")
    op.drop_column("user_profiles", "usual_income")
    op.drop_column("user_profiles", "income_frequency")
