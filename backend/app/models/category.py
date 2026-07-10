import json
import uuid
from sqlalchemy import String, Integer, Boolean
from sqlalchemy.orm import Mapped, mapped_column
from ..core.database import Base


class Category(Base):
    __tablename__ = "categories"

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=lambda: str(uuid.uuid4()))
    name: Mapped[str] = mapped_column(String(100), unique=True)
    name_ar: Mapped[str] = mapped_column(String(100))
    slug: Mapped[str] = mapped_column(String(100), unique=True, index=True)
    icon: Mapped[str | None] = mapped_column(String(50), nullable=True)  # Material icon name
    color: Mapped[str | None] = mapped_column(String(10), nullable=True)  # Hex color
    sort_order: Mapped[int] = mapped_column(Integer, default=0)
    is_active: Mapped[bool] = mapped_column(Boolean, default=True)
    subcategories: Mapped[str | None] = mapped_column(String(500), nullable=True)  # JSON array


SEED_CATEGORIES = [
    {"name": "fashion", "name_ar": "موضة وأزياء", "slug": "fashion",
     "icon": "checkroom_outlined", "color": "880E4F", "sort_order": 0,
     "subcategories": json.dumps(["رجالي", "نسائي", "أطفال", "أحذية", "إكسسوارات"], ensure_ascii=False)},
    {"name": "food", "name_ar": "طعام ومشروبات", "slug": "food",
     "icon": "restaurant_menu", "color": "BF360C", "sort_order": 1,
     "subcategories": json.dumps(["مطاعم", "كافيهات", "حلويات", "توصيل"], ensure_ascii=False)},
    {"name": "tech", "name_ar": "إلكترونيات", "slug": "tech",
     "icon": "devices_other", "color": "1B2757", "sort_order": 2,
     "subcategories": json.dumps(["موبايلات", "لابتوبات", "إكسسوارات", "ألعاب"], ensure_ascii=False)},
    {"name": "beauty", "name_ar": "جمال وعناية", "slug": "beauty",
     "icon": "brush_outlined", "color": "8C3FAF", "sort_order": 3,
     "subcategories": json.dumps(["مكياج", "عطور", "شعر", "بشرة"], ensure_ascii=False)},
    {"name": "furniture", "name_ar": "أثاث ومفروشات", "slug": "furniture",
     "icon": "chair_outlined", "color": "5D4037", "sort_order": 4,
     "subcategories": json.dumps(["كنب", "طاولات", "إضاءة", "ديكور"], ensure_ascii=False)},
    {"name": "gifts", "name_ar": "هدايا ومناسبات", "slug": "gifts",
     "icon": "card_giftcard_outlined", "color": "3D155F", "sort_order": 5,
     "subcategories": json.dumps(["أعراس", "أعياد ميلاد", "مناسبات", "تغليف"], ensure_ascii=False)},
    {"name": "education", "name_ar": "تعليم وتدريب", "slug": "education",
     "icon": "school_outlined", "color": "1565C0", "sort_order": 6,
     "subcategories": json.dumps(["دورات", "كتب", "تعليم أونلاين", "لغات", "تدريب مهني"], ensure_ascii=False)},
    {"name": "health", "name_ar": "صحة وطب", "slug": "health",
     "icon": "local_hospital_outlined", "color": "C62828", "sort_order": 7,
     "subcategories": json.dumps(["عيادات", "صيدليات", "مستلزمات طبية", "رعاية منزلية", "تغذية"], ensure_ascii=False)},
    {"name": "tourism", "name_ar": "سياحة وسفر", "slug": "tourism",
     "icon": "flight_outlined", "color": "00838F", "sort_order": 8,
     "subcategories": json.dumps(["فنادق", "رحلات", "تذاكر طيران", "سيارات", "جولات سياحية"], ensure_ascii=False)},
    {"name": "services", "name_ar": "خدمات", "slug": "services",
     "icon": "build_outlined", "color": "4E342E", "sort_order": 9,
     "subcategories": json.dumps(["صيانة", "تنظيف", "نقل", "توصيل", "تصميم"], ensure_ascii=False)},
    {"name": "sports", "name_ar": "رياضة ولياقة", "slug": "sports",
     "icon": "fitness_center_outlined", "color": "2E7D32", "sort_order": 10,
     "subcategories": json.dumps(["أندية", "معدات رياضية", "ملابس رياضية", "مكملات", "يوغا"], ensure_ascii=False)},
    {"name": "automotive", "name_ar": "سيارات ومركبات", "slug": "automotive",
     "icon": "directions_car_outlined", "color": "37474F", "sort_order": 11,
     "subcategories": json.dumps(["قطع غيار", "صيانة", "إكسسوارات سيارات", "تأمين", "غسيل"], ensure_ascii=False)},
    {"name": "kids", "name_ar": "أطفال وأمومة", "slug": "kids",
     "icon": "child_care_outlined", "color": "AD1457", "sort_order": 12,
     "subcategories": json.dumps(["ألعاب", "ملابس أطفال", "مستلزمات أطفال", "حضانات", "تعليم أطفال"], ensure_ascii=False)},
    {"name": "realestate", "name_ar": "عقارات", "slug": "realestate",
     "icon": "apartment_outlined", "color": "455A64", "sort_order": 13,
     "subcategories": json.dumps(["شقق", "فلل", "أراضي", "إيجار", "استثمار"], ensure_ascii=False)},
    {"name": "pets", "name_ar": "حيوانات أليفة", "slug": "pets",
     "icon": "pets_outlined", "color": "6A1B9A", "sort_order": 14,
     "subcategories": json.dumps(["طعام حيوانات", "إكسسوارات", "بيطري", "تبني", "تدريب"], ensure_ascii=False)},
    {"name": "digital", "name_ar": "خدمات رقمية", "slug": "digital",
     "icon": "computer_outlined", "color": "0277BD", "sort_order": 15,
     "subcategories": json.dumps(["برمجة", "تصميم جرافيك", "تسويق رقمي", "استشارات", "محتوى"], ensure_ascii=False)},
    {"name": "books", "name_ar": "كتب وقرطاسية", "slug": "books",
     "icon": "menu_book_outlined", "color": "2E7D32", "sort_order": 16,
     "subcategories": json.dumps(["روايات وقصص", "كتب تعليمية", "مستلزمات مكتبية", "قرطاسية مدرسية", "دفاتر وتخطيط"], ensure_ascii=False)},
    {"name": "handmade", "name_ar": "صناعة يدوية وحرف", "slug": "handmade",
     "icon": "gesture_outlined", "color": "E65100", "sort_order": 17,
     "subcategories": json.dumps(["كروشيه وحياكة", "أعمال خشبية", "خزف وفخار", "مجوهرات يدوية", "لوحات وفنون"], ensure_ascii=False)},
    {"name": "appliances", "name_ar": "أجهزة منزلية", "slug": "appliances",
     "icon": "kitchen_outlined", "color": "558B2F", "sort_order": 18,
     "subcategories": json.dumps(["أجهزة مطبخ", "مكنسة كهربائية", "مكيفات", "غسالات", "أجهزة ذكية"], ensure_ascii=False)},
    {"name": "grocery", "name_ar": "سوبرماركت وبقالة", "slug": "grocery",
     "icon": "local_grocery_store_outlined", "color": "00695C", "sort_order": 19,
     "subcategories": json.dumps(["فواكه وخضار", "ألبان وأجبان", "سناكس وحلويات", "مشروبات", "معلبات"], ensure_ascii=False)},
]

