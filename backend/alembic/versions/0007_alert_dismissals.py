"""alert_dismissals

Revision ID: 0007
Revises: 0006
Create Date: 2026-11-19
"""
import sqlalchemy as sa
from alembic import op

revision = "0007"
down_revision = "0006"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.create_table(
        "alert_dismissals",
        sa.Column("id", sa.Uuid(), primary_key=True),
        sa.Column("user_id", sa.Uuid(), sa.ForeignKey("users.id", ondelete="CASCADE"), nullable=False),
        sa.Column("key", sa.String(120), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.UniqueConstraint("user_id", "key", name="uq_alert_dismissals_user_key"),
    )
    op.create_index("ix_alert_dismissals_user_id", "alert_dismissals", ["user_id"])


def downgrade() -> None:
    op.drop_table("alert_dismissals")
