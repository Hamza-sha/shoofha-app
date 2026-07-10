import uuid
from datetime import datetime, timezone
from sqlalchemy import String, Integer, Float
from sqlalchemy.orm import Mapped, mapped_column
from ..core.database import Base

class OTPStore(Base):
    """
    Database-backed OTP store to replace the in-memory dictionary.
    This ensures OTPs survive server restarts and work across multiple workers.
    """
    __tablename__ = "otp_store"

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=lambda: str(uuid.uuid4()))
    identifier: Mapped[str] = mapped_column(String(255), unique=True, index=True) # phone or email
    code: Mapped[str] = mapped_column(String(10))
    expires_at_epoch: Mapped[float] = mapped_column(Float)
    attempts: Mapped[int] = mapped_column(Integer, default=0)
