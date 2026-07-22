# UX1 — Shoofha Visual and UX Audit

## Executive Summary
This visual and user experience audit evaluates the Shoofha Flutter codebase across all 20+ feature domains, 45+ screens, shared design system components, navigation structures, and interactive states. The objective is to identify visual hierarchy gaps, RTL/Arabic typography issues, layout instability, component inconsistencies, and state handling deficits, establishing a clear classification and priority matrix for the UX1 World-Class Experience Redesign.

---

## Audit Methodology & Evaluation Criteria
Each screen and component is evaluated against 12 core UX dimensions:
1. **Visual Hierarchy & Content Focus:** Clarity of primary vs. secondary information.
2. **Typography & Arabic Scalability:** Font pairing (`Cairo` / system font), line heights, clipping, and large-text dynamic scaling support.
3. **Spacing & Alignment Grid:** Adherence to standard spacing tokens (4px, 8px, 16px, 24px, 32px) and touch target targets (min 44–48px).
4. **RTL Native Quality:** Mirroring, back/forward directional icons, alignment of badges, and lead/trail widget placement.
5. **Color & Contrast:** Contrast ratios in both dark mode (`#080914` Deep Velvet) and light mode, avoiding low-contrast grey-on-dark text or excessive neon.
6. **Card & Elevation Consistency:** Uniform border radius (`radiusCard: 18.0`, `radiusButton: 14.0`, `radiusSheet: 28.0`), controlled shadow blur, and restrained glassmorphism.
7. **CTA Clarity & Action Hierarchy:** Single obvious primary action per viewport; clear visual distinction for secondary/tertiary actions.
8. **Loading & Skeleton Experience:** Shimmer skeletons matching actual layout dimensions; prevention of layout shifts during async data resolution.
9. **Error & Empty State Resilience:** Human-readable Arabic error messages, clear recovery CTAs, offline state handling, and retry loops.
10. **Animation & Motion Discipline:** Purposeful micro-animations, 60 FPS target, proper `AnimationController` disposal, and reduced-motion compliance.
11. **Accessibility & Usability:** Screen reader semantics, keyboard-avoiding viewports, and one-handed reachability in bottom navigation.
12. **Account Switching Behavior:** UI state reset and re-scoping without stale data flashes when toggling between Personal, Creator, and Business accounts.

---

## Screen & Surface Audit Findings

### 1. Application Startup & Auth Flow
- **`SplashScreen` (`/splash`):**
  - *Classification:* `NEEDS POLISH`
  - *Issues:* Basic fade animation; dark background lacks depth. Missing smooth transition into `/welcome` or `/app`.
- **`WelcomeScreen` (`/welcome`):**
  - *Classification:* `NEEDS POLISH`
  - *Issues:* High visual noise with generic buttons. Text hierarchy between tagline and CTA buttons needs tightening.
- **`LoginScreen` (`/login`) & `SignupScreen` (`/signup`):**
  - *Classification:* `NEEDS POLISH`
  - *Issues:* Form input field heights are inconsistent. Error messages below inputs shift layout when displayed. Password visibility toggle icon lacks smooth transition.
- **`OtpScreen` (`/otp`):**
  - *Classification:* `STRONG`
  - *Issues:* 6-digit pin entry is functional, but timer countdown display needs better typography integration.
- **`ChooseInterestsScreen` (`/choose-interests`):**
  - *Classification:* `NEEDS REDESIGN`
  - *Issues:* Chip grid has uneven padding; missing multi-select counter badge; selection state animation is rigid.

### 2. Main Shell & Navigation Framework
- **`MainShell` (`/app`):**
  - *Classification:* `NEEDS POLISH`
  - *Issues:* Bottom navigation glass container (`_BottomNav`) has slight clipping on small devices when system gestures are enabled. Active indicator line (`12px` height line) pops without smooth interpolation across tab switches. Account switch via long-press on Profile tab lacks discoverability tooltip.

### 3. Home & Social Discovery Surfaces
- **`HomeScreen` (For You & Following Feeds):**
  - *Classification:* `NEEDS REDESIGN`
  - *Issues:* Mixed feed layout combines stories/reels rail and product cards without distinct visual anchors. Video auto-play lifecycle causes drop frames during rapid scrolling. Shimmer loading state uses static rectangular blocks that don't match the card layout.
- **`StoreReelsViewerScreen` / Reels Card Component:**
  - *Classification:* `NEEDS POLISH`
  - *Issues:* Overlaid actions (like, save, share, buy CTA) obscure product title and captions when Arabic text spans 3+ lines. CTA button is fixed-width and clips long merchant names.

### 4. Search & Discovery
- **`ExploreScreen` (`/explore`):**
  - *Classification:* `NEEDS REDESIGN`
  - *Issues:* Category grid uses generic colored cards with hardcoded Material icons. Search input field lacks instant clearing button and search filter chips. Visual hierarchy fails to emphasize trending items vs. categories.
- **`CategoryDetailScreen` (`/category/:id`):**
  - *Classification:* `NEEDS REDESIGN`
  - *Issues:* Treats all categories as a uniform product grid regardless of category domain (fashion vs. food vs. vehicles). Subcategory horizontal rail lacks active scrolling indicators.
- **`RadarMapScreen` (`/explore/radar-map`):**
  - *Classification:* `NEEDS POLISH`
  - *Issues:* Marker popups have low contrast in light mode. Merchant distance badges are misaligned in RTL mode.

### 5. Product & Store Surfaces
- **`ProductDetailsScreen` (`/product/:id`):**
  - *Classification:* `NEEDS REDESIGN`
  - *Issues:* Fixed "Add to Cart" sticky bottom bar overlays content on small screens. Category-specific actions (e.g. "Try It On", "Find My Size", "Book Inspection") are missing or hardcoded to fashion. Price breakdown lacks clear discount tagging.
- **`StoreProfileScreen` (`/store/:id`):**
  - *Classification:* `NEEDS POLISH`
  - *Issues:* Header banner overlay text is hard to read over light cover photos. Business archetype badges are visually buried. Tab transition between Products, Reels, and Store Info has no animation.

### 6. Commerce & Checkout
- **`CartScreen` (`/cart`):**
  - *Classification:* `NEEDS REDESIGN`
  - *Issues:* Quantity selector (+/-) has tiny touch targets (32px). Empty cart state is static with low visual engagement. Order summary section lacks clear separation between subtotal, delivery fee, and total.
- **`CheckoutScreen` (`/checkout`):**
  - *Classification:* `NEEDS POLISH`
  - *Issues:* Address selection card is crowded. Payment method selection buttons lack active state ring animations. "Place Order" sticky button lacks loading overlay integration during request processing.
- **`OrderTrackingScreen` & `OrdersListScreen` (`/orders`):**
  - *Classification:* `NEEDS POLISH`
  - *Issues:* Order status timeline stepper lines clip in RTL when status text wraps. Order card date formatting is hardcoded English string in some states.

### 7. User & Merchant Profiles
- **`ProfileScreen` (User / Account Hub):**
  - *Classification:* `NEEDS POLISH`
  - *Issues:* Account switcher button header is small and easy to miss. Saved items and order history shortcut cards lack visual distinction.
- **`MerchantDashboardScreen` (`/merchant/dashboard`):**
  - *Classification:* `NEEDS REDESIGN`
  - *Issues:* Metrics cards (Sales, Orders, Views) use raw numbers without trend indicators. Action shortcuts ("Add Product", "Add Reel", "Start Live") are crowded into a generic grid.
- **`AddProductScreen` & `AddReelScreen`:**
  - *Classification:* `NEEDS POLISH`
  - *Issues:* Form input fields lack clear sectioning. Image upload picker grid has no drag-to-reorder or removal confirmation.

### 8. Category-Specific & AI Experiences
- **`AIFittingScreen` (`/explore/ai-fitting`):**
  - *Classification:* `NEEDS REDESIGN`
  - *Issues:* Tries to mix quick measurements, skin tone color palettes, and brand sizes into one giant scrolling form without clear step progression. Lacks realistic body profile visualization and separate "Try It On You" real photo flow.
- **`AIMysteryBoxScreen` (`/explore/mystery-box`):**
  - *Classification:* `NEEDS POLISH`
  - *Issues:* Box opening animation is energetic but particle effects cause slight frame drops on lower-end devices.
- **`AIVoiceRoomAdvisorScreen` (`/explore/ai-voice-advisor`):**
  - *Classification:* `NEEDS REDESIGN`
  - *Issues:* Lacks room-styler context and structured mood board functionality; treats room styling as a basic text prompt input.

---

## Master Classification Matrix

| Surface / Screen | Current Classification | Key Action Needed | Risk Level |
| :--- | :--- | :--- | :--- |
| `SplashScreen` | NEEDS POLISH | Smooth animation & theme transition | Low |
| `WelcomeScreen` | NEEDS POLISH | Visual hierarchy & button cleanup | Low |
| `LoginScreen` / `SignupScreen` | NEEDS POLISH | Input consistency & layout stability | Medium |
| `OtpScreen` | STRONG | Typography & timer polish | Low |
| `ChooseInterestsScreen` | NEEDS REDESIGN | Grid layout, badges & animation | Medium |
| `MainShell` & Bottom Nav | NEEDS POLISH | Smooth tab indicator & RTL safety | Medium |
| `HomeScreen` (Feeds) | NEEDS REDESIGN | Feed cards, media lifecycle, shimmers | High |
| `ExploreScreen` | NEEDS REDESIGN | Grid, search bar, discovery hubs | High |
| `CategoryDetailScreen` | NEEDS REDESIGN | Domain-aware layouts & sub-rails | High |
| `ProductDetailsScreen` | NEEDS REDESIGN | Dynamic category CTAs & sticky bar | High |
| `StoreProfileScreen` | NEEDS POLISH | Header hierarchy & tab transitions | Medium |
| `CartScreen` | NEEDS REDESIGN | Touch targets, summary card, empty state | Medium |
| `CheckoutScreen` | NEEDS POLISH | Address cards & loading states | Medium |
| `OrdersListScreen` / Tracking | NEEDS POLISH | Stepper lines RTL & Arabic dates | Low |
| `ProfileScreen` | NEEDS POLISH | Account switcher visibility & shortcuts | Low |
| `MerchantDashboardScreen` | NEEDS REDESIGN | Metrics hierarchy & action shortcuts | High |
| `AddProductScreen` / `AddReel` | NEEDS POLISH | Step forms & media pickers | Medium |
| `AIFittingScreen` | NEEDS REDESIGN | Split Mode A (Body Profile) & Mode B (Photo Try-On) | High |
| Kitchen Experience (New) | FUNCTIONALLY BLOCKED / PROTOTYPE | Build Shoofha Kitchen Studio UI | High |
| Room Styler Experience (New) | FUNCTIONALLY BLOCKED / PROTOTYPE | Build Shoofha Room Styler UI | High |
| Beauty Match Studio (New) | PROTOTYPE | Build Shade Finder / Routine Builder UI | Medium |
| Smart Compare Lab (New) | PROTOTYPE | Build Tech Side-by-Side Spec Matrix UI | Medium |
| Vehicle Showcase (New) | PROTOTYPE / BACKEND-DEPENDENT | Build High-Consideration CTAs & Gallery | Medium |
| Smart Booking (New) | PROTOTYPE / BACKEND-DEPENDENT | Build Booking & Scheduling UI | Medium |
| Visit Experience (New) | PROTOTYPE | Build Venue Atmosphere & Menu UI | Medium |
| Gift Finder (New) | PROTOTYPE | Build Recipient Wizard & Bundle UI | Medium |
| Daily Needs (New) | PROTOTYPE | Build Quick Restock & Repeat Buy UI | Low |

---

## Summary of Critical Technical & Visual Deficits
1. **Generic Category Rendering:** All product categories currently render identical product grid cards regardless of domain requirements.
2. **Glassmorphism Overuse:** Blur filters applied indiscriminately degrade performance on mid-tier mobile GPUs.
3. **RTL Padding Asymmetry:** Several custom cards use hardcoded `EdgeInsets.only(left: ...)` causing visual imbalance in Arabic mode.
4. **Touch Target Bottlenecks:** Secondary buttons and icon buttons in list cards fall below the 44px threshold.
5. **Static Loading States:** Non-shimmer progress indicators cause layout jump when items finish loading.
