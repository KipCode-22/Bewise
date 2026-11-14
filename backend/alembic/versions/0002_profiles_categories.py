"""user_profiles, categories (+ catégories communes de départ)

Revision ID: 0002
Revises: 0001
Create Date: 2026-11-11
"""
import uuid
from datetime import datetime, timezone

import sqlalchemy as sa
from alembic import op
from sqlalchemy.dialects import postgresql

from app.modules.categories.seed import DEFAULT_COMMON_CATEGORIES

revision = "0002"
down_revision = "0001"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.create_table(
        "user_profiles",
        sa.Column("user_id", sa.Uuid(), sa.ForeignKey("users.id", ondelete="CASCADE"), primary_key=True),
        sa.Column(
            "situation",
            sa.Enum("STUDENT", "EMPLOYEE", "ENTREPRENEUR", "FREELANCE", "UNEMPLOYED", "OTHER", name="user_situation"),
            nullable=True,
        ),
        sa.Column("currency", sa.String(3), nullable=False),
        sa.Column("language", sa.String(5), nullable=False),
        sa.Column("opening_balance", sa.Numeric(18, 2), nullable=True),
        sa.Column("opening_balance_date", sa.Date(), nullable=True),
        sa.Column("next_income_date", sa.Date(), nullable=True),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
    )

    op.create_table(
        "categories",
        sa.Column("id", sa.Uuid(), primary_key=True),
        sa.Column("user_id", sa.Uuid(), sa.ForeignKey("users.id", ondelete="CASCADE"), nullable=True),
        sa.Column("code", sa.String(40), nullable=True),
        sa.Column("name", sa.String(60), nullable=False),
        sa.Column("type", sa.Enum("EXPENSE", "INCOME", name="category_type"), nullable=False),
        sa.Column("is_active", sa.Boolean(), nullable=False),
        sa.Column("sort_order", sa.Integer(), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
    )
    op.create_index("ix_categories_user_id", "categories", ["user_id"])
    op.create_index("ix_categories_code", "categories", ["code"], unique=True)

    # Données de référence : les catégories communes de départ.
    categories_table = sa.table(
        "categories",
        sa.column("id", sa.Uuid()),
        sa.column("user_id", sa.Uuid()),
        sa.column("code", sa.String()),
        sa.column("name", sa.String()),
        sa.column("type", postgresql.ENUM("EXPENSE", "INCOME", name="category_type", create_type=False)),
        sa.column("is_active", sa.Boolean()),
        sa.column("sort_order", sa.Integer()),
        sa.column("created_at", sa.DateTime(timezone=True)),
        sa.column("updated_at", sa.DateTime(timezone=True)),
    )
    now = datetime.now(timezone.utc)
    op.bulk_insert(
        categories_table,
        [
            {
                "id": uuid.uuid4(),
                "user_id": None,
                "code": item["code"],
                "name": item["name"],
                "type": item["type"],
                "is_active": True,
                "sort_order": item["sort_order"],
                "created_at": now,
                "updated_at": now,
            }
            for item in DEFAULT_COMMON_CATEGORIES
        ],
    )


def downgrade() -> None:
    op.drop_table("categories")
    op.drop_table("user_profiles")
    sa.Enum(name="category_type").drop(op.get_bind(), checkfirst=True)
    sa.Enum(name="user_situation").drop(op.get_bind(), checkfirst=True)
