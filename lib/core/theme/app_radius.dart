// core/theme/app_radius.dart
//
// Corner-radius scale for Shoofha V2.
// Pick a token instead of hand-writing BorderRadius.circular(N)
// to ensure visual consistency across cards, chips, buttons, and sheets.
library;

import 'package:flutter/widgets.dart';

class AppRadius {
  AppRadius._();

  /// 4pt — pill insets, tiny tag corners.
  static const double xs = 4.0;

  /// 8pt — inline chips, small badges.
  static const double sm = 8.0;

  /// 12pt — form fields, tertiary buttons.
  static const double md = 12.0;

  /// 16pt — primary buttons, inputs (matches app_theme default).
  static const double lg = 16.0;

  /// 20pt — cards (matches V2 CardTheme).
  static const double xl = 20.0;

  /// 24pt — chips (matches V2 ChipTheme), sheets.
  static const double xxl = 24.0;

  /// 32pt — large hero cards, bottom-sheet top corners.
  static const double xxxl = 32.0;

  // ===== Pre-built BorderRadius helpers =====

  static final BorderRadius small = BorderRadius.circular(sm);
  static final BorderRadius medium = BorderRadius.circular(md);
  static final BorderRadius large = BorderRadius.circular(lg);
  static final BorderRadius xLarge = BorderRadius.circular(xl);
  static final BorderRadius xxLarge = BorderRadius.circular(xxl);

  /// Bottom-sheet style top-only rounding.
  static const BorderRadius topSheet = BorderRadius.only(
    topLeft: Radius.circular(xxxl),
    topRight: Radius.circular(xxxl),
  );
}
