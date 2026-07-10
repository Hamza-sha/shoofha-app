import 'package:flutter/services.dart';

/// Smart haptic feedback — 4 levels for different contexts
class ShoofhaHaptics {
  ShoofhaHaptics._();

  /// Tab switching, chip selection, minor toggles
  static void selection() => HapticFeedback.selectionClick();

  /// Regular button taps, card presses
  static void light() => HapticFeedback.lightImpact();

  /// Important actions: add to cart, follow, like
  static void medium() => HapticFeedback.mediumImpact();

  /// Major actions: checkout, order complete, delete
  static void heavy() => HapticFeedback.heavyImpact();
}
