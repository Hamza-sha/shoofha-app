import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:shoofha/core/theme/app_colors.dart';
import 'package:shoofha/core/theme/app_radius.dart';
import 'package:shoofha/core/theme/app_spacing.dart';

export 'package:shoofha/core/theme/app_colors.dart';
export 'package:shoofha/core/theme/app_elevations.dart';
export 'package:shoofha/core/theme/app_motion.dart';
export 'package:shoofha/core/theme/app_radius.dart';
export 'package:shoofha/core/theme/app_spacing.dart';
export 'package:shoofha/core/theme/app_typography.dart';

/// Design System V2 Foundation for Shoofha
class DesignSystem {
  DesignSystem._();

  // --- Spacing Tokens ---
  static const double spaceXXS = AppSpacing.xxs;
  static const double spaceXS = AppSpacing.xs;
  static const double spaceS = AppSpacing.sm;
  static const double spaceM = AppSpacing.md;
  static const double spaceL = AppSpacing.lg;
  static const double spaceXL = AppSpacing.xl;
  static const double spaceXXL = AppSpacing.xxl;

  // --- Radius Tokens ---
  static final BorderRadius radiusCard = AppRadius.xLarge;
  static final BorderRadius radiusButton = AppRadius.large;
  static final BorderRadius radiusSheet = AppRadius.topSheet;

  // --- Theme Background & Surface Colors ---
  static const Color backgroundDeepVelvet = AppColors.surfacePrimaryDark;
  static const Color surfaceGlassDark = AppColors.surfaceSecondaryDark;

  // --- Touch Target Tokens ---
  static const double minTouchTargetSize = 48.0;

  // --- Icon & Avatar Sizes ---
  static const double iconSizeSmall = 18.0;
  static const double iconSizeMedium = 22.0;
  static const double iconSizeLarge = 28.0;
  static const double avatarSizeSmall = 32.0;
  static const double avatarSizeMedium = 44.0;
  static const double avatarSizeLarge = 64.0;

  // --- Shadows ---
  static List<BoxShadow> get premiumShadow => [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.15),
          blurRadius: 16,
          offset: const Offset(0, 8),
        ),
      ];

  static List<BoxShadow> get neonGlowTeal => [
        BoxShadow(
          color: AppColors.teal.withValues(alpha: 0.25),
          blurRadius: 12,
          spreadRadius: 1,
        ),
      ];
}

/// --- Glassmorphic Container ---
/// Allowed use cases: Floating navigation, selected media overlays, media controls, compact sheets, AI hero.
class GlassContainer extends StatelessWidget {
  final Widget child;
  final double blur;
  final double opacity;
  final BorderRadius? borderRadius;
  final Border? border;
  final EdgeInsetsGeometry? padding;
  final double? width;
  final double? height;
  final Color? color;

  const GlassContainer({
    super.key,
    required this.child,
    this.blur = 18.0,
    this.opacity = 0.04,
    this.borderRadius,
    this.border,
    this.padding,
    this.width,
    this.height,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final effectiveRadius = borderRadius ?? DesignSystem.radiusCard;
    final isLight = Theme.of(context).brightness == Brightness.light;

    final media = MediaQuery.maybeOf(context);
    final reduceBlur = media != null && (media.disableAnimations || media.accessibleNavigation);

    if (reduceBlur) {
      return Container(
        width: width,
        height: height,
        padding: padding,
        decoration: BoxDecoration(
          color: color ?? (isLight ? AppColors.surfaceSecondaryLight : AppColors.surfaceSecondaryDark),
          borderRadius: effectiveRadius,
          border: border ?? Border.all(color: isLight ? AppColors.surfaceBorderLight : AppColors.surfaceBorderDark),
        ),
        child: child,
      );
    }

    return ClipRRect(
      borderRadius: effectiveRadius,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: Container(
          width: width,
          height: height,
          padding: padding,
          decoration: BoxDecoration(
            color: (color ?? (isLight ? Colors.white : Colors.white)).withValues(alpha: opacity),
            borderRadius: effectiveRadius,
            border: border ?? Border.all(color: (isLight ? AppColors.navy : Colors.white).withValues(alpha: isLight ? 0.12 : 0.08)),
          ),
          child: child,
        ),
      ),
    );
  }
}

/// --- Legacy Compatibility Premium Button ---
class PremiumButton extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  final bool isSecondary;
  final IconData? icon;
  final bool isLoading;

  const PremiumButton({
    super.key,
    required this.label,
    this.onTap,
    this.isSecondary = false,
    this.icon,
    this.isLoading = false,
  });

  @override
  Widget build(BuildContext context) {
    final child = Row(
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (isLoading) ...[
          const SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
          ),
          const SizedBox(width: 8),
        ] else if (icon != null) ...[
          Icon(icon, color: Colors.white, size: 16),
          const SizedBox(width: 8),
        ],
        Text(
          label,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
            fontFamily: 'Cairo',
            fontSize: 13,
            height: 1.3,
          ),
        ),
      ],
    );

    if (isSecondary) {
      return OutlinedButton(
        onPressed: onTap,
        style: OutlinedButton.styleFrom(
          side: const BorderSide(color: AppColors.borderOnDark),
          shape: RoundedRectangleBorder(borderRadius: DesignSystem.radiusButton),
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 20),
          minimumSize: const Size(88, DesignSystem.minTouchTargetSize),
        ),
        child: child,
      );
    }

    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.teal, AppColors.purple],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: DesignSystem.radiusButton,
        boxShadow: DesignSystem.neonGlowTeal,
      ),
      child: ElevatedButton(
        onPressed: onTap,
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.transparent,
          shadowColor: Colors.transparent,
          shape: RoundedRectangleBorder(borderRadius: DesignSystem.radiusButton),
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 20),
          minimumSize: const Size(88, DesignSystem.minTouchTargetSize),
        ),
        child: child,
      ),
    );
  }
}

/// --- Legacy Compatibility Premium Input ---
class PremiumInput extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final IconData? icon;
  final bool isPassword;
  final TextInputType keyboardType;
  final ValueChanged<String>? onChanged;

  const PremiumInput({
    super.key,
    required this.controller,
    required this.hint,
    this.icon,
    this.isPassword = false,
    this.keyboardType = TextInputType.text,
    this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final isLight = Theme.of(context).brightness == Brightness.light;

    return TextField(
      controller: controller,
      obscureText: isPassword,
      keyboardType: keyboardType,
      onChanged: onChanged,
      style: TextStyle(
        color: isLight ? AppColors.textPrimaryLight : AppColors.textPrimaryDark,
        fontFamily: 'Cairo',
        fontSize: 13,
        height: 1.4,
      ),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(color: isLight ? AppColors.textMutedLight : AppColors.textMutedDark),
        prefixIcon: icon != null ? Icon(icon, color: isLight ? AppColors.textMutedLight : AppColors.textMutedDark, size: 18) : null,
        filled: true,
        fillColor: isLight ? AppColors.surfaceSecondaryLight : Colors.white.withValues(alpha: 0.03),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: isLight ? AppColors.surfaceBorderLight : AppColors.borderOnDark),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: isLight ? AppColors.surfaceBorderLight : AppColors.borderOnDark),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.teal),
        ),
      ),
    );
  }
}

/// --- Legacy Compatibility Status View ---
class PremiumStatusView extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String title;
  final String desc;
  final String? actionLabel;
  final VoidCallback? onAction;

  const PremiumStatusView({
    super.key,
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.desc,
    this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    final isLight = Theme.of(context).brightness == Brightness.light;

    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircleAvatar(
              radius: 36,
              backgroundColor: iconColor.withValues(alpha: 0.12),
              child: Icon(icon, color: iconColor, size: 36),
            ),
            const SizedBox(height: 18),
            Text(
              title,
              style: TextStyle(
                color: isLight ? AppColors.textPrimaryLight : AppColors.textPrimaryDark,
                fontWeight: FontWeight.bold,
                fontSize: 15,
                fontFamily: 'Cairo',
              ),
            ),
            const SizedBox(height: 8),
            Text(
              desc,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: isLight ? AppColors.textSecondaryLight : AppColors.textSecondaryDark,
                fontSize: 12,
                fontFamily: 'Cairo',
                height: 1.45,
              ),
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 24),
              PremiumButton(label: actionLabel!, onTap: onAction),
            ],
          ],
        ),
      ),
    );
  }
}
