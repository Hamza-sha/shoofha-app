# UX2A Component Inventory

## Overview
This inventory lists all V2 design tokens, core theme files, and shared components implemented in UX2A.

---

## 1. Design System V2 Tokens & Core Theme Files

| Component / Token File | Path | Key Extensions & Exports |
| :--- | :--- | :--- |
| `AppColors` | `lib/core/theme/app_colors.dart` | `navy`, `orange`, `purple`, `teal`, `surfacePrimaryDark`, `surfaceSecondaryDark`, `surfaceElevatedDark`, `surfacePrimaryLight`, `surfaceSecondaryLight`, `actionPrimary`, `actionDestructive`, `statusSuccess`, `statusWarning`, `statusError` |
| `AppTypography` | `lib/core/theme/app_typography.dart` | `displayLarge`, `displayMedium`, `headlineLarge`, `titleLarge`, `titleMedium`, `bodyLarge`, `bodyMedium`, `bodySmall`, `labelLarge`, `labelMedium` (explicit `Cairo` font & zero negative tracking) |
| `AppRadius` | `lib/core/theme/app_radius.dart` | `xs` (4), `sm` (8), `md` (12), `lg` (16), `xl` (20), `xxl` (24), `topSheet` (32) |
| `AppSpacing` | `lib/core/theme/app_spacing.dart` | `xxs` (4), `xs` (8), `sm` (12), `md` (16), `lg` (20), `xl` (24), `xxl` (32), `screenPadding`, `cardPadding` |
| `AppElevations` | `lib/core/theme/app_elevations.dart` | `subtle`, `medium`, `elevated`, `tealGlow` |
| `AppMotion` | `lib/core/theme/app_motion.dart` | `instant`, `fast`, `medium`, `slow`, `curveStandard`, `curveDecelerate`, `curveBounce`, `duration(context, d)` |
| `DesignSystem` | `lib/core/theme/design_system.dart` | Central design token barrel, `GlassContainer` with accessibility fallbacks, legacy component adapters |

---

## 2. Reusable V2 Components

| Component | File Path | Key Constructors & Options | Usage Guidelines |
| :--- | :--- | :--- | :--- |
| `ShoofhaButton` | `lib/core/widgets/shoofha_buttons.dart` | `.primary()`, `.secondary()`, `.tertiary()`, `.destructive()`, `isLoading`, `isDisabled`, `isCompact`, `isFullWidth` | Primary call to action, form submit buttons, dialog actions. |
| `ShoofhaIconButton` | `lib/core/widgets/shoofha_buttons.dart` | `icon`, `onPressed`, `semanticLabel`, `size`, `color` | Header back buttons, close buttons, trailing icons. Requires `semanticLabel`. |
| `ShoofhaTextField` | `lib/core/widgets/shoofha_inputs.dart` | `controller`, `hintText`, `labelText`, `errorText`, `helperText`, `prefixIcon`, `isPassword`, `isNumeric`, `maxLines` | All form inputs, search bars, text entries. Reserved error space prevents layout jump. |
| `ShoofhaCard` | `lib/core/widgets/shoofha_cards.dart` | `.standard()`, `.elevated()`, `.interactive()`, `.selection()`, `isSelected`, `onTap`, `borderRadius` | Grid items, product listings, settings cards. Avoids continuous blur filters. |
| `ShoofhaBottomSheet` | `lib/core/widgets/shoofha_sheets_dialogs.dart` | `showAdaptiveSheet(context, child, title)` | Modal sheets, filter sheets, account switchers. Keyboard-avoiding with drag handle. |
| `ShoofhaDialog` | `lib/core/widgets/shoofha_sheets_dialogs.dart` | `showConfirmation(context, title, message, isDestructive)` | Confirmation prompts before destructive or critical user actions. |
| `ShoofhaChip` | `lib/core/widgets/shoofha_chips_badges.dart` | `label`, `isSelected`, `onTap`, `icon`, `counter` | Category filters, tags, multi-select options. |
| `ShoofhaBadge` | `lib/core/widgets/shoofha_chips_badges.dart` | `label`, `backgroundColor`, `textColor` | Verification badges, unread counter pills. |
| `ShoofhaStateView` | `lib/core/widgets/shoofha_system_states.dart` | `.loading()`, `.empty()`, `.recoverableError()`, `.offline()`, `.unavailable()` | Embedded page states, empty lists, connection errors, prototype fallbacks. Debug-only diagnostic link (`kDebugMode`). |
| `ShoofhaPageShell` | `lib/core/widgets/shoofha_page_shell.dart` | `body`, `title`, `appBarVariant`, `actions`, `offlineMessage`, `isLoading` | Top-level screen wrapper ensuring consistent safe areas, app bars, and offline banners. |
