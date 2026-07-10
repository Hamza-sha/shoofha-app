import uuid
from datetime import datetime, timezone
from sqlalchemy import String, Float, Boolean, DateTime, Text, ForeignKey, Integer, UniqueConstraint
from sqlalchemy.orm import Mapped, mapped_column, relationship
from ..core.database import Base


class Store(Base):
    __tablename__ = "stores"

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=lambda: str(uuid.uuid4()))
    owner_id: Mapped[str] = mapped_column(String(36), ForeignKey("users.id"), unique=True)
    name: Mapped[str] = mapped_column(String(150), index=True)
    slug: Mapped[str] = mapped_column(String(150), unique=True, index=True)
    description: Mapped[str | None] = mapped_column(Text, nullable=True)
    category: Mapped[str] = mapped_column(String(50))  # fashion, food, tech, beauty, furniture, gifts
    phone: Mapped[str | None] = mapped_column(String(20), nullable=True)
    logo_url: Mapped[str | None] = mapped_column(String(500), nullable=True)
    cover_url: Mapped[str | None] = mapped_column(String(500), nullable=True)
    rating: Mapped[float] = mapped_column(Float, default=0.0)
    rating_count: Mapped[int] = mapped_column(Integer, default=0)
    latitude: Mapped[float | None] = mapped_column(Float, nullable=True)
    longitude: Mapped[float | None] = mapped_column(Float, nullable=True)
    is_active: Mapped[bool] = mapped_column(Boolean, default=True)
    is_featured: Mapped[bool] = mapped_column(Boolean, default=False)

    # ─── Verification workflow ──────────────────────────────────────
    # Lifecycle:
    #   draft     → store created but no docs uploaded yet
    #   pending   → docs uploaded, waiting for admin review
    #   approved  → admin verified — store can take orders + appears publicly
    #   rejected  → admin denied — see `rejection_reason`, merchant can re-submit
    #
    # Only `approved` stores:
    #   - appear in /stores explore + search
    #   - can receive orders (checkout endpoints check this)
    #   - get the ✓ verified badge in the UI
    verification_status: Mapped[str] = mapped_column(String(20), default="draft", index=True)

    # Documents uploaded by merchant (URLs to /uploads/...)
    commercial_register_url: Mapped[str | None] = mapped_column(String(500), nullable=True)
    national_id_url: Mapped[str | None] = mapped_column(String(500), nullable=True)
    # IBAN for payouts. Stored as plain string in dev; encrypt in production.
    iban: Mapped[str | None] = mapped_column(String(40), nullable=True)
    iban_holder_name: Mapped[str | None] = mapped_column(String(150), nullable=True)

    # Audit trail
    submitted_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    verified_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    verified_by: Mapped[str | None] = mapped_column(String(36), ForeignKey("users.id"), nullable=True)
    rejection_reason: Mapped[str | None] = mapped_column(Text, nullable=True)

    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc))

    # Relationships
    # Two FKs from stores → users now (owner_id + verified_by), so SQLAlchemy
    # needs `foreign_keys` to disambiguate which column drives the back-ref.
    # The `verified_by` link is admin metadata only and doesn't need its own
    # ORM relationship — we only ever read it as a raw user-id string.
    owner: Mapped["User"] = relationship(
        "User", back_populates="store", foreign_keys=[owner_id],
    )
    products: Mapped[list["Product"]] = relationship("Product", back_populates="store", cascade="all, delete-orphan")
    reels: Mapped[list["Reel"]] = relationship("Reel", back_populates="store", cascade="all, delete-orphan")
    followers: Mapped[list["StoreFollow"]] = relationship("StoreFollow", back_populates="store", cascade="all, delete-orphan")


class StoreFollow(Base):
    __tablename__ = "store_follows"

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=lambda: str(uuid.uuid4()))
    user_id: Mapped[str] = mapped_column(String(36), ForeignKey("users.id"), index=True)
    store_id: Mapped[str] = mapped_column(String(36), ForeignKey("stores.id"), index=True)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc))

    # A user follows a store at most once — protects follower-count math
    # from concurrent double-clicks and from bot inflation.
    __table_args__ = (
        UniqueConstraint("user_id", "store_id", name="uq_store_follow_user_store"),
    )

    store: Mapped["Store"] = relationship("Store", back_populates="followers")
