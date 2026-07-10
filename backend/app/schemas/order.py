from pydantic import BaseModel
from datetime import datetime


class OrderItemCreate(BaseModel):
    product_id: str
    quantity: int
    origin_reel_id: str | None = None


class OrderCreate(BaseModel):
    store_id: str
    items: list[OrderItemCreate]
    delivery_address: str | None = None
    notes: str | None = None


class OrderItemResponse(BaseModel):
    id: str
    product_id: str
    product_name: str
    quantity: int
    unit_price: float
    origin_reel_id: str | None = None

    class Config:
        from_attributes = True


class OrderResponse(BaseModel):
    id: str
    order_number: str
    store_id: str
    status: str
    total: float
    delivery_address: str | None = None
    notes: str | None = None
    customer_name: str | None = None
    items: list[OrderItemResponse] = []
    created_at: datetime

    class Config:
        from_attributes = True


class OrderListResponse(BaseModel):
    orders: list[OrderResponse]
    total: int


class PaymentIntentResponse(BaseModel):
    client_secret: str
    publishable_key: str
