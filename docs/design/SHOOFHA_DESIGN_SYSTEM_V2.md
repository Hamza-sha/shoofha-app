# Shoofha Design System V2 Specifications

## Overview
Shoofha Design System V2 provides a unified, Arabic-first, performance-optimized, high-fidelity visual and interaction language. It upgrades the existing system (`lib/core/theme/`) without creating competing abstractions, enforcing strict hierarchy, accessible contrast, smooth micro-interactions, and responsive layouts.

---

## 1. Design Tokens & Core Scales

### 1.1 Spacing Tokens (`AppSpacing`)
All layout margins, paddings, and gaps must strictly adhere to the 4-point spatial grid:
- `space3XS`: `2.0px` — Micro gaps (badge dots, icon offset)
- `space2XS`: `4.0px` — Tight inline padding
- `spaceXS`: `8.0px` — Compact element spacing
- `spaceS`: `12.0px` — Component interior padding
- `spaceM`: `16.0px` — Standard card/screen horizontal padding
- `spaceL`: `20.0px` — Section gaps
- `spaceXL`: `24.0px` — Large section padding
- `space2XL`: `32.0px` — Header-to-content spacing
- `space3XL`: `48.0px` — Hero element gaps

### 1.2 Corner Radius Tokens (`AppRadius`)
- `radiusXs`: `6.0px` — Tags, small badges
- `radiusS`: `10.0px` — Chips, small input buttons
- `radiusM`: `14.0px` — Buttons, text input fields
- `radiusL`: `18.0px` — Product cards, media containers, dialogs
- `radiusXl`: `24.0px` — Main navigation shell container
- `radiusSheet`: `28.0px` (top vertical) — Bottom sheets
- `radiusPill`: `999.0px` — Avatars, pill tags, floating action buttons

### 1.3 Typography Scale (`AppTypography`)
Font Family: Primary `Cairo` (Arabic/English unified font).
- `displayLarge`: `32.0px` / Line Height `1.15` / `FontWeight.w700` — Hero numbers, main promo headings
- `displayMedium`: `28.0px` / Line Height `1.20` / `FontWeight.w700` — Major section titles
- `headlineLarge`: `24.0px` / Line Height `1.25` / `FontWeight.w700` — Screen titles
- `headlineMedium`: `20.0px` / Line Height `1.30` / `FontWeight.w700` — Sub-headers, modal headers
- `titleLarge`: `18.0px` / Line Height `1.30` / `FontWeight.w600` — Card titles, section headers
- `titleMedium`: `16.0px` / Line Height `1.35` / `FontWeight.w600` — List item titles, button labels
- `titleSmall`: `14.0px` / Line Height `1.40` / `FontWeight.w600` — Sub-titles, form labels
- `bodyLarge`: `16.0px` / Line Height `1.45` / `FontWeight.w400` — Long descriptions, body copy
- `bodyMedium`: `14.0px` / Line Height `1.45` / `FontWeight.w400` — Standard body text, specs
- `bodySmall`: `12.0px` / Line Height `1.45` / `FontWeight.w400` — Secondary body text, timestamps
- `labelLarge`: `14.0px` / Line Height `1.35` / `FontWeight.w600` — Action buttons, tab text
- `labelMedium`: `12.0px` / Line Height `1.35` / `FontWeight.w600` — Small buttons, badges
- `labelSmall`: `11.0px` / Line Height `1.35` / `FontWeight.w600` — Micro labels, tag text

---

## 2. Color Palette & Surface Hierarchy

### 2.1 Brand & Semantic Colors
- **Deep Background (`backgroundDeepVelvet`):** `Color(0xFF080914)` (Dark-first core background)
- **Primary Teal (`AppColors.teal`):** `Color(0xFF3DB0A6)` (Primary actions, active tab indicators)
- **Accent Purple (`AppColors.purple`):** `Color(0xFF8C3FAF)` (Gradient pairings, AI accents)
- **Warm Orange (`AppColors.orange`):** `Color(0xFFF5A623)` (Badges, discount tags, star ratings)
- **Navy Surface (`AppColors.navy`):** `Color(0xFF1B2757)` (Elevated dark card surfaces)
- **Pure White (`AppColors.white`):** `Color(0xFFFFFFFF)` (Primary text in dark mode, light background)

### 2.2 Surface Elevation Hierarchy (Dark Mode)
1. **Level 0 (Base Layer):** `0xFF080914` — Screen canvas
2. **Level 1 (Card Surface):** `0xFF0F1121` — Content cards, list items
3. **Level 2 (Elevated Card/Overlay):** `0xFF161930` — Hover cards, dropdowns, sticky footers
4. **Level 3 (Modal/Sheet Surface):** `0xFF1E2240` — Bottom sheets, dialogs
5. **Glass Surface:** `Colors.white.withOpacity(0.05)` with `ImageFilter.blur(sigmaX: 16, sigmaY: 16)` — Restricted to floating headers & navigation bars.

### 2.3 Surface Elevation Hierarchy (Light Mode)
1. **Level 0 (Base Layer):** `0xFFF8F9FC` — Screen canvas
2. **Level 1 (Card Surface):** `0xFFFFFFFF` with border `0xFFE2E8F0`
3. **Level 2 (Elevated Card):** `0xFFFFFFFF` with shadow `Color(0x0F000000)`, blur `12px`
4. **Level 3 (Modal/Sheet):** `0xFFFFFFFF` with top shadow `Color(0x1A000000)`

---

## 3. Interaction & Motion System

### 3.1 Animation Curves & Durations
- **Fast Interactive Feedback (`durationFast`):** `150ms` (`Curves.easeOutCubic`) — Button press, haptic feedback triggers
- **Standard Transition (`durationMedium`):** `250ms` (`Curves.easeOutCubic`) — Modal slides, tab selection transitions
- **Complex Page Transition (`durationSlow`):** `350ms` (`Curves.easeInOutCubic`) — Hero animations, full-screen transitions
- **Micro-bounce Curve (`bounceCurve`):** `CurvedAnimation(parent: ..., curve: Curves.elasticOut)` — Micro celebrations, cart add animations

### 3.2 Haptic Feedback Matrix
- **Tab Selection:** `HapticFeedback.selectionClick()`
- **Button Tap / Filter Selection:** `HapticFeedback.lightImpact()`
- **Cart Add / Success Action:** `HapticFeedback.mediumImpact()`
- **Delete / Destructive Action:** `HapticFeedback.heavyImpact()`

---

## 4. Component Standards

### 4.1 Buttons Hierarchy
1. **Primary Button (`PremiumButton`):**
   - Background: Gradient (`Teal` -> `Purple`) or Solid `Teal`.
   - Text: White, Bold `14px` (`labelLarge`).
   - Minimum Height: `48px` (Touch target compliant).
   - Loading State: Integrated inline spinner replacing icon.
2. **Secondary Button:**
   - Background: Transparent with `1.5px` border (`Colors.white24` or `AppColors.teal`).
   - Text: `14px` Medium (`labelLarge`).
   - Minimum Height: `44px`.
3. **Ghost / Text Button:**
   - Background: None.
   - Text: `AppColors.teal` or `Colors.white70`, `14px`.

### 4.2 Form Inputs (`PremiumInput`)
- Minimum height: `52px`.
- Padding: Horizontal `16px`, Vertical `14px`.
- Border Radius: `radiusM` (`14.0px`).
- Focused State: Border `1.5px AppColors.teal` with subtle glow shadow (`blur: 4px`).
- Error State: Border `1.5px Color(0xFFEF4444)` with text below in `bodySmall`.

### 4.3 Cards & Lists
- Default Border Radius: `radiusL` (`18.0px`).
- Image Aspect Ratios: `1:1` (Grid items), `4:5` (Reels & Fashion feed), `16:9` (Venue & Vehicle banners).
- Shimmer Skeletons: Custom matching layout blocks (`ShimmerLoadingContainer`).

### 4.4 Responsive Breakpoints
- **Mobile Compact:** `< 360px` — Single column grids, reduced horizontal padding (`12px`).
- **Mobile Standard:** `360px – 599px` — 2-column product grids, full bottom navigation.
- **Tablet Portrait:** `600px – 899px` — 3-column product grids, side drawer navigation options.
- **Tablet / Desktop:** `>= 900px` — 4-column product grids, persistent NavigationRail.

---

## 5. Accessibility & RTL Compliance Rules
1. **Touch Target Target:** All clickable elements must have a minimum hit region of `44px × 44px`.
2. **Arabic Text Clipping Prevention:** Never use fixed `height` constraints on widgets containing dynamic text. Always use `MinHeight` or flexible layout widgets (`Expanded`, `Flexible`).
3. **RTL Directional Icon Mirroring:**
   - Back arrows (`Icons.arrow_back` / `Icons.arrow_back_ios`) MUST mirror automatically via `Directionality` or explicit `AppLocalizations.isArabic` checks.
   - Forward indicators (`Icons.chevron_right`) MUST point left in RTL mode.
4. **Screen Reader Support:** Interactive icons without text labels must include `Semantics(label: '...', button: true)`.
