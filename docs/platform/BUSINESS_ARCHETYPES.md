# Business Archetypes

A Business Account's `Store` (business profile) chooses ONE **primary archetype** at
onboarding and enables a validated set of **capabilities** (see BUSINESS_CAPABILITIES).
The archetype drives the default capability set, the onboarding questions asked, and the
default primary CTA — but the CTA a user actually sees always comes from the backend
capability resolution, never from a hardcoded category name in Flutter.

`Store.PrimaryArchetype` (string enum): `product_commerce | venue_experience |
high_consideration | mobility_service | hybrid`.

| Archetype | Arabic label | Onboarding description (exact) | Default capabilities |
|---|---|---|---|
| ProductCommerce | متجر منتجات | بيع منتجات مع الأسعار والمخزون والسلة والتوصيل. | CatalogSales, Inventory, CartCheckout, Delivery, Pickup, DigitalPayments/CashPayments |
| VenueExperience | مكان وتجربة | كافيه، مطعم، فندق أو مكان يستقبل الزوار والحجوزات. | LocationVisit, Reservations (Table/Room as configured), Appointments, AvailabilityCalendar, DirectMessaging |
| HighConsiderationListing | إعلانات ومعاينة | سيارات أو عقارات أو عناصر تحتاج تواصلًا أو معاينة قبل الاتفاق. | Quotes, DirectMessaging, InspectionBooking, TestDrive (vehicles), AvailabilityCalendar |
| MobilityService | نقل وحجوزات | رحلات أو توصيلات أو حجوزات من نقطة إلى نقطة وفي وقت محدد. | TransportBooking, ScheduledTransport, Quotes, AvailabilityCalendar |
| Hybrid | نشاط متعدد | نشاط يقدم أكثر من نوع من المنتجات أو الخدمات. | union of the above, chosen explicitly |

## Rules
- Exactly one primary archetype per store. `hybrid` is chosen only when the merchant
  genuinely needs multiple offer families; it does not auto-enable everything — capabilities
  are still explicitly toggled and server-validated.
- Archetype is **not** a hard switch that renders the whole UI. It seeds defaults; the
  business profile then renders sections and CTAs from the resolved capability set + the
  offer type of each content item.
- Changing archetype after approval is a reviewed action (may affect public listings and
  existing bookings) — allowed but audited, with incompatible-capability validation.

## Onboarding question routing (adaptive)
- product_commerce → inventory, delivery zones, pickup, payment methods.
- venue_experience → opening hours, amenities, reservation type (table/room/appointment), capacity.
- high_consideration → listing category (vehicle/real-estate/other), inspection/test-drive config, quote handling.
- mobility_service → service area, vehicle types, scheduling window, pricing strategy (quote/fixed).
- hybrid → pick the sections to enable, then each section's questions.

Never ask irrelevant questions (a café is never asked about inventory SKUs).
