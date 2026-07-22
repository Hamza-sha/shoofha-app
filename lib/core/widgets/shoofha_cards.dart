import 'package:flutter/material.dart';
import 'package:shoofha/core/theme/app_colors.dart';
import 'package:shoofha/core/theme/app_elevations.dart';
import 'package:shoofha/core/theme/app_motion.dart';
import 'package:shoofha/core/theme/app_radius.dart';

enum ShoofhaCardVariant { standard, elevated, interactive, media, commerce, status, selection }

/// Shared V2 Card system with clear variants, solid non-blur fallbacks for performance, and RTL padding safety.
class ShoofhaCard extends StatelessWidget {
  final Widget child;
  final ShoofhaCardVariant variant;
  final VoidCallback? onTap;
  final bool isSelected;
  final EdgeInsetsGeometry? padding;
  final BorderRadius? borderRadius;
  final Color? backgroundColor;

  const ShoofhaCard({
    super.key,
    required this.child,
    this.variant = ShoofhaCardVariant.standard,
    this.onTap,
    this.isSelected = false,
    this.padding,
    this.borderRadius,
    this.backgroundColor,
  });

  const ShoofhaCard.elevated({
    super.key,
    required this.child,
    this.onTap,
    this.isSelected = false,
    this.padding,
    this.borderRadius,
    this.backgroundColor,
  }) : variant = ShoofhaCardVariant.elevated;

  const ShoofhaCard.interactive({
    super.key,
    required this.child,
    required this.onTap,
    this.isSelected = false,
    this.padding,
    this.borderRadius,
    this.backgroundColor,
  }) : variant = ShoofhaCardVariant.interactive;

  const ShoofhaCard.selection({
    super.key,
    required this.child,
    required this.onTap,
    this.isSelected = false,
    this.padding,
    this.borderRadius,
    this.backgroundColor,
  }) : variant = ShoofhaCardVariant.selection;

  @override
  Widget build(BuildContext context) {
    final isLight = Theme.of(context).brightness == Brightness.light;
    final radius = borderRadius ?? AppRadius.xLarge;

    Color bg;
    List<BoxShadow>? shadows;
    Border? border;

    switch (variant) {
      case ShoofhaCardVariant.standard:
        bg = backgroundColor ?? (isLight ? AppColors.surfaceSecondaryLight : AppColors.surfaceSecondaryDark);
        border = Border.all(color: isLight ? AppColors.surfaceBorderLight : AppColors.surfaceBorderDark);
        break;

      case ShoofhaCardVariant.elevated:
        bg = backgroundColor ?? (isLight ? Colors.white : AppColors.surfaceElevatedDark);
        shadows = isLight ? AppElevations.medium : AppElevations.elevated;
        break;

      case ShoofhaCardVariant.interactive:
        bg = backgroundColor ?? (isLight ? Colors.white : AppColors.surfaceSecondaryDark);
        border = Border.all(color: isLight ? AppColors.surfaceBorderLight : AppColors.surfaceBorderDark);
        shadows = isLight ? AppElevations.subtle : null;
        break;

      case ShoofhaCardVariant.media:
        bg = backgroundColor ?? (isLight ? Colors.black : AppColors.surfacePrimaryDark);
        break;

      case ShoofhaCardVariant.commerce:
        bg = backgroundColor ?? (isLight ? Colors.white : AppColors.surfaceSecondaryDark);
        border = Border.all(color: isLight ? AppColors.surfaceBorderLight : Colors.white12);
        shadows = isLight ? AppElevations.subtle : null;
        break;

      case ShoofhaCardVariant.status:
        bg = backgroundColor ?? (isLight ? AppColors.surfaceSecondaryLight : AppColors.surfaceSecondaryDark);
        border = Border.all(color: isLight ? AppColors.surfaceBorderLight : AppColors.surfaceBorderDark);
        break;

      case ShoofhaCardVariant.selection:
        bg = backgroundColor ?? (isSelected
            ? AppColors.teal.withValues(alpha: isLight ? 0.08 : 0.15)
            : (isLight ? AppColors.surfaceSecondaryLight : AppColors.surfaceSecondaryDark));
        border = Border.all(
          color: isSelected ? AppColors.teal : (isLight ? AppColors.surfaceBorderLight : AppColors.surfaceBorderDark),
          width: isSelected ? 2.0 : 1.0,
        );
        break;
    }

    Widget content = AnimatedContainer(
      duration: AppMotion.duration(context, AppMotion.fast),
      padding: padding ?? const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: radius,
        border: border,
        boxShadow: shadows,
      ),
      child: child,
    );

    if (onTap != null) {
      return InkWell(
        onTap: onTap,
        borderRadius: radius,
        child: content,
      );
    }

    return content;
  }
}
