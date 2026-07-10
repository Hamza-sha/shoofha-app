from pydantic import BaseModel


class CategoryResponse(BaseModel):
    id: str
    name: str
    name_ar: str
    slug: str
    icon: str | None = None
    color: str | None = None
    subcategories: list[str] | None = None

    class Config:
        from_attributes = True
