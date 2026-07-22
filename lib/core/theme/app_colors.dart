import 'package:flutter/material.dart';

/// ألوان الهوية البصرية ونظام التصميم V2 لتطبيق Shoofha
class AppColors {
  AppColors._();

  // --- الهوية البصرية الأساسية ---
  static const navy = Color(0xFF1B2757);
  static const orange = Color(0xFFF5A623);
  static const purple = Color(0xFF8C3FAF);
  static const teal = Color(0xFF3DB0A6);
  static const white = Color(0xFFFFFFFF);

  // --- ألوان مساعدة ومحايدة ---
  static const greyLight = Color(0xFFF2F4F7);
  static const greyText = Color(0xFF777B8A);
  static const greyDark = Color(0xFF1F2232);

  // --- Semantic Surface Tokens (Dark Mode Baseline) ---
  static const surfacePrimaryDark = Color(0xFF080914); // Deep Velvet
  static const surfaceSecondaryDark = Color(0xFF0F1121);
  static const surfaceElevatedDark = Color(0xFF161930);
  static const surfaceBorderDark = Color(0xFF242845);

  // --- Semantic Surface Tokens (Light Mode) ---
  static const surfacePrimaryLight = Color(0xFFFFFFFF);
  static const surfaceSecondaryLight = Color(0xFFF8F9FC);
  static const surfaceElevatedLight = Color(0xFFFFFFFF);
  static const surfaceBorderLight = Color(0xFFE2E8F0);

  // --- Semantic Text Tokens ---
  static const textPrimaryDark = Color(0xFFFFFFFF);
  static const textSecondaryDark = Color(0xB3FFFFFF);
  static const textMutedDark = Color(0x8CFFFFFF);

  static const textPrimaryLight = Color(0xFF1B2757);
  static const textSecondaryLight = Color(0xFF475569);
  static const textMutedLight = Color(0xFF94A3B8);

  // --- Actions & Buttons ---
  static const actionPrimary = teal;
  static const actionSecondary = purple;
  static const actionAccent = orange;
  static const actionDestructive = Color(0xFFFF4D4F);
  static const actionDisabled = Color(0xFF8C98A4);

  // --- Semantic Status Colors ---
  static const statusSuccess = Color(0xFF20C997);
  static const statusWarning = Color(0xFFFFC107);
  static const statusInfo = Color(0xFF1890FF);
  static const statusError = Color(0xFFFF4D4F);

  // --- Interactive Focus & Overlays ---
  static const focusRing = Color(0xFF3DB0A6);
  static const shadowColor = Color(0x1F000000);
  static const overlayStrong = Color(0x99000000);
  static const overlayMedium = Color(0x59000000);
  static const borderOnDark = Color(0x1FFFFFFF);
}
