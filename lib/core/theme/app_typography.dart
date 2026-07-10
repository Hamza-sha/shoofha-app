// core/theme/app_typography.dart
//
// Semantic typography scale for Shoofha. Instead of writing
// `TextStyle(fontSize: w * 0.045, fontWeight: FontWeight.w700)` inline,
// refer to a token here — e.g. `AppTypography.titleLarge(context)` —
// so every "page title" across the app renders at the same size/weight
// and respects the current theme's onSurface color automatically.
//
// These tokens are also wired into the Material textTheme via
// [AppTypography.buildTextTheme], so `Theme.of(context).textTheme.titleLarge`
// returns the same style.
library;

import 'package:flutter/material.dart';

class AppTypography {
  AppTypography._();

  // ===== Raw font sizes (keep in one place so redesigns are a single edit) =====
  static const double _displayLarge = 32.0;
  static const double _displayMedium = 28.0;
  static const double _headlineLarge = 24.0;
  static const double _headlineMedium = 20.0;
  static const double _titleLarge = 18.0;
  static const double _titleMedium = 16.0;
  static const double _titleSmall = 14.0;
  static const double _bodyLarge = 16.0;
  static const double _bodyMedium = 14.0;
  static const double _bodySmall = 12.0;
  static const double _labelLarge = 14.0;
  static const double _labelMedium = 12.0;
  static const double _labelSmall = 11.0;

  // ===== Context-free styles (for quick inline use where a context-bound
  // version is awkward, e.g. inside a const-like styles list). They use
  // inherited color, so the owning widget's DefaultTextStyle or the theme
  // will still colour them correctly at render time. =====

  static const TextStyle displayLarge = TextStyle(
    fontSize: _displayLarge,
    fontWeight: FontWeight.w700,
    height: 1.15,
  );

  static const TextStyle displayMedium = TextStyle(
    fontSize: _displayMedium,
    fontWeight: FontWeight.w700,
    height: 1.2,
  );

  static const TextStyle headlineLarge = TextStyle(
    fontSize: _headlineLarge,
    fontWeight: FontWeight.w700,
    height: 1.25,
  );

  static const TextStyle headlineMedium = TextStyle(
    fontSize: _headlineMedium,
    fontWeight: FontWeight.w700,
    height: 1.3,
  );

  static const TextStyle titleLarge = TextStyle(
    fontSize: _titleLarge,
    fontWeight: FontWeight.w600,
    height: 1.3,
  );

  static const TextStyle titleMedium = TextStyle(
    fontSize: _titleMedium,
    fontWeight: FontWeight.w600,
    height: 1.35,
  );

  static const TextStyle titleSmall = TextStyle(
    fontSize: _titleSmall,
    fontWeight: FontWeight.w600,
    height: 1.4,
  );

  static const TextStyle bodyLarge = TextStyle(
    fontSize: _bodyLarge,
    fontWeight: FontWeight.w400,
    height: 1.45,
  );

  static const TextStyle bodyMedium = TextStyle(
    fontSize: _bodyMedium,
    fontWeight: FontWeight.w400,
    height: 1.45,
  );

  static const TextStyle bodySmall = TextStyle(
    fontSize: _bodySmall,
    fontWeight: FontWeight.w400,
    height: 1.45,
  );

  static const TextStyle labelLarge = TextStyle(
    fontSize: _labelLarge,
    fontWeight: FontWeight.w600,
    height: 1.35,
    letterSpacing: 0.1,
  );

  static const TextStyle labelMedium = TextStyle(
    fontSize: _labelMedium,
    fontWeight: FontWeight.w600,
    height: 1.35,
    letterSpacing: 0.1,
  );

  static const TextStyle labelSmall = TextStyle(
    fontSize: _labelSmall,
    fontWeight: FontWeight.w600,
    height: 1.35,
    letterSpacing: 0.1,
  );

  /// Build a Material TextTheme mapping so every screen that reads
  /// `Theme.of(context).textTheme.XYZ` gets our tokens for free. The
  /// `baseColor` is folded into every style so colour also stays
  /// consistent between light / dark themes.
  static TextTheme buildTextTheme(TextTheme base, {required Color baseColor}) {
    return base.copyWith(
      displayLarge: displayLarge.copyWith(color: baseColor),
      displayMedium: displayMedium.copyWith(color: baseColor),
      displaySmall: headlineLarge.copyWith(color: baseColor),
      headlineLarge: headlineLarge.copyWith(color: baseColor),
      headlineMedium: headlineMedium.copyWith(color: baseColor),
      headlineSmall: titleLarge.copyWith(color: baseColor),
      titleLarge: titleLarge.copyWith(color: baseColor),
      titleMedium: titleMedium.copyWith(color: baseColor),
      titleSmall: titleSmall.copyWith(color: baseColor),
      bodyLarge: bodyLarge.copyWith(color: baseColor),
      bodyMedium: bodyMedium.copyWith(color: baseColor),
      bodySmall: bodySmall.copyWith(color: baseColor),
      labelLarge: labelLarge.copyWith(color: baseColor),
      labelMedium: labelMedium.copyWith(color: baseColor),
      labelSmall: labelSmall.copyWith(color: baseColor),
    );
  }
}
