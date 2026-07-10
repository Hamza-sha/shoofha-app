from pydantic import BaseModel
from datetime import datetime


class MessageSend(BaseModel):
    content: str


class MessageResponse(BaseModel):
    id: str
    conversation_id: str
    sender_id: str
    content: str
    is_read: bool = False
    created_at: datetime

    class Config:
        from_attributes = True


class ConversationResponse(BaseModel):
    id: str
    store_id: str
    store_name: str | None = None
    store_logo: str | None = None
    last_message: str | None = None
    last_message_at: datetime | None = None
    unread_count: int = 0

    class Config:
        from_attributes = True
