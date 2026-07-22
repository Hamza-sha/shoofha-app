# Shoofha Fitting Room — Detailed UX Specification

## Overview
The Shoofha Fitting Room provides a category-defining fashion experience for apparel, footwear, and accessories. It combines an accessible body profile calculator (Mode A) with a privacy-centric photo try-on workflow (Mode B), empowering users to evaluate garment fit, proportions, and style confidence while adhering strictly to frontend prototype safety boundaries.

---

## Mode A — Quick Body Profile UX

### 1. User Inputs & Physical Parameters
Users configure their approximate body profile using fluid sliders and visual selector chips:
- **Height:** `140 cm` – `210 cm` (default `175 cm`)
- **Weight:** `40 kg` – `150 kg` (default `72 kg`)
- **Age Range:** `16` – `70+`
- **Body Shape Selection:**
  - Hourglass (`ساعة رملية`)
  - Rectangle (`مستطيل / متناسق`)
  - Inverted Triangle (`مثلث مقلوب`)
  - Pear (`كمثرى`)
  - Oval (`بيضاوي`)
- **Fit Preference:** Fitted (`ضيق/مجسم`), Regular (`معتدل`), Relaxed / Oversized (`فضفاض`).
- **Usual Clothing Size:** `XS`, `S`, `M`, `L`, `XL`, `XXL`, `3XL`.
- **Shoe Size:** EUR `36` – `47`.

### 2. Human Body Representation Guidelines
- **Visual Style:** Elegant, modern, neutral human silhouette rendered with clean vector contours and subtle gradient shading.
- **Strict Constraints:**
  - NON-cartoonish and NON-childish.
  - NON-anatomically exaggerated and NON-sexualized.
  - Natural human proportions with inclusive body shape representations.
  - Dynamic visual updates as sliders move without sudden layout shifts.
- **Language & Disclaimer:** Explicitly labeled as an *approximate visual profile*:
  - *"الملف الرياضي التقديري للملاءمة — قد تختلف قياسات القصّة الحقيقية حسب العلامة التجارية والقماش."*

---

## Mode B — "Try It On You" Real Photo Try-On UX

### 1. Multi-Step Wizard Flow

```mermaid
graph TD
    A[Try-On Intro & Privacy Consent] --> B[Photo Capture Guidance]
    B --> C[Front Photo Upload / Selection]
    C --> D[Optional Side Photo Upload]
    D --> E[Pose & Lighting Validation Stage]
    E -->|Validation Pass| F[Garment Selection & Alignment]
    E -->|Validation Fail| G[Re-capture Assistance Prompt]
    G --> C
    F --> H[Interactive Processing Overlay]
    H --> I[Before / After Comparison Canvas]
    I --> J[Action: Save Look / Add Outfit to Cart / Delete Photos]
```

### 2. Privacy & Data Handling UX
- **User Control Panel:**
  - Explicit explanation of how images are processed.
  - Direct action: `حذف الصور المرفوقة فوراً` (Deletes uploaded local fixtures).
  - Clear guarantee: Images are NEVER publicly shared or visible to merchants.
- **Validation Stage Feedback:**
  - Real stage indicators (NO fake percentage counters):
    1. `التحقق من الإضاءة ووضوح الجسم` (Validating lighting & body visibility)
    2. `تجهيز قصة المنتج وحواف القماش` (Preparing garment cut & edges)
    3. `إنشاء المعاينة التفاعلية` (Generating interactive preview)
    4. `إنهاء تجهيز النتائج` (Finalizing result)

### 3. Comparison & Garment Preservation
- **Interactive Toggle:** Slider or tap-to-switch between "Original Photo" and "Try-On Result".
- **Garment Texture Integrity:** Preserves original fabric patterns, logos, and textures over the user's silhouette.
- **Confidence Rating:** Shows estimated fit confidence score (`مستوى ملاءمة ممتاز - 94%`) calculated from body shape vs. product cut parameters.

---

## Product Details Screen Integration

Supported CTA States on Fashion Items:
1. **Fully Supported:** Displays prominent primary CTA: `جرب على جسمك (Fitting Room)`.
2. **Partially Ready:** Displays `استكشف المقاس التقديري`.
3. **Not Supported:** Reverts to standard size guide table modal.
