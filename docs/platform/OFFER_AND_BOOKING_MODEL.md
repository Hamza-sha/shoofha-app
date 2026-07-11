# Offer & Booking Domain Model

Offers are separate domain entities, all owned by a `Store` (business profile) which belongs
to an `Account`. Money is **`decimal`**. Slot/inventory/booking mutations use **concurrency
protection** (RowVersion / conditional update) to prevent oversell and double-booking.

## Offer families
| Family | Entity | Archetype | Buyer action |
|---|---|---|---|
| Product | `Product` (exists) | product_commerce | add to cart → checkout |
| Listing | `Listing` + `VehicleListingDetails` | high_consideration | contact / quote / inspection / test-drive |
| Venue booking | `Reservation`, `Appointment`, `AvailabilityRule` | venue_experience | reserve table/room/appointment |
| Transport | `TransportService`, `TransportBooking` | mobility_service | quote → scheduled booking |

## Entities (planned)
```
Listing
  Id, StoreId FK, AccountId (denormalized for scoping), Category (vehicle|real_estate|other)
  Title, Description, AskingPrice decimal, IsNegotiable bool
  LocationText, Latitude?, Longitude?
  Status (draft|active|reserved|sold|archived)
  MediaJson, CreatedAt/UpdatedAt
  INDEX(StoreId), INDEX(Category, Status)

VehicleListingDetails  (1:1 with Listing where Category=vehicle)
  ListingId PK/FK
  Make, Model, Year, Mileage, Transmission, FuelType, Color, Condition
  InspectionReportUrl?, FinancingAvailable bool

AvailabilityRule
  Id, StoreId FK, ResourceType (table|room|appointment|test_drive|transport)
  ResourceRef?  -- e.g. specific listing id for test-drive, room type
  Weekday/DateRange, StartTime, EndTime, SlotMinutes, Capacity, TimezoneId
  INDEX(StoreId, ResourceType)

Reservation            -- table/room/appointment/venue visit
  Id, StoreId FK, AccountId, CustomerUserId FK
  ResourceType, ResourceRef?, StartsAt, EndsAt, PartySize/Guests
  Status (pending|confirmed|cancelled|completed|no_show)
  Fee decimal?, IsPaid bool, Reference (human code), CreatedAt
  RowVersion (concurrency)
  UNIQUE guard on (StoreId, ResourceRef, StartsAt) per capacity  -- anti double-book
  INDEX(StoreId, StartsAt), INDEX(CustomerUserId)

TestDriveBooking       -- specialization of appointment for vehicles
  Id, ListingId FK, StoreId, CustomerUserId
  LocationText, StartsAt, DurationMinutes, Fee decimal, FeeRefundable bool
  Status (pending|confirmed|cancelled|completed|no_show), Reference
  RowVersion
  INDEX(ListingId, StartsAt)

TransportService
  Id, StoreId FK, ServiceType (airport|private_driver|shuttle|point_to_point)
  ServiceAreaJson, VehicleTypesJson, PricingStrategy (quote|fixed|per_km)
  BasePrice decimal?, PerKmPrice decimal?, ScheduleWindowJson
  INDEX(StoreId)

TransportBooking
  Id, TransportServiceId FK, StoreId, AccountId, CustomerUserId
  PickupText, PickupLat/Lng, DropoffText, DropoffLat/Lng
  ScheduledAt, PassengerCount, LuggageCount?, VehicleType, Notes?
  QuotedPrice decimal (authoritative, server-computed), Currency
  Status (quote_requested|pending|accepted|assigned|completed|cancelled)
  ProviderUserId? (assignment — future), Reference, RowVersion
  INDEX(StoreId, ScheduledAt), INDEX(CustomerUserId)
```

## Authoritative-price & no-double-book rules
- **Client never sets price.** Quotes/fees/fares are computed server-side from
  `TransportService`/`AvailabilityRule`/listing config. The client displays what the server
  returns and confirms against it.
- Booking creation runs in a transaction: re-check slot capacity under the row lock /
  `RowVersion`, insert, commit. Concurrent identical slot → one wins, other gets
  `409 SLOT_TAKEN`.
- External payment (Stripe) for paid bookings is created OUTSIDE the DB transaction (same
  rule established for orders in the audit) and reconciled via webhook.

## Status transition validation
Each entity has an explicit allowed-transition table enforced server-side (e.g. Reservation
`pending→confirmed→completed`, `pending→cancelled`; never `completed→pending`). Illegal
transition → `409 INVALID_STATUS_TRANSITION`.

## Scope
Phase D builds these as **typed, tested foundations** (create/read + ownership + core
guards), not every advanced feature. Reminders, provider assignment, live tracking are
explicit future extension points and must NOT be claimed as working until built.
