from pydantic import BaseModel
from datetime import datetime


class ReelCreate(BaseModel):
    title: str
    subtitle: str | None = None
    video_url: str


class ReelProductTagResponse(BaseModel):
    id: str
    product_id: str
    product_name: str
    product_price: float
    product_discount_price: float | None = None
    product_image: str | None = None
    x: float
    y: float
    timestamp_seconds: float | None = None

    class Config:
        from_attributes = True


class ReelFlashDealResponse(BaseModel):
    id: str
    product_id: str
    product_name: str
    original_price: float
    flash_price: float
    max_buyers: int
    buyers_count: int
    end_time: datetime
    seconds_remaining: float
    is_active: bool

    class Config:
        from_attributes = True


class ReelResponse(BaseModel):
    id: str
    store_id: str
    store_name: str | None = None
    store_category: str | None = None
    title: str
    subtitle: str | None = None
    video_url: str
    thumbnail_url: str | None = None
    likes_count: int = 0
    saves_count: int = 0
    views_count: int = 0
    is_liked: bool = False
    is_saved: bool = False
    product_tags: list[ReelProductTagResponse] = []
    flash_deal: ReelFlashDealResponse | None = None
    created_at: datetime

    class Config:
        from_attributes = True


class ReelListResponse(BaseModel):
    reels: list[ReelResponse]
    total: int
    page: int
    per_page: int


class ReelProductTagCreate(BaseModel):
    product_id: str
    x: float
    y: float
    timestamp_seconds: float | None = None


class ReelFlashDealCreate(BaseModel):
    product_id: str
    flash_price: float
    max_buyers: int = 10
    duration_minutes: int = 60


