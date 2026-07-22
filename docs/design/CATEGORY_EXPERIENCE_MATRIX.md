# Category Experience Matrix

## Overview
Shoofha rejects the generic approach of rendering every commercial category as an identical product grid. Each product and venue category represents a distinct decision journey, user objective, and interactive requirement. This matrix maps all 10 Shoofha categories to their domain-specific experiences, CTAs, backend capability boundaries, and UI presentation patterns.

---

## Category Experience Breakdown

### 1. Fashion, Clothing, Shoes & Accessories
- **User Goal:** Evaluate fit, drape, style compatibility, and sizing confidence before purchasing.
- **Content Type:** High-resolution lookbook images, 4:5 fashion video reels, size charts, color swatches.
- **Primary CTA:** `جرب على جسمك (Shoofha Fitting Room)` / `اختر القياس المناسب`
- **Secondary CTA:** `إضافة الإطلالة الكاملة للسلة` / `حفظ الإطلالة`
- **Decision Factors:** Fit, body shape match, fabric composition, color matching skin tone, brand sizing variance.
- **Recommended Screen Pattern:** Visual Fitting Room (Mode A: Quick Body Profile, Mode B: Try It On You photo preview).
- **Backend Support:** Product catalog, standard size variants (`S/M/L/XL`), color variants.
- **Unsupported Backend Needs:** Real 3D avatar generation, AI image-to-image virtual try-on model execution.
- **Prototype Components:** `TryItOnYouWizard`, `BodyProfileVisualizer`, `SkinTonePaletteSelector`.
- **Production Components:** Size variant selector, color swatch picker, product gallery carousel.
- **Accessibility:** Text alternatives for color swatches; high contrast size badges.
- **Arabic Copy:** "جرب المقاس التقريبي", "إحساس الملاءمة", "احفظ هذه الإطلالة".
- **States:** Shimmer outfit skeleton, empty fitting history, sizing error fallback.

---

### 2. Food, Grocery, Recipes & Cooking
- **User Goal:** Discover recipes, customize ingredients, adjust serving sizes, and order complete ingredient bundles seamlessly.
- **Content Type:** Step-by-step recipe steps, ingredient lists, dietary badges, prep time indicators.
- **Primary CTA:** `استكشف المقادير في المطبخ (Kitchen Studio)` / `إضافة كافة المقادير للسلة`
- **Secondary CTA:** `تعديل المكونات والبدائل` / `حفظ الوصفة`
- **Decision Factors:** Dietary restrictions (vegan, halal, gluten-free), spice level, budget, prep time.
- **Recommended Screen Pattern:** Interactive Recipe Studio with ingredient toggle rail and cart review sheet.
- **Backend Support:** Multi-item cart insertion, product catalog items.
- **Unsupported Backend Needs:** Dynamic recipe ingredient auto-scaling endpoint, dietary conflict solver API.
- **Prototype Components:** `RecipeIngredientStepper`, `KitchenPreferenceSheet`, `IngredientSubstituteModal`.
- **Production Components:** Multi-select ingredient review sheet, cart bundle payload composer.
- **Accessibility:** Explicit allergy warning callouts (Screen reader high priority alert).
- **Arabic Copy:** "مطبخ شوفها", "أضف كافة المقادير", "استبدال المكونات الداكنة".
- **States:** Interactive cooking step shimmers, out-of-stock ingredient replacement prompts.

---

### 3. Home, Furniture & Decor
- **User Goal:** Visualize room styling, coordinate furniture aesthetics, and verify dimension fit.
- **Content Type:** Mood boards, room templates, dimensional diagrams, material textures.
- **Primary CTA:** `تنسيق الغرفة (Room Styler)` / `شراء حزمة الغرفة`
- **Secondary CTA:** `إضافة لوحة الأفكار` / `معاينة الأبعاد`
- **Decision Factors:** Dimensions (length/width/height), style matching (modern, classic, bohemian), material durability.
- **Recommended Screen Pattern:** Room Styler Canvas with interactive product overlay and dimension compatibility cards.
- **Backend Support:** Product catalog, store profiles.
- **Unsupported Backend Needs:** AR room spatial scanning, automated room mesh 3D rendering.
- **Prototype Components:** `RoomStylerCanvas`, `MoodBoardGrid`, `DimensionCheckerBadge`.
- **Production Components:** Room bundle item list, furniture spec table.
- **Accessibility:** Text descriptions for room color schemes and spatial placement notes.
- **Arabic Copy:** "مصمم الغرف", "حزمة التنسيق الكاملة", "تحقق من المساحة".
- **States:** Dimensional warning badges ("قد لا يناسب المساحة الصغرى"), empty project canvas.

---

### 4. Beauty, Cosmetics, Skincare & Perfume
- **User Goal:** Find exact skin tone matches, personalized skincare routines, and fragrance personality fits.
- **Content Type:** Swatch grid, ingredient callouts, skin type filter tags, shade comparison slider.
- **Primary CTA:** `مطابقة البشرة والروتين (Beauty Match)` / `اختيار الدرجة`
- **Secondary CTA:** `إضافة الروتين الكامل للسلة` / `مقارنة الدرجات`
- **Decision Factors:** Skin type (dry, oily, sensitive), undertone, cruelty-free certification, scent notes (top/heart/base).
- **Recommended Screen Pattern:** Shade Finder Matrix & Skincare Routine Stack.
- **Backend Support:** Product variants, category tagging.
- **Unsupported Backend Needs:** Facial skin diagnostic AI API.
- **Prototype Components:** `ShadeFinderSlider`, `RoutineStepBuilder`, `FragrancePyramidWidget`.
- **Production Components:** Variant swatch selection, ingredient list modal.
- **Accessibility:** Explicit color name labels alongside color swatches for color-blind users.
- **Arabic Copy:** "مستشار التجميل", "طابق درجة بشرتك", "روتين العناية المتكامل".
- **States:** Shade out-of-stock banner, sensitivity warning disclaimers.

---

### 5. Electronics, Gadgets & Technology
- **User Goal:** Compare technical specifications side-by-side, evaluate value for money, and confirm compatibility.
- **Content Type:** Technical spec matrix, comparison tables, benchmark scores, accessory bundles.
- **Primary CTA:** `مقارنة المواصفات (Smart Compare)` / `أضف للسلة`
- **Secondary CTA:** `إضافة الملحقات الموصى بها` / `مقارنة مع بديل`
- **Decision Factors:** Processor, RAM, battery capacity, warranty terms, device compatibility, total package price.
- **Recommended Screen Pattern:** Side-by-side spec comparison lab with highlighted key differentiators.
- **Backend Support:** Technical specs catalog fields, product pricing.
- **Unsupported Backend Needs:** Automated cross-brand spec comparison generator.
- **Prototype Components:** `SmartCompareMatrix`, `TechSpecHighlightCard`, `SetupPackageComposer`.
- **Production Components:** Comparison table drawer, accessory checkbox list.
- **Accessibility:** Structured tabular presentation with screen reader table headers (`TableHeader`).
- **Arabic Copy:** "مختبر المقارنة الذكي", "الأفضل لاستخدامك", "حزمة التجهيز الكاملة".
- **States:** "المواصفة غير متوفرة" fallback, incompatible accessory warning.

---

### 6. Vehicles & High-Consideration Listings
- **User Goal:** Inspect vehicle history, condition, financing estimates, and arrange in-person inspection or test drive.
- **Content Type:** 360/multi-angle photo gallery, condition report badges, mileage counter, vehicle specs.
- **Primary CTA:** `حجز موعد معاينة` / `التواصل مع المعرض`
- **Secondary CTA:** `حساب قسط التمويل التقديري` / `طلب قيادة تجريبية`
- **Decision Factors:** Mileage, accident history, inspection report, financing terms, seller reputation.
- **Recommended Screen Pattern:** High-Consideration Showcase with sticky lead/contact actions (NO instant cart CTA).
- **Backend Support:** Direct store messaging, phone contact, inquiry submission.
- **Unsupported Backend Needs:** Automated bank financing loan decision engine.
- **Prototype Components:** `FinancingCalculatorWidget`, `InspectionBookingModal`, `VehicleSpecSheet`.
- **Production Components:** Seller contact bottom sheet, photo gallery carousel, inquiry form.
- **Accessibility:** High contrast condition labels, clear phone number callouts.
- **Arabic Copy:** "معرض المركبات", "حساب القسط التقديري", "طلب حجز معاينة".
- **States:** "تم الحجز مؤقتاً" state, unavailable financing calculator fallback.

---

### 7. Services, Bookings, Transport & Mobility
- **User Goal:** Select service duration, staff member, date/time slot, and confirm appointment or ride.
- **Content Type:** Time slot picker grid, service package details, staff profile avatars, location map.
- **Primary CTA:** `حجز الخدمة الآن (Smart Booking)` / `اختيار الوقت`
- **Secondary CTA:** `تحديد الموقع والموعد` / `استفسار عن الخدمة`
- **Decision Factors:** Availability, staff expertise, pricing clarity, service duration, location distance.
- **Recommended Screen Pattern:** Time Slot & Service Configuration Flow.
- **Backend Support:** Store messaging, service listing products.
- **Unsupported Backend Needs:** Realtime driver dispatch engine, live calendar slot locking API.
- **Prototype Components:** `TimeSlotGridPicker`, `ServiceStaffSelector`, `BookingSummaryCard`.
- **Production Components:** Service description card, booking inquiry form.
- **Accessibility:** Screen-reader accessible date-picker controls and time slot status announcements.
- **Arabic Copy:** "نظام الحجز الذكي", "اختر الموعد المناسب", "تأكيد الطلب".
- **States:** "الموعد غير متاح" badge, booking pending confirmation banner.

---

### 8. Cafes, Restaurants, Hotels, Venues & Experiences
- **User Goal:** Explore venue atmosphere, view menus, check live availability, and reserve a table or visit.
- **Content Type:** Atmospheric video reels, digital menu highlights, opening hours, amenity badges, directions.
- **Primary CTA:** `حجز طاولة / زيارة المكان` / `عرض المنيو الرقمي`
- **Secondary CTA:** `الاتجاهات عبر الخريطة` / `الاتصال بالمكان`
- **Decision Factors:** Ambiance, outdoor seating, parking availability, dietary options, price range.
- **Recommended Screen Pattern:** Experience Hub with atmosphere-first media headers and action quick-bar.
- **Backend Support:** Merchant profile, location coordinates, contact details, menu catalog.
- **Unsupported Backend Needs:** Realtime table reservation lock server.
- **Prototype Components:** `AmbianceMediaHeader`, `VenueReservationSheet`, `MenuHighlightGrid`.
- **Production Components:** Direct map directions launcher, store phone caller, menu view.
- **Accessibility:** Clearly labeled opening hours status ("مفتوح الآن" vs "مغلق").
- **Arabic Copy:** "تجربة المكان", "حجز طاولة", "تصفح المنيو الرقمي".
- **States:** Closed now indicator, fully booked table notice.

---

### 9. Gifts & Occasions
- **User Goal:** Find curated gift bundles based on occasion, recipient, and budget with gift wrapping options.
- **Content Type:** Gift bundle cards, packaging selector preview, greeting card text editor.
- **Primary CTA:** `مكتشف الهدايا (Gift Finder)` / `تغليف وإضافة للسلة`
- **Secondary CTA:** `كتابة بطاقة معايدة` / `تخصيص الحزمة`
- **Decision Factors:** Recipient relationship, occasion (birthday, graduation, wedding), budget, delivery speed.
- **Recommended Screen Pattern:** Gift Finder Wizard & Wrapping Studio.
- **Backend Support:** Multi-item cart checkout, special instructions field.
- **Unsupported Backend Needs:** Recipient surprise delivery identity mask server logic.
- **Prototype Components:** `GiftWizardQuestions`, `WrappingPreviewCard`, `GreetingCardEditor`.
- **Production Components:** Gift packaging options selector, cart order notes.
- **Accessibility:** Text input field descriptors for custom card messages.
- **Arabic Copy:** "مكتشف الهدايا الذكي", "اختر تغليف الهدية", "أضف رسالة معايدة".
- **States:** Card character limit counter, express delivery availability badge.

---

### 10. Daily Needs & General Commerce
- **User Goal:** Fast reordering, household essentials restock, and quick cart assembly for everyday items.
- **Content Type:** Compact item list cards, quick increment buttons (`+`/`-`), frequent buy tags.
- **Primary CTA:** `شراء مرة أخرى (Reorder)` / `إضافة سريعة`
- **Secondary CTA:** `إضافة لقائمة التكرار الشهري` / `حفظ في المفضلة`
- **Decision Factors:** In-stock status, fast delivery window, bulk discount savings.
- **Recommended Screen Pattern:** High-density Quick Add Grid & Reorder Hub.
- **Backend Support:** Order history, cart management, saved items.
- **Unsupported Backend Needs:** Predictive household pantry depletion engine.
- **Prototype Components:** `ReorderQuickBar`, `EssentialsFrequencyBadge`.
- **Production Components:** Immediate cart quantity modifier buttons, order repeat launcher.
- **Accessibility:** Large, easily tappable `+` and `-` touch target regions (48px).
- **Arabic Copy:** "احتياجاتك اليومية", "إعادة الطلب السريع", "إضافة سريعة للسلة".
- **States:** Out of stock badge with "أبلغني عند التوفر" toggle.
