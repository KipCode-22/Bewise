import enum
import uuid
from datetime import date, datetime
from decimal import Decimal

from sqlalchemy import (
    CheckConstraint,
    Date,
    DateTime,
    Enum,
    ForeignKey,
    Index,
    Integer,
    Numeric,
    String,
    UniqueConstraint,
    Uuid,
)
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.core.clock import utcnow
from app.db.base import Base


class DebtDirection(str, enum.Enum):
    OWED = "OWED"  # une dette : je dois rembourser
    LENT = "LENT"  # une créance : j'ai prêté, on doit me rembourser


class CounterpartyType(str, enum.Enum):
    INDIVIDUAL = "INDIVIDUAL"  # un proche, un collègue...
    BANK = "BANK"
    MICROFINANCE = "MICROFINANCE"
    OTHER = "OTHER"  # tontine, employeur, commerçant...


class RepaymentMode(str, enum.Enum):
    LUMP_SUM = "LUMP_SUM"  # en une fois, à une date limite
    INSTALLMENTS = "INSTALLMENTS"  # selon un échéancier (généré ou saisi à la main)
    FLEXIBLE = "FLEXIBLE"  # quand on peut, avec ou sans date limite


class Debt(Base):
    """Une dette (OWED) ou une créance (LENT).

    Ni le reste à payer, ni le statut, ni le retard ne sont stockés : ils sont calculés à partir des
    remboursements (voir `calculations.py`). Emprunter, prêter ou rembourser modifie le SOLDE, mais ce
    n'est ni un revenu ni une dépense : les graphiques de dépenses et la dépense moyenne n'en sont pas faussés.
    """

    __tablename__ = "debts"
    __table_args__ = (
        CheckConstraint("principal > 0", name="ck_debts_principal_positive"),
        CheckConstraint("repaid_before_tracking >= 0", name="ck_debts_repaid_before_non_negative"),
        UniqueConstraint("user_id", "idempotency_key", name="uq_debts_idempotency"),
        Index("ix_debts_user_direction", "user_id", "direction"),
    )

    id: Mapped[uuid.UUID] = mapped_column(Uuid, primary_key=True, default=uuid.uuid4)
    user_id: Mapped[uuid.UUID] = mapped_column(Uuid, ForeignKey("users.id", ondelete="CASCADE"))
    direction: Mapped[DebtDirection] = mapped_column(
        Enum(DebtDirection, name="debt_direction", native_enum=False, length=10)
    )
    counterparty: Mapped[str] = mapped_column(String(60))
    counterparty_type: Mapped[CounterpartyType] = mapped_column(
        Enum(CounterpartyType, name="counterparty_type", native_enum=False, length=15)
    )
    principal: Mapped[Decimal] = mapped_column(Numeric(18, 2))
    borrowed_on: Mapped[date] = mapped_column(Date)
    # Date limite (en une fois / souple). Pour un échéancier, c'est la date de la dernière échéance.
    due_date: Mapped[date | None] = mapped_column(Date, nullable=True)
    # Taux d'intérêt SIMPLE annuel, en % (ex. 12.5). Vide = sans intérêt ou inconnu.
    interest_rate_pct: Mapped[Decimal | None] = mapped_column(Numeric(7, 3), nullable=True)
    repayment_mode: Mapped[RepaymentMode] = mapped_column(
        Enum(RepaymentMode, name="repayment_mode", native_enum=False, length=15)
    )
    # Capital déjà remboursé AVANT que la dette soit saisie dans beWise (emprunt en cours déclaré à l'onboarding).
    # Il ne touche jamais le solde : ces remboursements ont eu lieu avant le suivi.
    repaid_before_tracking: Mapped[Decimal] = mapped_column(Numeric(18, 2), default=Decimal("0"))
    note: Mapped[str | None] = mapped_column(String(255), nullable=True)
    idempotency_key: Mapped[str | None] = mapped_column(String(64), nullable=True)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow)
    updated_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow, onupdate=utcnow)
    deleted_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)

    installments: Mapped[list["DebtInstallment"]] = relationship(
        back_populates="debt",
        lazy="selectin",
        order_by="DebtInstallment.seq",
        cascade="all, delete-orphan",
    )
    payments: Mapped[list["DebtPayment"]] = relationship(
        back_populates="debt",
        lazy="selectin",
        order_by="(DebtPayment.paid_on.desc(), DebtPayment.created_at.desc())",
        primaryjoin="and_(DebtPayment.debt_id == Debt.id, DebtPayment.deleted_at.is_(None))",
        viewonly=True,
    )


class DebtInstallment(Base):
    """Une échéance d'un échéancier. Son état (payée, en retard...) est calculé, jamais stocké."""

    __tablename__ = "debt_installments"
    __table_args__ = (
        CheckConstraint("amount > 0", name="ck_debt_installments_amount_positive"),
        UniqueConstraint("debt_id", "seq", name="uq_debt_installments_seq"),
    )

    id: Mapped[uuid.UUID] = mapped_column(Uuid, primary_key=True, default=uuid.uuid4)
    debt_id: Mapped[uuid.UUID] = mapped_column(Uuid, ForeignKey("debts.id", ondelete="CASCADE"), index=True)
    seq: Mapped[int] = mapped_column(Integer)
    due_date: Mapped[date] = mapped_column(Date)
    amount: Mapped[Decimal] = mapped_column(Numeric(18, 2))

    debt: Mapped[Debt] = relationship(back_populates="installments")


class DebtPayment(Base):
    """Un remboursement (payé ou reçu), capital et intérêts séparés.

    Il ne crée AUCUNE opération (revenu/dépense) : il agit sur le solde via le flux des dettes. Ainsi une
    mensualité n'est jamais comptée deux fois, ni mélangée aux dépenses du quotidien.
    """

    __tablename__ = "debt_payments"
    __table_args__ = (
        CheckConstraint("capital >= 0", name="ck_debt_payments_capital_non_negative"),
        CheckConstraint("interest >= 0", name="ck_debt_payments_interest_non_negative"),
        CheckConstraint("capital + interest > 0", name="ck_debt_payments_total_positive"),
        UniqueConstraint("user_id", "idempotency_key", name="uq_debt_payments_idempotency"),
    )

    id: Mapped[uuid.UUID] = mapped_column(Uuid, primary_key=True, default=uuid.uuid4)
    debt_id: Mapped[uuid.UUID] = mapped_column(Uuid, ForeignKey("debts.id", ondelete="CASCADE"), index=True)
    user_id: Mapped[uuid.UUID] = mapped_column(Uuid, ForeignKey("users.id", ondelete="CASCADE"))
    capital: Mapped[Decimal] = mapped_column(Numeric(18, 2))
    interest: Mapped[Decimal] = mapped_column(Numeric(18, 2), default=Decimal("0"))
    paid_on: Mapped[date] = mapped_column(Date)
    note: Mapped[str | None] = mapped_column(String(255), nullable=True)
    idempotency_key: Mapped[str | None] = mapped_column(String(64), nullable=True)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow)
    deleted_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)

    debt: Mapped[Debt] = relationship(viewonly=True)
