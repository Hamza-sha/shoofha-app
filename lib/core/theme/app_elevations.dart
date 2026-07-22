import 'package:flutter/material.dart';
import 'package:shoofha/core/theme/app_colors.dart';

/// نظام الظلال والارتفاعات في Shoofha V2
class AppElevations {
  AppElevations._();

  static List<BoxShadow> get subtle => [
        const BoxShadow(
          color: Color(0x0C000000),
          blurRadius: 8,
          offset: Offset(0, 2),
        ),
      ];

  static List<BoxShadow> get medium => [
        const BoxShadow(
          color: Color(0x1A000000),
          blurRadius: 16,
          offset: Offset(0, 6),
        ),
      ];

  static List<BoxShadow> get elevated => [
        const BoxShadow(
          color: Color(0x2B000000),
          blurRadius: 24,
          offset: Offset(0, 10),
        ),
      ];

  static List<BoxShadow> get tealGlow => [
        BoxShadow(
          color: AppColors.teal.withValues(alpha: 0.28),
          blurRadius: 16,
          spreadRadius: 1,
        ),
      ];
}
