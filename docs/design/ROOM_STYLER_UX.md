# Shoofha Room Styler — Detailed UX Specification

## Overview
Shoofha Room Styler brings interior design coordination and home decor curation into a unified interactive studio. Users can experiment with room layouts, select color palettes and aesthetic styles, input spatial dimensions, build decor mood boards, and purchase coordinated room bundles.

---

## 1. Room Styler Workflow

```mermaid
graph LR
    A[Room Type Selection] --> B[Photo Upload or Template]
    B --> C[Dimensions & Style Preferences]
    C --> D[Curated Product Recommendations]
    D --> E[Interactive Mood Board Arrangement]
    E --> F[Room Bundle Review & Cart Purchase]
```

### 1.1 Supported Room Types
- Living Room (`غرفة المعيشة`)
- Bedroom (`غرفة النوم`)
- Kitchen & Dining (`المطبخ والسفرة`)
- Home Office (`المكتب المنزلي`)
- Balcony & Outdoor (`الترس والحديقة`)
- Children's Room (`غرفة الأطفال`)

### 1.2 Aesthetic Style Presets
- Modern Minimalist (`مودرن بسيط`)
- Classic Luxury (`كلاسيك فاخر`)
- Scandinavian Warm (`سكاندينافي دافئ`)
- Bohemian Chic (`بوهيمي مبهج`)
- Industrial Raw (`صناعي عصري`)

---

## 2. Dimensional vs. Aesthetic Compatibility UX

To prevent misleading users regarding physical space fit, Shoofha Room Styler explicitly separates aesthetic matching from dimensional compatibility:

### 2.1 Aesthetic Compatibility
Evaluates color harmony, wood tone matching, and design style alignment:
- *"توافق طراز الديكور: 96% — تناسق الخشب الدافئ مع الألوان الترابية"*

### 2.2 Dimensional Compatibility
Evaluates product dimensions (Width × Depth × Height) against user-entered room dimensions:
- **Pass State:** `"يتناسب بشكل ممتاز مع أبعاد الجدار المحدد (3.5 م)"`
- **Warning State:** `"تنبيه الأبعاد: قد يبرز الأريكة عن حدود الجدار بـ 20 سم"`
- **Unknown State:** `"الأبعاد غير مكتملة — أضف عمق الغرفة للتحقق من الممر"`

---

## 3. Room Bundle Curation & Cart Checkout

Users can group selected furniture and decor items into a unified room bundle project:
- **Save Project:** `حفظ مشروع الديكور` (Stores local project configuration).
- **Bundle Cart Addition:** Reviews individual items with checkboxes, enabling users to exclude items they already own before adding the remaining bundle items to their cart.
