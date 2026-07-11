# Unified Feed Contract

The feed mixes product reels, venue reels, vehicle listings, service promos, live shopping,
and transport promos without visual inconsistency or wrong CTAs. **Flutter never infers the
action from a visual category** — the backend returns the content type and the allowed
actions per item.

## Presentation abstraction (not a new mega-table)
Domain data stays in its own tables (Product, Listing, Reel, TransportService…). The feed
endpoint composes a `FeedItemDto` per item. This keeps domain integrity while giving the
client one consistent shape.

## FeedItemDto (snake_case on the wire)
```
{
  "id": "...",
  "content_type": "product_reel | venue_reel | vehicle_listing | service_promo | live_shopping | transport_promo",
  "account": { "id", "username", "display_name", "avatar_url", "account_type", "is_verified" },
  "store": { "id", "name", "primary_archetype", "verification_status", "is_verified" },
  "media": [ { "type": "image|video", "url", "thumbnail_url", "aspect_ratio" } ],
  "title": "...", "subtitle": "...",
  "primary_action":  { "kind": "add_to_cart", "label_ar": "أضف للسلة", "target_ref": "<productId>" },
  "secondary_actions": [ { "kind": "contact", "label_ar": "تواصل", "target_ref": "..." } ],
  "reference": { "kind": "product|listing|reservation|transport_service", "id": "..." },
  "trust": { "verified": true, "rating": 4.7, "rating_count": 210 },
  "location": { "distance_km": 2.4, "lat": .., "lng": .. },
  "created_at": "..."
}
```

## Action `kind` → label (server-provided; client maps kind→handler only)
| kind | label_ar | client handler |
|---|---|---|
| add_to_cart | أضف للسلة | add product to account cart |
| buy_now | اشترِ الآن | direct checkout |
| view_location | اعرض الموقع | open venue map |
| directions | خذني إلى هناك | launch maps route |
| reserve | احجز | reservation flow |
| book_table | احجز طاولة | table booking |
| book_room | احجز غرفة | room booking |
| check_availability | تحقق من التوفر | availability calendar |
| contact | تواصل مع البائع / تواصل | open chat |
| request_quote | اطلب عرض سعر | quote flow |
| test_drive | احجز تجربة قيادة | test-drive booking |
| book_inspection | احجز معاينة | inspection booking |
| book_transport | احجز الرحلة | transport booking |
| save | احفظ الإعلان / حفظ | save item |
| share | شارك | share sheet |

## Rules
- Exactly one `primary_action` per item; secondary actions via progressive disclosure.
- **Never** emit `add_to_cart` for a `vehicle_listing` or a non-cart venue.
- Client renders a card variant per `content_type` but all variants use the shared design-
  system card/CTA components (one Primary/Secondary/Tertiary style — no per-screen buttons).
- Feed pagination: cursor/keyset by `created_at` (not offset). Account-scoped: the feed is
  built for the active account's context (personal buyer feed vs a creator/business view).
- Backfill/back-compat: existing `/reels` responses are wrapped into `product_reel`
  FeedItems during Phase E so current home-feed screens keep working while gaining correct CTAs.
