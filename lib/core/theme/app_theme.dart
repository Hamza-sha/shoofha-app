// core/theme/app_theme.dart
// ⚠️ This file re-exports the canonical AppTheme from app/theme.
// All theme configuration lives in lib/app/theme/app_theme.dart
// to avoid duplicate/conflicting AppTheme classes.
export 'package:shoofha/app/theme/app_theme.dart';
// Design-token barrel: import once and get spacing / radius / typography.
export 'package:shoofha/core/theme/app_spacing.dart';
export 'package:shoofha/core/theme/app_radius.dart';
export 'package:shoofha/core/theme/app_typography.dart';
export 'package:shoofha/core/theme/design_system.dart';
