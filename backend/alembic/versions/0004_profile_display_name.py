"""user_profiles.display_name (nom d'affichage facultatif)

Revision ID: 0004
Revises: 0003
Create Date: 2026-11-15
"""
import sqlalchemy as sa
from alembic import op

revision = "0004"
down_revision = "0003"
branch_labels = None
depends_on = None


def upgrade() -> None:
    # Colonne facultative : les profils existants restent valides (nom absent).
    op.add_column("user_profiles", sa.Column("display_name", sa.String(60), nullable=True))


def downgrade() -> None:
    op.drop_column("user_profiles", "display_name")
