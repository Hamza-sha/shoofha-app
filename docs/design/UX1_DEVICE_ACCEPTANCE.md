# UX1 Physical Device Acceptance Verification Script (Android V2058)

## Device Test Setup
- **Target Physical Device:** Vivo V2058 (Android 11 / 12)
- **Base API Endpoint:** `http://192.168.1.137:8080/api/v1`
- **Execution Command:**
  `flutter run -d V2058 --dart-define=API_BASE=http://192.168.1.137:8080/api/v1`

---

## Acceptance Verification Steps

### Step 1: Startup & RTL Directionality
- Launch app on V2058.
- Verify smooth transition from splash screen to main shell or auth.
- Verify text direction is strictly Right-To-Left (`RTL`).
- Confirm zero text clipping in Arabic headers and buttons.

### Step 2: Main Shell Navigation & Bottom Bar
- Switch across all 5 bottom navigation tabs (`Home`, `Explore`, `Offers`, `Cart`, `Profile`).
- Verify tab indicator line interpolates smoothly with bounce feedback.
- Confirm touch target size for each tab icon is at least 48px.
- Test long-press on Profile tab to launch the Account Switcher sheet.

### Step 3: Multi-Account Switching UI Integrity
- Select account switch from Personal (`P1`) to Creator or Business account.
- Verify bottom nav bar immediately adapts options for Merchant mode (`Dashboard`, `Explore`, `Orders`, `Messages`, `Profile`).
- Confirm zero stale data flashes or wrong account ID headers during API fetches.

### Step 4: Home Feed & Video Media Lifecycle
- Scroll through "For You" feed items.
- Verify video auto-plays smoothly without drop frames.
- Scroll past video card and confirm audio/video disposes instantly without leaking background audio.

### Step 5: Explore & Domain-Specific Category Hubs
- Open `/explore` tab.
- Tap on **Fashion** category -> Confirm Fitting Room banner CTA displays `جرب على جسمك`.
- Tap on **Food / Kitchen** category -> Confirm Kitchen Studio launcher displays `استكشف المقادير في المطبخ`.
- Tap on **Home & Furniture** category -> Confirm Room Styler launcher displays `تنسيق الغرفة`.
- Tap on **Vehicles** category -> Confirm primary CTA displays `حجز موعد معاينة` (NO Add to Cart button).

### Step 6: Shoofha Fitting Room Experience
- Open `/explore/ai-fitting`.
- Adjust Height slider (175cm) and Weight slider (72kg).
- Verify interactive body profile silhouette updates smoothly.
- Select skin tone swatch -> Confirm recommended color palette updates with Arabic style advice.
- Switch to Mode B ("Try It On You") -> Confirm privacy consent dialog and photo validation step indicators display cleanly.

### Step 7: Shoofha Kitchen Studio Experience
- Open Kitchen Studio recipe simulation.
- Toggle serving size from 2 to 6 persons -> Confirm ingredient quantities update dynamically.
- Select "Add All Ingredients to Cart" -> Confirm review sheet pops up with checkbox item selections.

### Step 8: Shoofha Room Styler Experience
- Open Room Styler canvas.
- Select Living Room template -> View furniture bundle recommendations.
- Confirm dimensional warning badge ("تنبيه الأبعاد") renders cleanly without overflowing text.

### Step 9: Cart & Order Review
- Add items to cart.
- Open `/cart` -> Modify item quantity (+/-).
- Confirm subtotal updates smoothly and empty state displays nicely when cart is cleared.

### Step 10: Dark & Light Mode Theme Validation
- Toggle system dark/light mode setting on V2058.
- Verify text contrast remains high in both modes.
- Confirm card backgrounds and borders adjust without washed-out visual artifacts.
