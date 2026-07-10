// core/theme/app_spacing.dart
//
// Spacing scale for Shoofha. All paddings/margins/gaps should pick a value
// from this scale instead of hand-rolling pixel numbers, so the UI stays
// on an 8pt grid and visual rhythm is predictable across screens.
//
// Many existing screens still use the legacy `w * 0.XX` pattern (width-
// relative spacing). New code and refactors should prefer these tokens.
// If you truly need responsive sizing (e.g. for inside a reel card that
// must scale with device width), use [AppSpacing.scaled] which multiplies
// a token by the screen-width ratio.
library;

import 'package:flutter/widgets.dart';

class AppSpacing {
  AppSpacing._();

  /// 4pt — hair-line separations inside a compact chip.
  static const double xxs = 4.0;

  /// 8pt — tight gap between related inline items (icon + label).
  static const double xs = 8.0;

  /// 12pt — default gap between list rows / form fields.
  static const double sm = 12.0;

  /// 16pt — default screen padding (the most common value in the app).
  static const double md = 16.0;

  /// 20pt — section padding on content-heavy screens.
  static const double lg = 20.0;

  /// 24pt — comfortable breathing room between major sections.
  static const double xl = 24.0;

  /// 32pt — hero / header breathing room.
  static const double xxl = 32.0;

  /// 40pt — reserved for splash-style layouts.
  static const double xxxl = 40.0;

  /// Screen padding the whole app uses by default.
  static const EdgeInsets screenPadding = EdgeInsets.symmetric(
    horizontal: md,
    vertical: sm,
  );

  /// Card inner padding.
  static const EdgeInsets cardPadding = EdgeInsets.all(md);

  /// Returns a width-relative version of a token so it still adapts to
  /// very narrow or very wide devices. Use only when absolute sizing
  /// really breaks the layout — default to the raw tokens otherwise.
  static double scaled(BuildContext context, double token) {
    final w = MediaQuery.sizeOf(context).width;
    // 390 ≈ iPhone 14 logical width, the app's visual baseline.
    return token * (w / 390.0);
  }
}
