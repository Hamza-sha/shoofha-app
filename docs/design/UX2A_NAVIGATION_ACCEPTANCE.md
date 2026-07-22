# UX2A Core Navigation Acceptance Report

## Overview
This acceptance report evaluates the redesigned `MainShell` bottom navigation bar (`lib/features/main_shell/presentation/main_shell.dart`) against the functional, accessibility, RTL, and performance criteria established in Section 8 of the UX2A specification.

---

## Acceptance Matrix

| Requirement | Implementation Detail | Status |
| :--- | :--- | :--- |
| **Route & Tab Preservation** | Preserved all 5 destinations: Home (`/`), Explore (`/explore`), Offers (`/offers`), Cart (`/cart`), Profile (`/profile`). | PASS |
| **IndexedStack State** | `IndexedStack` retained inside `PageStorage` bucket to preserve scroll positions and tab state without rebuild reset. | PASS |
| **Feed Pause / Resume** | Reels and Home feed video lifecycle listeners remain active and resume/pause cleanly upon tab switching. | PASS |
| **Active Account State** | Preserves state for both Personal User mode and Merchant Account mode with separate tab configurations. | PASS |
| **Badge Integrity** | Cart and Messages unread counts pull directly from Riverpod controllers (`cartControllerProvider`, `messagesControllerProvider`). Zero fake counts. | PASS |
| **RTL Directional Order** | Uses `PositionedDirectional` with `end: -8` for badges so badges display correctly in both LTR and RTL Arabic layouts. | PASS |
| **SafeArea & Insets** | Adapts dynamically to bottom gesture navigation bars (`MediaQuery.paddingOf(context).bottom`). | PASS |
| **Account Switcher Discoverability**| Added long-press handler on Profile tab (`showAccountSwitcherSheet`) and explicit tooltip discoverability message. | PASS |
| **Touch Target Size** | Bottom navigation bar height set to `64px` with 5 equal `Expanded` tap targets satisfying 48px min touch target size. | PASS |
| **Accessibility Semantics** | Each tab wrapped in `Semantics(button: true, selected: ...)` with localization labels. | PASS |
| **Light & Dark Mode** | Adapts glass opacity (0.88 light / 0.08 dark), borders, text contrast, and active tab indicator tint automatically. | PASS |
