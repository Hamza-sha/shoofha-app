# Measurement Modes (Correction 2)

A single front-facing photo does NOT produce accurate body measurements. Pose landmarks are 2D
pixel positions — they are NOT physical circumferences. Two explicit modes; every result states
its confidence, sources, and limitations. High-confidence measurements are never silently inferred
from one uncalibrated image.

## Quick Mode
- Inputs: front image + height + weight (+ optional body-shape).
- Output: approximate visual proportions, broad size guidance.
- Confidence band: **low–medium**. `source: calibrated_estimation` only if height+weight present;
  otherwise `basic_rule_estimation`.
- Presentation: "توصية تقريبية" — never shown as exact measurement. Circumference fields returned
  as **ranges** (e.g. chest 96–104 cm), not single numbers.
- Use: fast preview + broad size suggestion.

## Calibrated Mode
- Inputs: front image + side image + height + weight + camera-position guidance + distance/posture
  validation (+ optional manual chest, waist, hip, inseam, shoulder).
- Output: stronger estimates; manual measurements, when provided, override estimates.
- Confidence band: **medium–high** (high only when manual measurements corroborate).
- Presentation: "توصية دقيقة" with the specific inputs used.
- Validation gates before accepting a calibrated result: subject fully in frame, roughly frontal,
  adequate distance, acceptable blur/lighting — else the mode degrades to Quick with a reason.

## Every measurement result must contain
```
{ "mode": "quick|calibrated",
  "source": "ai_inference|calibrated_estimation|basic_rule_estimation|unavailable",
  "confidence": 0.0-1.0, "confidence_band": "low|medium|high",
  "data_sources": ["front_photo","side_photo","height","weight","manual_chest",...],
  "measurements": { "chest_cm": {"min":96,"max":104,"estimate":100},
                    "waist_cm": {...}, ... },
  "limitations": ["single uncalibrated image → proportions approximate",
                  "no side image → depth not observed"],
  "size_recommendation": { "size":"L", "alt":"M", "is_approximate": true } }
```

## Non-negotiables
- Never present a Quick-Mode single-image result as exact.
- Always expose ranges where uncertainty exists.
- Always state whether the recommendation is approximate or calibrated.
- Manual measurements are truth and outrank vision estimates.
- Pose landmarks ≠ circumferences — never label a landmark-derived width as a measured circumference.
