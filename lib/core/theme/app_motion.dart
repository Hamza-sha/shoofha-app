import 'package:flutter/material.dart';

/// نظام الحركة والتفاعل للحركة في Shoofha V2 Motion System
class AppMotion {
  AppMotion._();

  // --- Animation Durations ---
  static const Duration instant = Duration(milliseconds: 100);
  static const Duration fast = Duration(milliseconds: 200);
  static const Duration medium = Duration(milliseconds: 350);
  static const Duration slow = Duration(milliseconds: 500);

  // --- Animation Curves ---
  static const Curve curveStandard = Curves.easeOutCubic;
  static const Curve curveDecelerate = Curves.decelerate;
  static const Curve curveBounce = Curves.elasticOut;
  static const Curve curveSheet = Curves.fastOutSlowIn;

  /// Returns effective duration respecting reduced-motion accessibility preference.
  static Duration duration(BuildContext context, Duration targetDuration) {
    final mediaQuery = MediaQuery.maybeOf(context);
    if (mediaQuery != null && (mediaQuery.disableAnimations || mediaQuery.accessibleNavigation)) {
      return Duration.zero;
    }
    return targetDuration;
  }
}
