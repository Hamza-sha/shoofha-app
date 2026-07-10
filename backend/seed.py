"""
Seed Script — يملي قاعدة البيانات ببيانات تجريبية
===================================================
Run: python seed.py
"""

import asyncio
import json
import uuid
from datetime import datetime, timezone

from app.core.database import engine, async_session, Base
from app.core.security import hash_password
from app.core.config import get_settings
from app.models.user import User
from app.models.store import Store, StoreFollow
from app.models.product import Product
from app.models.category import Category
from app.models.reel import Reel


async def seed():
    # Create tables
    async with engine.begin() as conn:
        await conn.run_sync(Base.metadata.drop_all)
        await conn.run_sync(Base.metadata.create_all)

    async with async_session() as db:
        # ======================== CATEGORIES ========================
        categories_data = [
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
            ("education", "تعليم وتدريب", "school_outlined", "1565C0",
             ["دورات", "كتب", "تعليم أونلاين", "لغات", "تدريب مهني"]),
            ("health", "صحة وطب", "local_hospital_outlined", "C62828",
             ["عيادات", "صيدليات", "مستلزمات طبية", "رعاية منزلية", "تغذية"]),
            ("tourism", "سياحة وسفر", "flight_outlined", "00838F",
             ["فنادق", "رحلات", "تذاكر طيران", "سيارات", "جولات سياحية"]),
            ("services", "خدمات", "build_outlined", "4E342E",
             ["صيانة", "تنظيف", "نقل", "توصيل", "تصميم"]),
            ("sports", "رياضة ولياقة", "fitness_center_outlined", "2E7D32",
             ["أندية", "معدات رياضية", "ملابس رياضية", "مكملات", "يوغا"]),
            ("automotive", "سيارات ومركبات", "directions_car_outlined", "37474F",
             ["قطع غيار", "صيانة", "إكسسوارات سيارات", "تأمين", "غسيل"]),
            ("kids", "أطفال وأمومة", "child_care_outlined", "AD1457",
             ["ألعاب", "ملابس أطفال", "مستلزمات أطفال", "حضانات", "تعليم أطفال"]),
            ("realestate", "عقارات", "apartment_outlined", "455A64",
             ["شقق", "فلل", "أراضي", "إيجار", "استثمار"]),
            ("pets", "حيوانات أليفة", "pets_outlined", "6A1B9A",
             ["طعام حيوانات", "إكسسوارات", "بيطري", "تبني", "تدريب"]),
            ("digital", "خدمات رقمية", "computer_outlined", "0277BD",
             ["برمجة", "تصميم جرافيك", "تسويق رقمي", "استشارات", "محتوى"]),
            ("books", "كتب وقرطاسية", "menu_book_outlined", "2E7D32",
             ["روايات وقصص", "كتب تعليمية", "مستلزمات مكتبية", "قرطاسية مدرسية", "دفاتر وتخطيط"]),
            ("handmade", "صناعة يدوية وحرف", "gesture_outlined", "E65100",
             ["كروشيه وحياكة", "أعمال خشبية", "خزف وفخار", "مجوهرات يدوية", "لوحات وفنون"]),
            ("appliances", "أجهزة منزلية", "kitchen_outlined", "558B2F",
             ["أجهزة مطبخ", "مكنسة كهربائية", "مكيفات", "غسالات", "أجهزة ذكية"]),
            ("grocery", "سوبرماركت وبقالة", "local_grocery_store_outlined", "00695C",
             ["فواكه وخضار", "ألبان وأجبان", "سناكس وحلويات", "مشروبات", "معلبات"]),
        ]


        for i, (slug, name_ar, icon, color, subs) in enumerate(categories_data):
            db.add(Category(
                name=slug, name_ar=name_ar, slug=slug,
                icon=icon, color=color, sort_order=i,
                subcategories=json.dumps(subs, ensure_ascii=False),
            ))

        # ======================== USERS ========================
        users = []
        users_data = [
            ("أحمد محمد", "+962791234567", "ahmed@test.com"),
            ("سارة علي", "+962792345678", "sara@test.com"),
            ("محمد خالد", "+962793456789", "mohammad@test.com"),
            ("نور حسن", "+962794567890", "noor@test.com"),
        ]
        for name, phone, email in users_data:
            u = User(
                phone=phone, name=name, email=email,
                password_hash=hash_password("123456"),
                is_verified=True,
                role="merchant",
                interests=json.dumps(["fashion", "food", "tech"]),
            )
            db.add(u)
            users.append(u)

        await db.flush()

        # ======================== STORES ========================
        stores_data = [
            (users[0].id, "Coffee Mood", "coffee-mood", "كافيه متخصص بالقهوة المختصة", "food", 31.95, 35.93),
            (users[1].id, "Style Hub", "style-hub", "ملابس عصرية رجالي ونسائي", "fashion", 31.96, 35.94),
            (users[2].id, "Tech Corner", "tech-corner", "أحدث الأجهزة الإلكترونية", "tech", 31.97, 35.95),
            (users[3].id, "Rose Home", "rose-home", "أثاث وديكورات عصرية", "furniture", 31.94, 35.92),
        ]

        stores = []
        for owner_id, name, slug, desc, cat, lat, lng in stores_data:
            s = Store(
                owner_id=owner_id, name=name, slug=slug,
                description=desc, category=cat,
                rating=round(4.0 + (hash(name) % 10) / 10, 1),
                rating_count=(hash(name) % 50) + 10,
                latitude=lat, longitude=lng,
                is_active=True, is_featured=True,
                verification_status="approved",
            )
            db.add(s)
            stores.append(s)

        await db.flush()

        # ======================== PRODUCTS ========================
        products_data = [
            # Coffee Mood
            (stores[0].id, "لاتيه بالبندق", "قهوة اسبريسو مع حليب وبندق", 3.25, None, "food", "كافيهات"),
            (stores[0].id, "سبانيش لاتيه", "مزيج قهوة غني مع حليب مكثّف", 3.75, 2.99, "food", "كافيهات"),
            (stores[0].id, "كولد برو", "قهوة كولد برو منعشة ومركزة", 3.00, None, "food", "كافيهات"),
            (stores[0].id, "كيك الشوكولا", "كيك شوكولا بلجيكية فاخرة", 5.50, 4.50, "food", "حلويات"),
            # Style Hub
            (stores[1].id, "قميص كلاسيكي", "قميص قطن 100% بقصة عصرية", 25.0, 19.99, "fashion", "رجالي"),
            (stores[1].id, "فستان سهرة", "فستان أنيق للمناسبات", 85.0, None, "fashion", "نسائي"),
            (stores[1].id, "حذاء رياضي", "حذاء مريح للرياضة واليومي", 45.0, 35.0, "fashion", "أحذية"),
            (stores[1].id, "حقيبة جلدية", "حقيبة جلد طبيعي يدوية الصنع", 65.0, None, "fashion", "إكسسوارات"),
            # Tech Corner
            (stores[2].id, "سماعة بلوتوث", "سماعة لاسلكية بصوت عالي الجودة", 35.0, 28.0, "tech", "إكسسوارات"),
            (stores[2].id, "شاحن سريع", "شاحن 65W يدعم كل الأجهزة", 15.0, None, "tech", "إكسسوارات"),
            (stores[2].id, "كفر موبايل", "كفر حماية شفاف مقاوم للصدمات", 8.0, 5.99, "tech", "موبايلات"),
            # Rose Home
            (stores[3].id, "كنب تركي 3 مقاعد", "كنب مريح بتصميم عصري", 450.0, 380.0, "furniture", "كنب"),
            (stores[3].id, "طاولة قهوة خشبية", "طاولة من خشب الزان الطبيعي", 120.0, None, "furniture", "طاولات"),
            (stores[3].id, "إضاءة LED معلقة", "إضاءة ديكور عصرية", 35.0, 29.0, "furniture", "إضاءة"),
        ]

        for store_id, name, desc, price, discount, cat, subcat in products_data:
            db.add(Product(
                store_id=store_id, name=name, description=desc,
                price=price, discount_price=discount,
                category=cat, subcategory=subcat,
                stock=50, is_active=True,
            ))

        # ======================== REELS ========================
        video_urls = [
            "https://flutter.github.io/assets-for-api-docs/assets/videos/bee.mp4",
            "https://flutter.github.io/assets-for-api-docs/assets/videos/butterfly.mp4",
        ]
        reels_data = [
            (stores[0].id, "خصم على المشروبات الباردة ❄️", "لفترة محدودة!", 1200, 240, 9100),
            (stores[0].id, "سبانيش لاتيه الجديد ☕", "نكهة قوية", 860, 180, 6400),
            (stores[1].id, "تخفيضات نهاية الموسم 🔥", "خصم لغاية 50%", 2100, 450, 15000),
            (stores[1].id, "وصلنا تشكيلة جديدة 👗", "ملابس صيفية", 980, 200, 7200),
            (stores[2].id, "عروض سماعات وباور بانك", "أسعار خاصة", 540, 90, 4100),
            (stores[2].id, "أحدث الموبايلات 📱", "مع ضمان سنة", 1500, 310, 11000),
            (stores[3].id, "كنب تركي جديد 🛋️", "تصاميم عصرية", 740, 130, 5200),
            (stores[3].id, "ديكورات مودرن ✨", "حوّل بيتك", 610, 115, 4600),
        ]

        for i, (store_id, title, subtitle, likes, saves, views) in enumerate(reels_data):
            db.add(Reel(
                store_id=store_id, title=title, subtitle=subtitle,
                video_url=video_urls[i % 2],
                likes_count=likes, saves_count=saves, views_count=views,
            ))

        # ======================== FOLLOWS ========================
        # Users follow each other's stores
        for i, user in enumerate(users):
            for j, store in enumerate(stores):
                if i != j:
                    db.add(StoreFollow(user_id=user.id, store_id=store.id))

        # ======================== ADMIN ========================
        settings = get_settings()
        admin_user = User(
            phone=settings.admin_phone,
            name="Shoofha Admin",
            email=settings.admin_email,
            password_hash=hash_password(settings.admin_password),
            is_verified=True,
            role="admin",
        )
        db.add(admin_user)

        await db.commit()
        print("✅ تم إنشاء البيانات التجريبية بنجاح!")
        print(f"   👤 {len(users)} مستخدمين")
        print(f"   🏪 {len(stores)} متاجر")
        print(f"   📦 {len(products_data)} منتجات")
        print(f"   🎬 {len(reels_data)} ريلز")
        print(f"   📂 6 تصنيفات")
        print(f"   🔐 1 أدمن")
        print(f"\n   🔑 كلمة مرور المستخدمين: 123456")
        print(f"   🔑 كلمة مرور الأدمن: (من ملف .env)")
        print(f"   📧 إيميل الأدمن: {settings.admin_email}")
        print(f"   📱 أرقام الهواتف:")
        for u in users_data:
            print(f"      {u[0]}: {u[1]}")
        print(f"      Shoofha Admin: {settings.admin_phone}")


if __name__ == "__main__":
    asyncio.run(seed())
