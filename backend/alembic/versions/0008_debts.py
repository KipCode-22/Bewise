"""debts + debt_installments + debt_payments, user_profiles.debts_declared_at

Revision ID: 0008
Revises: 0007
Create Date: 2026-11-23
"""
import sqlalchemy as sa
from alembic import op

revision = "0008"
down_revision = "0007"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.create_table(
        "debts",
        sa.Column("id", sa.Uuid(), primary_key=True),
        sa.Column("user_id", sa.Uuid(), sa.ForeignKey("users.id", ondelete="CASCADE"), nullable=False),
        sa.Column("direction", sa.String(10), nullable=False),
        sa.Column("counterparty", sa.String(60), nullable=False),
        sa.Column("counterparty_type", sa.String(15), nullable=False),
        sa.Column("principal", sa.Numeric(18, 2), nullable=False),
        sa.Column("borrowed_on", sa.Date(), nullable=False),
        sa.Column("due_date", sa.Date(), nullable=True),
        sa.Column("interest_rate_pct", sa.Numeric(7, 3), nullable=True),
        sa.Column("repayment_mode", sa.String(15), nullable=False),
        sa.Column("repaid_before_tracking", sa.Numeric(18, 2), nullable=False, server_default="0"),
        sa.Column("note", sa.String(255), nullable=True),
        sa.Column("idempotency_key", sa.String(64), nullable=True),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("deleted_at", sa.DateTime(timezone=True), nullable=True),
        sa.CheckConstraint("principal > 0", name="ck_debts_principal_positive"),
        sa.CheckConstraint("repaid_before_tracking >= 0", name="ck_debts_repaid_before_non_negative"),
        sa.UniqueConstraint("user_id", "idempotency_key", name="uq_debts_idempotency"),
    )
    op.create_index("ix_debts_user_direction", "debts", ["user_id", "direction"])

    op.create_table(
        "debt_installments",
        sa.Column("id", sa.Uuid(), primary_key=True),
        sa.Column("debt_id", sa.Uuid(), sa.ForeignKey("debts.id", ondelete="CASCADE"), nullable=False),
        sa.Column("seq", sa.Integer(), nullable=False),
        sa.Column("due_date", sa.Date(), nullable=False),
        sa.Column("amount", sa.Numeric(18, 2), nullable=False),
        sa.CheckConstraint("amount > 0", name="ck_debt_installments_amount_positive"),
        sa.UniqueConstraint("debt_id", "seq", name="uq_debt_installments_seq"),
    )
    op.create_index("ix_debt_installments_debt_id", "debt_installments", ["debt_id"])

    op.create_table(
        "debt_payments",
        sa.Column("id", sa.Uuid(), primary_key=True),
        sa.Column("debt_id", sa.Uuid(), sa.ForeignKey("debts.id", ondelete="CASCADE"), nullable=False),
        sa.Column("user_id", sa.Uuid(), sa.ForeignKey("users.id", ondelete="CASCADE"), nullable=False),
        sa.Column("capital", sa.Numeric(18, 2), nullable=False),
        sa.Column("interest", sa.Numeric(18, 2), nullable=False, server_default="0"),
        sa.Column("paid_on", sa.Date(), nullable=False),
        sa.Column("note", sa.String(255), nullable=True),
        sa.Column("idempotency_key", sa.String(64), nullable=True),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("deleted_at", sa.DateTime(timezone=True), nullable=True),
        sa.CheckConstraint("capital >= 0", name="ck_debt_payments_capital_non_negative"),
        sa.CheckConstraint("interest >= 0", name="ck_debt_payments_interest_non_negative"),
        sa.CheckConstraint("capital + interest > 0", name="ck_debt_payments_total_positive"),
        sa.UniqueConstraint("user_id", "idempotency_key", name="uq_debt_payments_idempotency"),
    )
    op.create_index("ix_debt_payments_debt_id", "debt_payments", ["debt_id"])

    # Facultatif : les profils existants restent valides ; la question leur sera posée par l'application.
    op.add_column("user_profiles", sa.Column("debts_declared_at", sa.DateTime(timezone=True), nullable=True))


def downgrade() -> None:
    op.drop_column("user_profiles", "debts_declared_at")
    op.drop_table("debt_payments")
    op.drop_table("debt_installments")
    op.drop_table("debts")
