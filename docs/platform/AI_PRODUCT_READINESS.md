# Product AI-Readiness (Correction 4)

Try-on cannot work reliably on arbitrary seller photos. Each wearable product carries an
AI-readiness assessment; the "جرّبها عليك" CTA appears ONLY when the product is `Ready`.

## Garment data contract (required ★ / recommended ☆)
★ product_kind (apparel), ★ garment_category (top/bottom/dress/outerwear/…), ★ clothing_layer
(base/mid/outer), ★ front_garment_image, ★ clean_or_removable_background, ★ size_chart,
★ available_sizes, ★ color · ☆ target_body_type, ☆ fit_type (slim/regular/oversized/relaxed),
☆ material, ☆ stretch_level, ☆ back_image, ☆ side_image.

## AIReadinessStatus
`Ready | PartiallyReady | NotReady | Processing | Rejected` — with explicit machine reasons.

| Status | Meaning | Try-On CTA |
|---|---|---|
| Ready | all ★ present + image passed quality/segmentation | shown |
| PartiallyReady | size guidance possible, try-on not (e.g. missing back image for layering) | size only, no try-on |
| Processing | readiness/segmentation job running | "قيد التجهيز" |
| NotReady | missing ★ data | hidden + seller guidance |
| Rejected | fails hard rules (unsupported category, garment obscured by model, background inseparable) | hidden |

## Reason codes (returned, not hidden)
`missing_size_chart, unsupported_garment_category, image_quality_too_low, garment_obscured_by_model,
background_not_separable, incompatible_layering, missing_front_image, low_resolution`.

## Entity (added in AI Checkpoint 3)
```
ProductAiReadiness
  ProductId PK/FK
  Status, GarmentCategory?, ClothingLayer?, FitType?, Material?, StretchLevel?
  HasSizeChart bool, FrontImageAssetId?, BackImageAssetId?, SideImageAssetId?
  SegmentationAssetId?  (background-removed garment, derived)
  Reasons jsonb, LastAssessedAt, RowVersion
```

## Flow
On product create/update for apparel: enqueue an AI-readiness job → Python assesses image
quality + attempts background segmentation → sets Status + Reasons. `GET /products/{id}/ai-readiness`
returns it; the product-detail CTA resolver consults it (see category intelligence). Never show
try-on for `NotReady/Rejected/PartiallyReady`.
