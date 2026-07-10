import json
from pydantic import BaseModel, field_validator
from datetime import datetime


class UserProfile(BaseModel):
    id: str
    # `phone` is nullable now (email-only signup is supported), and `role`
    # was missing entirely — without it the Flutter client couldn't tell
    # whether a user got promoted to merchant after admin approval.
    phone: str | None = None
    name: str
    email: str | None = None
    role: str = "user"
    avatar_url: str | None = None
    bio: str | None = None
    interests: list[str] | None = None
    is_verified: bool = False
    created_at: datetime

    # `interests` is stored on the User row as a JSON string (e.g.
    # '["Healthy Food", "Restaurants"]') so SQLite doesn't need a separate
    # table. Pydantic validation otherwise rejected the string with
    # "Input should be a valid list" when serialising the response.
    # Decoding here keeps the API contract clean (always a list to clients)
    # without changing storage.
    @field_validator("interests", mode="before")
    @classmethod
    def _decode_interests_json(cls, v):
        if v is None or isinstance(v, list):
            return v
        if isinstance(v, str):
            stripped = v.strip()
            if not stripped:
                return None
            try:
                parsed = json.loads(stripped)
                return parsed if isinstance(parsed, list) else None
            except (json.JSONDecodeError, ValueError):
                return None
        return None

    class Config:
        from_attributes = True


class UserUpdate(BaseModel):
    name: str | None = None
    email: str | None = None
    bio: str | None = None
    avatar_url: str | None = None


class InterestsUpdate(BaseModel):
    interests: list[str]
