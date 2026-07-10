from pydantic import BaseModel
from datetime import datetime


class ProductCreate(BaseModel):
    name: str
    description: str | None = None
    price: float
    discount_price: float | None = None
    category: str
    subcategory: str | None = None
    image_url: str | None = None
    stock: int = 0


class ProductUpdate(BaseModel):
    name: str | None = None
    description: str | None = None
    price: float | None = None
    discount_price: float | None = None
    category: str | None = None
    subcategory: str | None = None
    image_url: str | None = None
    stock: int | None = None


class ProductResponse(BaseModel):
    id: str
    store_id: str
    name: str
    description: str | None = None
    price: float
    discount_price: float | None = None
    category: str
    subcategory: str | None = None
    image_url: str | None = None
    stock: int = 0
    views_count: int = 0
    store_name: str | None = None
    created_at: datetime

    class Config:
        from_attributes = True


class ProductListResponse(BaseModel):
    products: list[ProductResponse]
    total: int
    page: int
    per_page: int
