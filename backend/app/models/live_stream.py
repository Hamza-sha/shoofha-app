import uuid
from datetime import datetime, timezone
from sqlalchemy import String, ForeignKey, DateTime, Float
from sqlalchemy.orm import Mapped, mapped_column, relationship
from ..core.database import Base


class LiveStream(Base):
    __tablename__ = "live_streams"

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=lambda: str(uuid.uuid4()))
    store_id: Mapped[str] = mapped_column(String(36), ForeignKey("stores.id"), index=True)
    title: Mapped[str] = mapped_column(String(255))
    status: Mapped[str] = mapped_column(String(50), default="active")  # "active", "ended"
    agora_channel: Mapped[str | None] = mapped_column(String(255), nullable=True)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc))
    started_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc))
    ended_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)

    store: Mapped["Store"] = relationship("Store")
    products: Mapped[list["LiveStreamProduct"]] = relationship("LiveStreamProduct", back_populates="live_stream", cascade="all, delete-orphan")


class LiveStreamProduct(Base):
    __tablename__ = "live_stream_products"

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=lambda: str(uuid.uuid4()))
    live_stream_id: Mapped[str] = mapped_column(String(36), ForeignKey("live_streams.id"), index=True)
    product_id: Mapped[str] = mapped_column(String(36), ForeignKey("products.id"), index=True)
    live_discount_price: Mapped[float | None] = mapped_column(Float, nullable=True)

    live_stream: Mapped["LiveStream"] = relationship("LiveStream", back_populates="products")
    product: Mapped["Product"] = relationship("Product")
