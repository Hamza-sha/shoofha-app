import uuid
from datetime import datetime
from sqlalchemy import String, Integer, DateTime, ForeignKey, Float, Boolean
from sqlalchemy.orm import Mapped, mapped_column, relationship
from ..core.database import Base


class ReelFlashDeal(Base):
    __tablename__ = "reel_flash_deals"

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=lambda: str(uuid.uuid4()))
    reel_id: Mapped[str] = mapped_column(String(36), ForeignKey("reels.id"), index=True)
    product_id: Mapped[str] = mapped_column(String(36), ForeignKey("products.id"), index=True)
    flash_price: Mapped[float] = mapped_column(Float)
    max_buyers: Mapped[int] = mapped_column(Integer, default=10)
    buyers_count: Mapped[int] = mapped_column(Integer, default=0)
    end_time: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    is_active: Mapped[bool] = mapped_column(Boolean, default=True)

    reel: Mapped["Reel"] = relationship("Reel", back_populates="flash_deal")
    product: Mapped["Product"] = relationship("Product")
