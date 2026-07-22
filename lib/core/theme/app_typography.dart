// core/theme/app_typography.dart
//
// Arabic-First Semantic typography scale for Shoofha V2.
// Uses `Cairo` font family across all tokens with appropriate line heights
// and zero forced negative tracking for Arabic readability.
library;

import 'package:flutter/material.dart';

class AppTypography {
  AppTypography._();

  // ===== Raw font sizes =====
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

  // ===== Context-free styles =====

  static const TextStyle displayLarge = TextStyle(
    fontFamily: 'Cairo',
    fontSize: _displayLarge,
    fontWeight: FontWeight.w700,
    height: 1.15,
  );

  static const TextStyle displayMedium = TextStyle(
    fontFamily: 'Cairo',
    fontSize: _displayMedium,
    fontWeight: FontWeight.w700,
    height: 1.2,
  );

  static const TextStyle headlineLarge = TextStyle(
    fontFamily: 'Cairo',
    fontSize: _headlineLarge,
    fontWeight: FontWeight.w700,
    height: 1.25,
  );

  static const TextStyle headlineMedium = TextStyle(
    fontFamily: 'Cairo',
    fontSize: _headlineMedium,
    fontWeight: FontWeight.w700,
    height: 1.3,
  );

  static const TextStyle titleLarge = TextStyle(
    fontFamily: 'Cairo',
    fontSize: _titleLarge,
    fontWeight: FontWeight.w600,
    height: 1.3,
  );

  static const TextStyle titleMedium = TextStyle(
    fontFamily: 'Cairo',
    fontSize: _titleMedium,
    fontWeight: FontWeight.w600,
    height: 1.35,
  );

  static const TextStyle titleSmall = TextStyle(
    fontFamily: 'Cairo',
    fontSize: _titleSmall,
    fontWeight: FontWeight.w600,
    height: 1.4,
  );

  static const TextStyle bodyLarge = TextStyle(
    fontFamily: 'Cairo',
    fontSize: _bodyLarge,
    fontWeight: FontWeight.w400,
    height: 1.45,
  );

  static const TextStyle bodyMedium = TextStyle(
    fontFamily: 'Cairo',
    fontSize: _bodyMedium,
    fontWeight: FontWeight.w400,
    height: 1.45,
  );

  static const TextStyle bodySmall = TextStyle(
    fontFamily: 'Cairo',
    fontSize: _bodySmall,
    fontWeight: FontWeight.w400,
    height: 1.45,
  );

  static const TextStyle labelLarge = TextStyle(
    fontFamily: 'Cairo',
    fontSize: _labelLarge,
    fontWeight: FontWeight.w600,
    height: 1.35,
    letterSpacing: 0.0,
  );

  static const TextStyle labelMedium = TextStyle(
    fontFamily: 'Cairo',
    fontSize: _labelMedium,
    fontWeight: FontWeight.w600,
    height: 1.35,
    letterSpacing: 0.0,
  );

  static const TextStyle labelSmall = TextStyle(
    fontFamily: 'Cairo',
    fontSize: _labelSmall,
    fontWeight: FontWeight.w600,
    height: 1.35,
    letterSpacing: 0.0,
  );

  /// Build a Material TextTheme mapping so every screen that reads
  /// `Theme.of(context).textTheme.XYZ` gets our tokens for free.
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
