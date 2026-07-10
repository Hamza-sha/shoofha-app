from pydantic import BaseModel


class CartItemAdd(BaseModel):
    product_id: str
    quantity: int = 1


class CartItemUpdate(BaseModel):
    quantity: int


class CartItemResponse(BaseModel):
    id: str
    product_id: str
    product_name: str | None = None
    product_price: float | None = None
    product_image: str | None = None
    store_id: str | None = None
    store_name: str | None = None
    quantity: int

    class Config:
        from_attributes = True


class CartResponse(BaseModel):
    items: list[CartItemResponse]
    total: float
    items_count: int
