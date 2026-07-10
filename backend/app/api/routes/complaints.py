from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy import select

from ...core.database import get_db
from ...core.security import get_current_user
from ...models.user import User
from ...models.complaint import Complaint

router = APIRouter(prefix="/complaints", tags=["الشكاوى"])


@router.get("")
async def list_complaints(
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    result = await db.execute(
        select(Complaint)
        .where(Complaint.user_id == current_user.id)
        .order_by(Complaint.created_at.desc())
    )
    complaints = result.scalars().all()
    return {
        "data": [
            {
                "id": c.id,
                "subject": c.subject,
                "description": c.description,
                "status": c.status,
                "admin_reply": c.admin_reply,
                "order_id": c.order_id,
                "store_id": c.store_id,
                "created_at": c.created_at.isoformat() if c.created_at else None,
            }
            for c in complaints
        ]
    }


@router.post("")
async def create_complaint(
    body: dict,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    subject = body.get("subject", "").strip()
    description = body.get("description", "").strip()

    if not subject or not description:
        raise HTTPException(status_code=400, detail="يرجى ملء جميع الحقول المطلوبة")

    complaint = Complaint(
        user_id=current_user.id,
        order_id=body.get("order_id"),
        store_id=body.get("store_id"),
        subject=subject,
        description=description,
    )
    db.add(complaint)
    await db.flush()

    return {
        "id": complaint.id,
        "message": "تم إرسال الشكوى بنجاح وسيتم مراجعتها قريباً",
    }
