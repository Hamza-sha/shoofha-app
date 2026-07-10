from datetime import datetime, timezone
from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy import select

from ...core.database import get_db
from ...core.security import get_current_user
from ...models.user import User
from ...models.coupon import Coupon

router = APIRouter(prefix="/coupons", tags=["الكوبونات"])


@router.post("/validate")
async def validate_coupon(
    body: dict,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    code = (body.get("code") or "").strip().upper()
    order_total = float(body.get("order_total", 0))

    if not code:
        raise HTTPException(status_code=400, detail="يرجى إدخال رمز الكوبون")

    result = await db.execute(select(Coupon).where(Coupon.code == code))
    coupon = result.scalar_one_or_none()

    if not coupon:
        raise HTTPException(status_code=404, detail="رمز الكوبون غير صالح")

    if not coupon.is_active:
        raise HTTPException(status_code=400, detail="هذا الكوبون غير فعال")

    if coupon.expires_at and coupon.expires_at < datetime.now(timezone.utc):
        raise HTTPException(status_code=400, detail="انتهت صلاحية هذا الكوبون")

    if coupon.max_uses > 0 and coupon.used_count >= coupon.max_uses:
        raise HTTPException(status_code=400, detail="تم استخدام هذا الكوبون الحد الأقصى من المرات")

    if order_total < coupon.min_order_amount:
        raise HTTPException(
            status_code=400,
            detail=f"الحد الأدنى للطلب {coupon.min_order_amount} د.أ",
        )

    # Calculate discount
    discount = 0.0
    if coupon.discount_percent:
        discount = order_total * (coupon.discount_percent / 100)
    elif coupon.discount_amount:
        discount = coupon.discount_amount

    discount = min(discount, order_total)

    return {
        "valid": True,
        "coupon_id": coupon.id,
        "code": coupon.code,
        "discount": round(discount, 2),
        "discount_percent": coupon.discount_percent,
        "discount_amount": coupon.discount_amount,
        "message": f"تم تطبيق خصم {discount:.2f} د.أ",
    }


@router.post("/use")
async def use_coupon(
    body: dict,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    coupon_id = body.get("coupon_id", "")
    result = await db.execute(select(Coupon).where(Coupon.id == coupon_id))
    coupon = result.scalar_one_or_none()

    if coupon:
        coupon.used_count += 1

    return {"success": True}


@router.post("")
async def create_coupon(
    body: dict,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """Merchant/admin creates a coupon"""
    code = (body.get("code") or "").strip().upper()
    if not code:
        raise HTTPException(status_code=400, detail="يرجى إدخال رمز الكوبون")

    existing = await db.execute(select(Coupon).where(Coupon.code == code))
    if existing.scalar_one_or_none():
        raise HTTPException(status_code=400, detail="رمز الكوبون موجود مسبقاً")

    coupon = Coupon(
        code=code,
        store_id=body.get("store_id"),
        discount_percent=body.get("discount_percent"),
        discount_amount=body.get("discount_amount"),
        min_order_amount=float(body.get("min_order_amount", 0)),
        max_uses=int(body.get("max_uses", 0)),
    )

    if body.get("expires_at"):
        coupon.expires_at = datetime.fromisoformat(body["expires_at"])

    db.add(coupon)
    return {"id": coupon.id, "code": coupon.code, "message": "تم إنشاء الكوبون بنجاح"}
