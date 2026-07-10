import uuid
from datetime import datetime, timezone
from sqlalchemy import String, Integer, DateTime, Text, ForeignKey, UniqueConstraint, Index, Float
from sqlalchemy.orm import Mapped, mapped_column, relationship
from ..core.database import Base


class Reel(Base):
    __tablename__ = "reels"

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=lambda: str(uuid.uuid4()))
    store_id: Mapped[str] = mapped_column(String(36), ForeignKey("stores.id"), index=True)
    title: Mapped[str] = mapped_column(String(200))
    subtitle: Mapped[str | None] = mapped_column(String(300), nullable=True)
    video_url: Mapped[str] = mapped_column(String(500))
    thumbnail_url: Mapped[str | None] = mapped_column(String(500), nullable=True)
    likes_count: Mapped[int] = mapped_column(Integer, default=0)
    saves_count: Mapped[int] = mapped_column(Integer, default=0)
    views_count: Mapped[int] = mapped_column(Integer, default=0)
    clicks_count: Mapped[int] = mapped_column(Integer, default=0)
    completions_count: Mapped[int] = mapped_column(Integer, default=0)
    sales_count: Mapped[int] = mapped_column(Integer, default=0)
    revenue: Mapped[float] = mapped_column(Float, default=0.0)
    engagement_score: Mapped[int] = mapped_column(Integer, default=0, index=True)
    is_active: Mapped[bool] = mapped_column(default=True)
    # Indexed: every list endpoint (`list_reels`, `for_you_reels`,
    # `trending_reels`, merchant dashboard) orders by created_at desc.
    # Without an index, that scan grows linearly with the table size.
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        default=lambda: datetime.now(timezone.utc),
        index=True,
    )

    # Composite index for the most common merchant filter:
    # "active reels for this store, ordered by date".
    __table_args__ = (
        Index("ix_reels_store_active_created", "store_id", "is_active", "created_at"),
    )

    store: Mapped["Store"] = relationship("Store", back_populates="reels")
    likes: Mapped[list["ReelLike"]] = relationship("ReelLike", back_populates="reel", cascade="all, delete-orphan")
    saves: Mapped[list["ReelSave"]] = relationship("ReelSave", back_populates="reel", cascade="all, delete-orphan")
    views: Mapped[list["ReelView"]] = relationship("ReelView", back_populates="reel", cascade="all, delete-orphan")
    product_tags: Mapped[list["ReelProductTag"]] = relationship("ReelProductTag", back_populates="reel", cascade="all, delete-orphan")
    flash_deal: Mapped["ReelFlashDeal"] = relationship("ReelFlashDeal", back_populates="reel", uselist=False, cascade="all, delete-orphan")


class ReelLike(Base):
    __tablename__ = "reel_likes"

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=lambda: str(uuid.uuid4()))
    user_id: Mapped[str] = mapped_column(String(36), ForeignKey("users.id"), index=True)
    reel_id: Mapped[str] = mapped_column(String(36), ForeignKey("reels.id"), index=True)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc))

    # Hard guarantee that a user can like a reel at most once. Without it,
    # two concurrent toggleLike requests can both INSERT and the count
    # ends up off by N. The toggle_like handler relies on catching the
    # IntegrityError from this constraint.
    __table_args__ = (
        UniqueConstraint("user_id", "reel_id", name="uq_reel_like_user_reel"),
    )

    reel: Mapped["Reel"] = relationship("Reel", back_populates="likes")


class ReelSave(Base):
    __tablename__ = "reel_saves"

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=lambda: str(uuid.uuid4()))
    user_id: Mapped[str] = mapped_column(String(36), ForeignKey("users.id"), index=True)
    reel_id: Mapped[str] = mapped_column(String(36), ForeignKey("reels.id"), index=True)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc))

    __table_args__ = (
        UniqueConstraint("user_id", "reel_id", name="uq_reel_save_user_reel"),
    )

    reel: Mapped["Reel"] = relationship("Reel", back_populates="saves")


class ReelView(Base):
    __tablename__ = "reel_views"

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=lambda: str(uuid.uuid4()))
    user_id: Mapped[str | None] = mapped_column(String(36), ForeignKey("users.id"), index=True, nullable=True) # Nullable for guest views
    reel_id: Mapped[str] = mapped_column(String(36), ForeignKey("reels.id"), index=True)
    watch_time_seconds: Mapped[int] = mapped_column(Integer, default=0)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc))

    reel: Mapped["Reel"] = relationship("Reel", back_populates="views")


class ReelProductTag(Base):
    __tablename__ = "reel_product_tags"

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=lambda: str(uuid.uuid4()))
    reel_id: Mapped[str] = mapped_column(String(36), ForeignKey("reels.id"), index=True)
    product_id: Mapped[str] = mapped_column(String(36), ForeignKey("products.id"), index=True)
    x: Mapped[float] = mapped_column(Float, default=0.5)
    y: Mapped[float] = mapped_column(Float, default=0.5)
    timestamp_seconds: Mapped[float | None] = mapped_column(Float, nullable=True)

    reel: Mapped["Reel"] = relationship("Reel", back_populates="product_tags")
    product: Mapped["Product"] = relationship("Product")
