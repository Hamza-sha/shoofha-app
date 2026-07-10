from fastapi import APIRouter, Depends, HTTPException, Query, WebSocket, WebSocketDisconnect, BackgroundTasks
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy import select
from datetime import datetime, timezone

from ...core.database import get_db
from ...core.security import get_current_user, decode_token
from ...core.firebase_admin import send_push_to_user_bg
from ...core.websockets import manager
from ...core.rate_limit import rate_limit
from ...models.user import User
from ...models.store import Store
from ...models.message import Conversation, Message
from ...schemas.message import MessageSend, MessageResponse, ConversationResponse

router = APIRouter(prefix="/messages", tags=["الرسائل"])


@router.websocket("/ws")
async def websocket_chat(websocket: WebSocket):
    # Retrieve token securely from subprotocol header or Authorization header (NO query params)
    actual_token = None
    selected_subprotocol = None
    
    protocols = websocket.headers.get("sec-websocket-protocol")
    if protocols:
        parts = [p.strip() for p in protocols.split(",")]
        # Find the subprotocol that contains the token (usually the non-standard HMR ones)
        for p in parts:
            if p and p != "vite-hmr" and len(p) > 20: # Token is long
                actual_token = p
                selected_subprotocol = p
                break
    
    if not actual_token:
        auth_header = websocket.headers.get("authorization")
        if auth_header and auth_header.startswith("Bearer "):
            actual_token = auth_header[7:]

    if not actual_token:
        await websocket.close(code=1008)
        return

    try:
        payload = decode_token(actual_token)
        user_id = payload.get("sub")
        if not user_id:
            await websocket.close(code=1008)
            return
    except Exception:
        await websocket.close(code=1008)
        return

    await manager.connect(websocket, user_id, subprotocol=selected_subprotocol)
    try:
        while True:
            # We don't accept chat messages via WS directly here, we just use WS to push real-time updates.
            # But we need basic receive block to keep connection alive and catch disconnects.
            data = await websocket.receive_text()
            if data == "ping":
                await websocket.send_text("pong")
    except WebSocketDisconnect:
        manager.disconnect(websocket, user_id)


@router.get("/conversations", response_model=list[ConversationResponse])
async def list_conversations(
    role: str = Query("customer", pattern="^(customer|merchant)$"),
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    if role == "merchant":
        # Get conversations for all stores owned by this merchant
        result = await db.execute(
            select(Conversation)
            .join(Store, Conversation.store_id == Store.id)
            .where(Store.owner_id == current_user.id)
            .order_by(Conversation.last_message_at.desc().nullslast())
        )
    else:
        # Default: user as customer
        result = await db.execute(
            select(Conversation).where(Conversation.user_id == current_user.id)
            .order_by(Conversation.last_message_at.desc().nullslast())
        )
    
    convos = result.scalars().all()

    responses = []
    for c in convos:
        store_result = await db.execute(
            select(Store).where(Store.id == c.store_id)
        )
        store = store_result.scalar_one_or_none()
        
        # When merchant role, we might want user name instead of store name in the list?
        # But Conversation model only has user_id/store_id.
        # Let's keep store name for now, but maybe add participant name if needed.
        
        responses.append(ConversationResponse(
            id=c.id, store_id=c.store_id,
            store_name=store.name if store else "متجر",
            store_logo=store.logo_url if store else None,
            last_message=c.last_message,
            last_message_at=c.last_message_at,
            unread_count=c.unread_count,
        ))

    return responses


@router.get("/{conversation_id}", response_model=list[MessageResponse])
async def get_messages(
    conversation_id: str,
    page: int = Query(1, ge=1),
    per_page: int = Query(50, ge=1, le=100),
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    # Verify user owns this conversation OR owns the store in this conversation
    conv_result = await db.execute(
        select(Conversation)
        .outerjoin(Store, Conversation.store_id == Store.id)
        .where(
            Conversation.id == conversation_id,
            ((Conversation.user_id == current_user.id) | (Store.owner_id == current_user.id))
        )
    )
    if not conv_result.scalar_one_or_none():
        raise HTTPException(status_code=404, detail="المحادثة غير موجودة")

    result = await db.execute(
        select(Message).where(Message.conversation_id == conversation_id)
        .order_by(Message.created_at.desc())
        .offset((page - 1) * per_page).limit(per_page)
    )
    messages = result.scalars().all()

    return [MessageResponse(
        id=m.id, conversation_id=m.conversation_id, sender_id=m.sender_id,
        content=m.content, is_read=m.is_read, created_at=m.created_at,
    ) for m in messages]


@router.post(
    "/{store_id}/send",
    response_model=MessageResponse,
    status_code=201,
    dependencies=[Depends(rate_limit("message_send", limit=60, window=60))],
)
async def send_message(
    store_id: str,
    data: MessageSend,
    background_tasks: BackgroundTasks,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    # Find or create conversation
    conv_result = await db.execute(
        select(Conversation).where(
            Conversation.user_id == current_user.id,
            Conversation.store_id == store_id,
        )
    )
    conv = conv_result.scalar_one_or_none()

    if not conv:
        store_result = await db.execute(select(Store).where(Store.id == store_id))
        if not store_result.scalar_one_or_none():
            raise HTTPException(status_code=404, detail="المتجر غير موجود")

        conv = Conversation(user_id=current_user.id, store_id=store_id)
        db.add(conv)
        await db.flush()

    now = datetime.now(timezone.utc)
    msg = Message(
        conversation_id=conv.id,
        sender_id=current_user.id,
        content=data.content,
    )
    db.add(msg)

    conv.last_message = data.content
    conv.last_message_at = now
    conv.unread_count += 1

    await db.flush()

    resp = MessageResponse(
        id=msg.id, conversation_id=msg.conversation_id, sender_id=msg.sender_id,
        content=msg.content, is_read=False, created_at=msg.created_at,
    )

    # 🚀 Broadcast via WebSocket to the store owner and user
    store_result = await db.execute(select(Store).where(Store.id == store_id))
    store_obj = store_result.scalar_one_or_none()
    
    ws_event = {
        "event": "new_message",
        "data": resp.model_dump(mode="json")
    }
    
    if store_obj and store_obj.owner_id:
        await manager.send_personal_message(ws_event, store_obj.owner_id)
    
    # We also send it to the sender's other sessions if they have the app open elsewhere
    if current_user.id != (store_obj.owner_id if store_obj else None):
        await manager.send_personal_message(ws_event, current_user.id)

    # 🚀 Send Push Notification to the receiving party
    receiver_id = conv.user_id if current_user.id == store_obj.owner_id else store_obj.owner_id
    if receiver_id:
        sender_name = store_obj.name if current_user.id == store_obj.owner_id else current_user.name
        background_tasks.add_task(
            send_push_to_user_bg,
            receiver_id,
            title=f"رسالة جديدة من {sender_name}",
            body=data.content,
            notification_type="message",
            target_id=conv.id,
            data={"conversation_id": conv.id}
        )

    return resp


@router.put("/{conversation_id}/read")
async def mark_read(
    conversation_id: str,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    conv_result = await db.execute(
        select(Conversation)
        .outerjoin(Store, Conversation.store_id == Store.id)
        .where(
            Conversation.id == conversation_id,
            ((Conversation.user_id == current_user.id) | (Store.owner_id == current_user.id))
        )
    )
    conv = conv_result.scalar_one_or_none()
    if not conv:
        raise HTTPException(status_code=404, detail="المحادثة غير موجودة")

    conv.unread_count = 0

    # Mark all messages as read
    msgs_result = await db.execute(
        select(Message).where(
            Message.conversation_id == conversation_id,
            Message.is_read == False,
        )
    )
    for msg in msgs_result.scalars().all():
        msg.is_read = True

    await db.commit()
    return {"message": "تم تحديث القراءة"}


@router.put("/message/{message_id}/content")
async def update_message_content(
    message_id: str,
    new_content: str = Query(..., description="المحتوى الجديد للرسالة"),
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    # Verify the message exists and user is sender or participant of the conversation
    result = await db.execute(
        select(Message)
        .join(Conversation, Message.conversation_id == Conversation.id)
        .outerjoin(Store, Conversation.store_id == Store.id)
        .where(
            Message.id == message_id,
            ((Message.sender_id == current_user.id) | (Store.owner_id == current_user.id) | (Conversation.user_id == current_user.id))
        )
    )
    message = result.scalar_one_or_none()
    if not message:
        raise HTTPException(status_code=404, detail="الرسالة غير موجودة")

    message.content = new_content
    await db.flush()

    # Find the conversation to get store and user for WebSocket broadcast
    conv_result = await db.execute(select(Conversation).where(Conversation.id == message.conversation_id))
    conv = conv_result.scalar_one_or_none()
    if conv:
        # Update conversation last message if it matches the message content
        conv.last_message = new_content
        conv.last_message_at = datetime.now(timezone.utc)
        
        store_result = await db.execute(select(Store).where(Store.id == conv.store_id))
        store_obj = store_result.scalar_one_or_none()
        
        ws_event = {
            "event": "message_updated",
            "data": {
                "id": message.id,
                "conversation_id": message.conversation_id,
                "sender_id": message.sender_id,
                "content": message.content,
                "is_read": message.is_read,
                "created_at": message.created_at.isoformat() if message.created_at else None,
            }
        }
        
        if store_obj and store_obj.owner_id:
            await manager.send_personal_message(ws_event, store_obj.owner_id)
        await manager.send_personal_message(ws_event, conv.user_id)

    await db.commit()
    return {"message": "تم تحديث محتوى الرسالة"}

