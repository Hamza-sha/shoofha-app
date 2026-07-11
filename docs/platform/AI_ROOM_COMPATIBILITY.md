# Room Compatibility: Aesthetic vs Dimensional (Correction 5)

A room photo alone supports **aesthetic** recommendations, NOT guaranteed physical fit. The two
are separated and every recommendation states its dimensional verification state. Never claim
furniture physically fits when no scale info exists.

## A) Aesthetic compatibility (from photo alone)
Style, dominant colors, lighting mood, room purpose, visual harmony. Always computable from an
image. Drives the moodboard.

## B) Spatial compatibility (needs scale)
Available wall width, floor area, product dimensions, clearance, door/walking-path constraints.
Requires at least one real dimension or reference.

## Optional/required room inputs
`room_width, room_length, wall_width, ceiling_height, target_zone_dims, known_reference_object`
(e.g. "a standard door = 2.0 m" for rough scaling) · future: AR measurement.

## Dimensional verification states (per recommendation)
- `visual_high` — aesthetic match strong (always available).
- `dimensional_verified` — product dimensions fit provided/derived space with clearance.
- `dimensional_unverified` — no scale data; fit NOT guaranteed (default when only a photo exists).

Every recommendation card shows aesthetic strength AND one of the three dimensional states. A
`dimensional_unverified` card explicitly says fit is not guaranteed and invites the user to add
room dimensions to verify.

## Entities (added in AI Checkpoint 5, Account-scoped)
```
RoomStyleProject
  Id, AccountId FK, CreatedByUserId, RoomType?, StyleMood?, Budget?, ColorMood?
  RoomWidthCm?, RoomLengthCm?, WallWidthCm?, CeilingHeightCm?, ReferenceObject?
  Status, CreatedAt/UpdatedAt
RoomStyleRecommendation
  Id, RoomStyleProjectId FK, ProductId FK
  AestheticScore, AestheticReasons jsonb (color/scale/purpose)
  DimensionalState (visual_high|dimensional_verified|dimensional_unverified)
  DimensionalNote?, Zone? (wall|floor|corner|desk|…), Rank
```

## Analysis output (Python)
`{ room_type, style_mood, dominant_colors[], lighting: {brightness, warmth},
   empty_zones[], suggested_categories[], source: "ai_inference|unavailable" }`.
Color extraction + brightness are fully real (k-means/stats); room-type/style via CLIP zero-shot,
cached by image hash. If analysis is unavailable, return `source: unavailable` — no fabricated moodboard.
