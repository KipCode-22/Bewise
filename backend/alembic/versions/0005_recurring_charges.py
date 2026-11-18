"""recurring_charges + lien transactions.recurring_charge_id

Revision ID: 0005
Revises: 0004
Create Date: 2026-11-15
"""
import sqlalchemy as sa
from alembic import op

revision = "0005"
down_revision = "0004"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.create_table(
        "recurring_charges",
        sa.Column("id", sa.Uuid(), primary_key=True),
        sa.Column("user_id", sa.Uuid(), sa.ForeignKey("users.id", ondelete="CASCADE"), nullable=False),
        sa.Column("name", sa.String(60), nullable=False),
        sa.Column("amount", sa.Numeric(18, 2), nullable=False),
        sa.Column("frequency", sa.String(12), nullable=False),
        sa.Column("next_due_date", sa.Date(), nullable=False),
        sa.Column("anchor_day", sa.Integer(), nullable=False),
        sa.Column("category_id", sa.Uuid(), sa.ForeignKey("categories.id", ondelete="SET NULL"), nullable=True),
        sa.Column("description", sa.String(255), nullable=True),
        sa.Column("is_active", sa.Boolean(), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("deleted_at", sa.DateTime(timezone=True), nullable=True),
        sa.CheckConstraint("amount > 0", name="ck_recurring_charges_amount_positive"),
    )
    op.create_index("ix_recurring_charges_user_due", "recurring_charges", ["user_id", "next_due_date"])

    # Les dépenses créées en payant une charge gardent un lien vers elle.
    op.add_column("transactions", sa.Column("recurring_charge_id", sa.Uuid(), nullable=True))
    op.create_foreign_key(
        "fk_transactions_recurring_charge",
        "transactions",
        "recurring_charges",
        ["recurring_charge_id"],
        ["id"],
        ondelete="SET NULL",
    )
    op.create_index("ix_transactions_recurring_charge_id", "transactions", ["recurring_charge_id"])


def downgrade() -> None:
    op.drop_index("ix_transactions_recurring_charge_id", table_name="transactions")
    op.drop_constraint("fk_transactions_recurring_charge", "transactions", type_="foreignkey")
    op.drop_column("transactions", "recurring_charge_id")
    op.drop_table("recurring_charges")
