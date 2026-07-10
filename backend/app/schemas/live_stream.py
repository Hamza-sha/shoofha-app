from pydantic import BaseModel
from datetime import datetime


class LiveStreamProductCreate(BaseModel):
    product_id: str
    live_discount_price: float | None = None


class LiveStreamProductResponse(BaseModel):
    id: str
    product_id: str
    product_name: str
    original_price: float
    live_discount_price: float | None = None
    image_url: str | None = None

    class Config:
        from_attributes = True


class LiveStreamCreate(BaseModel):
    title: str
    products: list[LiveStreamProductCreate]


class LiveStreamResponse(BaseModel):
    id: str
    store_id: str
    store_name: str
    title: str
    status: str
    agora_channel: str | None
    created_at: datetime
    started_at: datetime | None
    ended_at: datetime | None
    products: list[LiveStreamProductResponse] = []

    class Config:
        from_attributes = True
