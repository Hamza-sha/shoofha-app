import json
from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy import select, func

from ...core.database import get_db
from ...models.category import Category
from ...schemas.category import CategoryResponse

router = APIRouter(prefix="/categories", tags=["التصنيفات"])


@router.get("", response_model=list[CategoryResponse])
async def list_categories(db: AsyncSession = Depends(get_db)):
    result = await db.execute(
        select(Category).where(Category.is_active == True).order_by(Category.sort_order)
    )
    categories = result.scalars().all()
    responses = []
    for c in categories:
        subs = json.loads(c.subcategories) if c.subcategories else []
        responses.append(CategoryResponse(
            id=c.id, name=c.name, name_ar=c.name_ar, slug=c.slug,
            icon=c.icon, color=c.color, subcategories=subs,
        ))
    return responses


@router.get("/{slug}", response_model=CategoryResponse)
async def get_category(slug: str, db: AsyncSession = Depends(get_db)):
    result = await db.execute(select(Category).where(Category.slug == slug))
    c = result.scalar_one_or_none()
    if not c:
        raise HTTPException(status_code=404, detail="التصنيف غير موجود")
    subs = json.loads(c.subcategories) if c.subcategories else []
    return CategoryResponse(
        id=c.id, name=c.name, name_ar=c.name_ar, slug=c.slug,
        icon=c.icon, color=c.color, subcategories=subs,
    )


@router.post("/seed")
async def seed_categories(db: AsyncSession = Depends(get_db)):
    count = await db.execute(select(func.count()).select_from(Category))
    if (count.scalar() or 0) > 0:
        return {"message": "التصنيفات موجودة مسبقاً"}

    defaults = [
        ("furniture", "أثاث ومفروشات", "chair_outlined", "5D4037",
         ["كنب", "طاولات", "إضاءة", "ديكور"]),
        ("food", "طعام ومشروبات", "restaurant_menu", "BF360C",
         ["مطاعم", "كافيهات", "حلويات", "توصيل"]),
        ("fashion", "موضة وأزياء", "checkroom_outlined", "880E4F",
         ["رجالي", "نسائي", "أطفال", "أحذية", "إكسسوارات"]),
        ("tech", "إلكترونيات", "devices_other", "1B2757",
         ["موبايلات", "لابتوبات", "إكسسوارات", "ألعاب"]),
        ("beauty", "جمال وعناية", "brush_outlined", "8C3FAF",
         ["مكياج", "عطور", "شعر", "بشرة"]),
        ("gifts", "هدايا ومناسبات", "card_giftcard_outlined", "3D155F",
         ["أعراس", "أعياد ميلاد", "مناسبات", "تغليف"]),
    ]

    for i, (slug, name_ar, icon, color, subs) in enumerate(defaults):
        cat = Category(
            name=slug,
            name_ar=name_ar,
            slug=slug,
            icon=icon,
            color=color,
            sort_order=i,
            subcategories=json.dumps(subs, ensure_ascii=False),
        )
        db.add(cat)

    return {"message": "تم إنشاء 6 تصنيفات بنجاح"}
