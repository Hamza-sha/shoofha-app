# UX Screen Specifications

Design language: reuse the existing Shoofha design system (`design_system.dart` GlassContainer,
PremiumButton, premium_snackbar/dialog, empty_state, shimmer_loading). Standards: Arabic-first
RTL, 8-pt spacing, ≥44px touch targets, WCAG contrast, dynamic text, no clipped Arabic,
skeletons (no layout jumps), cached media, graceful failure, purposeful motion (no gratuitous
blur/neon). One shared CTA hierarchy — no per-screen button styles.

## Shared component contracts (define once, reuse)
- **Primary CTA** = filled `PremiumButton` (teal), one per surface.
- **Secondary CTA** = outline/glass button.
- **Tertiary** = text button.
- **Destructive** = red text/filled with confirm dialog.
- **Badges**: TrustBadge (verified), BusinessTypeBadge (personal/business/creator + archetype),
  BookingStateBadge (pending/confirmed/…), ListingStateBadge (active/reserved/sold),
  TransportStateBadge (quote/accepted/…). One badge component, variant-driven.

Each screen below: purpose · primary/secondary CTA · hierarchy · empty/loading/error/success ·
permissions · analytics · a11y · backend contract.

### 1. Account Switcher (bottom sheet)
Purpose: switch active account without logout. Trigger: tap header avatar/name, long-press
profile tab, settings entry. Content: "الحساب الحالي" first (checkmark), then other accounts
(avatar, display name, @username, type badge, verification, per-account unread dot); footer
"إضافة حساب", "إدارة الحسابات". Primary action: tap row → switch. Feedback: haptic + avatar
transition, "تم التبديل إلى <name>" snackbar; on failure "تعذر تبديل الحساب" + rollback to
previous. Loading: brief real spinner on the tapped row (never fake). Empty: only one account →
show "إضافة حساب". Permissions: lists only active memberships. Analytics:
account_switch_started/completed/failed. a11y: each row labeled with name+type; checkmark has
semantics. Contract: `GET /accounts`, `PUT /accounts/active`.

### 2. Account Management
Purpose: view/manage all accounts + memberships. List accounts with role badge ("مالك"/"مدير"/
"موظف"); tap → account detail (members if manager+, leave/delete if permitted). Destructive
(delete/leave/remove member) → confirm + step-up. Contract: `/accounts`, `/accounts/{id}`,
`/accounts/{id}/members*`.

### 3. Create Account
Purpose: add personal/business/creator account. Steps: type → handle (@username, live
uniqueness check) → display name/avatar. "حساب شخصي/تجاري/منشئ" labels. Business → routes into
archetype selection. Success → auto-switch to new account. Contract: `POST /accounts`.

### 4. Business Archetype Selection
Purpose: choose primary archetype. Five cards with the exact Arabic labels + descriptions from
BUSINESS_ARCHETYPES. One selectable (radio semantics). Primary CTA "متابعة". Contract: part of
onboarding payload.

### 5. Capability Selection
Purpose: toggle capabilities seeded by archetype. Grouped switches; incompatible combos disabled
with inline reason. Server re-validates. Contract: `PUT /stores/me/capabilities`.

### 6. Adaptive Business Onboarding
Purpose: progressive, archetype-aware setup (identity → archetype → capabilities → location/area
→ hours/availability → payment/booking prefs → media → preview → save draft → submit). Every step:
back, save draft, continue later, validation, RTL, keyboard-safe, small/large phones, a11y,
loading/success/empty. Never ask irrelevant questions. Contract: draft store + capabilities +
`/stores/me/verification/submit` (exists).

### 7. Product Store Profile
Existing commerce profile; sections tabbed ("المنتجات", "الفيديوهات", "عن المكان"). Primary CTA on
product cards "أضف للسلة". Preserve current flow.

### 8. Venue Profile
Cinematic media header, map, "ساعات العمل", amenities, menu/gallery, reviews. CTAs from
capabilities: "اعرض الموقع"/"خذني إلى هناك"/"احجز طاولة"/"احجز غرفة"/"تحقق من التوفر"/"تواصل".
No cart button unless cart_checkout enabled.

### 9. Hotel / Reservation Profile
Adds date pickers ("اختر تاريخ الوصول/المغادرة", "عدد الضيوف", "تحقق من التوفر", "احجز الآن").
Reusable booking foundation (not hotel-specific hacks).

### 10. Vehicle Listing Details
Structured spec grid ("الشركة/الموديل/سنة الصنع/الممشى/ناقل الحركة/نوع الوقود/الحالة/السعر
المطلوب/قابل للتفاوض/موقع السيارة/تقرير الفحص"), media gallery, seller card. CTAs: "تواصل مع
البائع"/"احجز تجربة قيادة"/"احجز معاينة"/"اطلب عرض سعر"/"احفظ الإعلان"/"شارك الإعلان". **Never**
"أضف للسلة".

### 11. Test-Drive Booking
Flow: location → date → time → eligibility → fee ("رسوم الحجز") → confirm ("تأكيد الحجز") →
"تم حجز تجربة القيادة" + reference. Authoritative fee/availability from server; double-book
prevented. Contract: availability GET + `POST /listings/{id}/test-drive`.

### 12. Transport Booking
Inputs: "نقطة الانطلاق/الوجهة/حدد الموقع/التاريخ/الوقت/عدد الركاب/نوع المركبة/أمتعة/ملاحظات
للسائق" → "احسب السعر" → "السعر التقديري" (server-authoritative) → "احجز الرحلة"/"تأكيد الرحلة".
No real-time tracking claimed. Contract: quote GET + `POST /transport/bookings`.

### 13. Hybrid Business Profile
Sections "المنتجات/الإعلانات/الحجوزات/الخدمات/الفيديوهات/عن المكان"; each item shows its own one
primary action (progressive disclosure). No action clutter.

### 14. Unified Feed Item
Renders per `content_type` with the correct primary CTA from the backend (FeedItemDto). Shared
card + CTA components. No inferred actions; no cart CTA on non-cart content.

### 15/16/17. Account-scoped Notifications / Messages / Merchant Dashboard
All reset on account switch; show only the active account's data; per-account unread. Loading
skeletons, empty states ("لا يوجد بعد"), error with retry. Contract: existing endpoints + account header.

## Global switch behavior
On switch: clear cart/profile/messages/notifications/feed/dashboard/drafts of the previous
account; return to the correct account home (preserve tab only when safe); never visually mix
accounts; rollback on failure.
