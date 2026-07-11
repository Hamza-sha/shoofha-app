# Media Security & Lifecycle (Correction 7)

The future Upload foundation is **purpose-driven** and private-by-default. This governs AI media
and general product/store media alike.

## Media purposes
`body_private, room_private, tryon_result_private, saved_look_private, product_public,
store_public, verification_private`.
`*_private` → private R2 bucket/prefix, access only via signed short-lived URLs after ownership
check. `*_public` → public CDN URL. Default when unspecified = private.

## MediaAsset entity
```
MediaAsset
  Id, Purpose, OwnerType (user|account), OwnerId
  StorageKey, IsPublic, MimeType (from content), SizeBytes, Width?, Height?
  ConsentVersion? (for body/room), ProcessingPurpose?, RetentionStatus (active|pending_delete|deleted)
  DerivedFromAssetId?   (e.g. segmentation/pose/tryon result → source)
  CreatedAt, DeletedAt?
  INDEX(OwnerType, OwnerId), INDEX(DerivedFromAssetId)
```

## Upload controls (enforced server-side)
- Authentication + validated **User or Account** ownership (per purpose; body = user only).
- **MIME sniffed from actual file content**, not just the extension; both must agree.
- File-size limit + image dimension limit; reject oversized/oversampled.
- **EXIF/location metadata stripped** on ingest (privacy).
- Private-by-default; public only for `product_public/store_public`.
- Signed URLs for private assets, short TTL, re-check ownership on issue.

## Deletion & derived-asset policy
- Deleting a raw asset (e.g. `body_private` photo) marks it `pending_delete`, deletes the object
  from R2, and **cascades to all `DerivedFromAssetId` children** (PoseAnalysis, segmentation,
  try-on results embedding it) + purges their Redis/cache references.
- Account-scoped artifacts (SavedLook) that referenced a now-deleted user body asset move to a
  "source image removed" state — the raw/derived body media is gone; the account never retains it.
- Audit trail records the action (who/when/purpose) **without logging image content**.

## Consent
Body/room processing requires a current `ConsentRecord` (versioned). Uploading body media without
active consent is rejected. Consent withdrawal triggers the deletion policy above.

## Job/cache coupling
Any `AiJob` result that produced private derived media registers it as a `MediaAsset` with
`DerivedFromAssetId` set, so the deletion cascade and TTL/expiry are consistent across R2, DB, and Redis.
