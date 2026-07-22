# Shoofha Kitchen Studio — Detailed UX Specification

## Overview
Shoofha Kitchen Studio elevates food and grocery commerce from static item listings into an interactive, culinary-driven experience. It allows users to simulate recipes, adjust serving sizes and ingredient brands, swap out allergens or unwanted items, and batch-add complete recipe ingredient packages to their cart with full price transparency.

---

## 1. Recipe Simulation & Customization Engine

### 1.1 Recipe Categories
Curated interactive dish simulations:
- **Italian & Western:** Pizza, Pasta, Gourmet Burgers.
- **Middle Eastern & Traditional:** Mansaf, Kabsa, Grills.
- **Healthy & Breakfast:** Avocado Toast, Oat Bowls, Salads.
- **Bakery & Desserts:** Chocolate Cake, Pancakes, Kunafeh.

### 1.2 Interactive Controls & Toggles
- **Serving Size Selector:** Dynamic `1` to `12` persons multiplier. Automatically updates ingredient weights and total estimated package price.
- **Dietary & Lifestyle Swaps:**
  - Vegan / Vegetarian toggle (e.g. replaces beef patty with plant-based alternative).
  - Gluten-free alternative toggle (e.g. swaps regular pasta for quinoa pasta).
  - Dairy-free toggle (e.g. substitutes almond milk for whole milk).
- **Spice Level Control:** Mild (`هادئ`), Medium (`متوسط`), Hot (`حار جداً`).
- **Budget Tier Selection:** Standard Brands (`اقتصادي`), Preferred Brands (`ممتاز`), Organic / Gourmet (`عضوي / فاخر`).

---

## 2. Interactive Recipe Step-Through
- **Visual Dish Evolution:** Multi-layered visual canvas showing dish assembly step-by-step as ingredients are toggled or added.
- **Prep & Cooking Timer:** Highlights total preparation time (`وقت التحضير: 25 دقيقة`) and skill level (`مستوى الصعوبة: متوسط`).

---

## 3. "Add All Ingredients to Cart" Review Sheet

Before items enter the user's cart, a comprehensive review sheet slides up:

```
+-------------------------------------------------------------+
|  مقادير بيتزا الببروني الخاصة (4 أشخاص)                        |
|                                                             |
|  [x] طحين فاخر 1 كغم                    1.20 JOD  (المفضلة) |
|  [x] جبنة موزاريلا مبشورة 400غ          2.50 JOD  (تغيير)   |
|  [x] صلصة بيتزا إيطالية 300غ            1.10 JOD            |
|  [ ] فلفل حار (تم استبعاده بناءً لطلبك) --                  |
|                                                             |
|  المجموع التقديري: 4.80 JOD (3 مواد مختارة)                  |
|                                                             |
|  [ إدخال جميع المقادير المختارة للسلة ]                        |
+-------------------------------------------------------------+
```

### 3.1 Cart Sheet Safeguards
- **Zero Hidden Items:** Items explicitly deselected by the user are excluded from the cart payload.
- **Out-of-Stock Substitutes:** If a specific ingredient brand is unavailable, a prominent substitute chip displays alternative choices.
- **Backend Price Authority:** Emphasizes that server cart total is authoritative (`السعر النهائي يتم تأكيده في السلة`).

---

## 4. Kitchen Preference Profile UI
Users can store global cooking preferences:
- Dietary Restrictions: Vegan, Vegetarian, Halal, Keto.
- Allergen Callouts: Nuts, Dairy, Eggs, Shellfish, Soy, Wheat.
- Equipment Available: Air Fryer, Blender, Oven, Espresso Machine.
- **Medical Disclaimer:**
  - *"تنبيه صحي: المعلومات الغذائية للمنتجات مأخوذة من بطاقات العلامات التجارية — يُرجى قراءة الملصق التجاري قبل الاستهلاك في حالات الحساسية الشديدة."*
