# Business Capabilities

## Persistence (normalized, not boolean columns)
```
StoreCapability
  Id         string PK
  StoreId    string FK -> Store (cascade)
  Capability string  -- enum value below
  IsEnabled  bool
  Config     jsonb?  -- capability-specific settings (e.g. delivery zones, slot length)
  CreatedAt / UpdatedAt
  UNIQUE(StoreId, Capability)
  INDEX(StoreId)
```
Rationale: a queryable, extensible join table beats dozens of nullable bool columns on
`Store`. Adding a capability = a new enum value + optional Config schema, no schema churn.

## Capability catalogue
`catalog_sales, inventory, cart_checkout, delivery, pickup, location_visit, reservations,
appointments, room_booking, table_booking, quotes, direct_messaging, test_drive,
inspection_booking, transport_booking, scheduled_transport, live_shopping,
digital_payments, cash_payments, availability_calendar`.

## Compatibility validation (server-enforced)
- `cart_checkout` requires `catalog_sales`.
- `inventory` requires `catalog_sales`.
- `delivery` or `pickup` require `cart_checkout`.
- `room_booking` / `table_booking` require `reservations`.
- `test_drive` / `inspection_booking` require `high_consideration` archetype (or hybrid) and imply `availability_calendar`.
- `scheduled_transport` requires `transport_booking`.
- `digital_payments`/`cash_payments`: at least one required for any paid flow (checkout, paid booking).
- Enabling a capability incompatible with the archetype → `422 INCOMPATIBLE_CAPABILITY`.
- Only owner/admin may mutate capabilities; the client request is validated server-side —
  a spoofed toggle from a staff/viewer or a non-member is rejected.

## Capability → default primary CTA (backend resolves; Flutter renders)
| Capability present | Primary CTA (ar) |
|---|---|
| cart_checkout | أضف للسلة |
| table_booking | احجز طاولة |
| room_booking | احجز غرفة |
| appointments | احجز موعد |
| reservations (generic) | احجز |
| location_visit only | اعرض الموقع |
| test_drive | احجز تجربة قيادة |
| inspection_booking | احجز معاينة |
| quotes | اطلب عرض سعر |
| transport_booking | احجز الرحلة |
| direct_messaging (fallback) | تواصل |

The **offer type of each content item** takes precedence over the store-level default (a
vehicle listing inside a hybrid dealership shows "احجز تجربة قيادة" even though the same
store also sells accessories with "أضف للسلة"). See UNIFIED_FEED_CONTRACT + CTA matrix.

## API (planned, account-scoped, owner/admin only)
- `GET  /api/v1/stores/me/capabilities` → resolved list + config
- `PUT  /api/v1/stores/me/capabilities` → set enabled/config (validated)
- Capabilities are also embedded (read-only) in the public store DTO so buyers' apps render
  the right sections without a hardcoded category map.
