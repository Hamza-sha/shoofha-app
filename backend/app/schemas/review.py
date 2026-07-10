from pydantic import BaseModel, Field
from datetime import datetime


class ReviewCreate(BaseModel):
    order_id: str
    rating: float = Field(ge=1, le=5)
    comment: str | None = None
    video_url: str | None = None


class ReviewResponse(BaseModel):
    id: str
    user_id: str
    user_name: str = ""
    store_id: str
    order_id: str | None = None
    rating: float
    comment: str | None = None
    video_url: str | None = None
    verified_purchase: bool = False
    is_flagged: bool = False
    created_at: datetime | None = None

    class Config:
        from_attributes = True


class ReviewListResponse(BaseModel):
    reviews: list[ReviewResponse]
    total: int
    average_rating: float = 0.0
