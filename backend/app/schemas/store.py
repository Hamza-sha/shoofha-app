from pydantic import BaseModel
from datetime import datetime


class StoreCreate(BaseModel):
    name: str
    description: str | None = None
    category: str
    phone: str | None = None
    latitude: float | None = None
    longitude: float | None = None


class StoreUpdate(BaseModel):
    name: str | None = None
    description: str | None = None
    category: str | None = None
    phone: str | None = None
    latitude: float | None = None
    longitude: float | None = None


class StoreResponse(BaseModel):
    id: str
    name: str
    slug: str
    description: str | None = None
    category: str
    phone: str | None = None
    logo_url: str | None = None
    cover_url: str | None = None
    rating: float = 0.0
    rating_count: int = 0
    latitude: float | None = None
    longitude: float | None = None
    is_featured: bool = False
    # Verification surface — clients use this to render the ✓ badge and to
    # gate "buy" / "follow" actions. Status values: draft, pending, approved, rejected.
    verification_status: str = "draft"
    is_verified: bool = False
    followers_count: int = 0
    products_count: int = 0
    distance_km: float = 0.0
    created_at: datetime

    class Config:
        from_attributes = True


class StoreListResponse(BaseModel):
    stores: list[StoreResponse]
    total: int
    page: int
    per_page: int


class VerificationSubmitRequest(BaseModel):
    """Merchant uploads docs URLs (already uploaded via /upload) + IBAN."""
    commercial_register_url: str
    national_id_url: str
    iban: str
    iban_holder_name: str


class VerificationDecisionRequest(BaseModel):
    """Admin approve/reject payload — `reason` only used on reject."""
    reason: str | None = None


class VerificationStatusResponse(BaseModel):
    """Returned to merchant — their own store's verification state."""
    verification_status: str
    submitted_at: datetime | None = None
    verified_at: datetime | None = None
    rejection_reason: str | None = None
    has_commercial_register: bool = False
    has_national_id: bool = False
    has_iban: bool = False
