import 'package:flutter/material.dart';
import 'package:shoofha/core/theme/app_colors.dart';
import 'package:shoofha/core/theme/app_motion.dart';

enum ShoofhaButtonVariant { primary, secondary, tertiary, destructive }

/// Shared V2 Button component supporting primary, secondary, tertiary, and destructive variants,
/// compact and full-width layouts, loading spinners, disabled states, and accessible touch targets.
class ShoofhaButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final ShoofhaButtonVariant variant;
  final IconData? icon;
  final bool isLoading;
  final bool isDisabled;
  final bool isCompact;
  final bool isFullWidth;
  final String? semanticLabel;

  const ShoofhaButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.variant = ShoofhaButtonVariant.primary,
    this.icon,
    this.isLoading = false,
    this.isDisabled = false,
    this.isCompact = false,
    this.isFullWidth = false,
    this.semanticLabel,
  });

  const ShoofhaButton.primary({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.isLoading = false,
    this.isDisabled = false,
    this.isCompact = false,
    this.isFullWidth = false,
    this.semanticLabel,
  }) : variant = ShoofhaButtonVariant.primary;

  const ShoofhaButton.secondary({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.isLoading = false,
    this.isDisabled = false,
    this.isCompact = false,
    this.isFullWidth = false,
    this.semanticLabel,
  }) : variant = ShoofhaButtonVariant.secondary;

  const ShoofhaButton.tertiary({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.isLoading = false,
    this.isDisabled = false,
    this.isCompact = false,
    this.isFullWidth = false,
    this.semanticLabel,
  }) : variant = ShoofhaButtonVariant.tertiary;

  const ShoofhaButton.destructive({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.isLoading = false,
    this.isDisabled = false,
    this.isCompact = false,
    this.isFullWidth = false,
    this.semanticLabel,
  }) : variant = ShoofhaButtonVariant.destructive;

  @override
  Widget build(BuildContext context) {
    final effectiveOnPressed = (isDisabled || isLoading) ? null : onPressed;

    final verticalPadding = isCompact ? 10.0 : 14.0;
    final horizontalPadding = isCompact ? 14.0 : 20.0;

    Widget child = Row(
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: isFullWidth ? MainAxisSize.max : MainAxisSize.min,
      children: [
        if (isLoading) ...[
          SizedBox(
            width: isCompact ? 14 : 18,
            height: isCompact ? 14 : 18,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              valueColor: AlwaysStoppedAnimation<Color>(_getLabelColor(context)),
            ),
          ),
          const SizedBox(width: 8),
        ] else if (icon != null) ...[
          Icon(icon, size: isCompact ? 16 : 18, color: _getLabelColor(context)),
          const SizedBox(width: 8),
        ],
        Text(
          label,
          style: TextStyle(
            color: _getLabelColor(context),
            fontFamily: 'Cairo',
            fontSize: isCompact ? 12 : 14,
            fontWeight: FontWeight.w700,
            height: 1.3,
          ),
        ),
      ],
    );

    Widget buttonWidget;

    switch (variant) {
      case ShoofhaButtonVariant.primary:
        buttonWidget = AnimatedContainer(
          duration: AppMotion.duration(context, AppMotion.fast),
          decoration: BoxDecoration(
            gradient: isDisabled
                ? null
                : const LinearGradient(
                    colors: [AppColors.teal, AppColors.purple],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
            color: isDisabled ? AppColors.actionDisabled.withValues(alpha: 0.3) : null,
            borderRadius: BorderRadius.circular(isCompact ? 12 : 16),
            boxShadow: (isDisabled || isLoading)
                ? null
                : [
                    BoxShadow(
                      color: AppColors.teal.withValues(alpha: 0.25),
                      blurRadius: 12,
                      spreadRadius: 1,
                    ),
                  ],
          ),
          child: ElevatedButton(
            onPressed: effectiveOnPressed,
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.transparent,
              shadowColor: Colors.transparent,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(isCompact ? 12 : 16)),
              padding: EdgeInsets.symmetric(vertical: verticalPadding, horizontal: horizontalPadding),
              minimumSize: Size(isCompact ? 64 : 88, 48),
            ),
            child: child,
          ),
        );
        break;

      case ShoofhaButtonVariant.secondary:
        buttonWidget = OutlinedButton(
          onPressed: effectiveOnPressed,
          style: OutlinedButton.styleFrom(
            side: BorderSide(
              color: isDisabled
                  ? AppColors.actionDisabled.withValues(alpha: 0.3)
                  : AppColors.teal,
              width: 1.2,
            ),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(isCompact ? 12 : 16)),
            padding: EdgeInsets.symmetric(vertical: verticalPadding, horizontal: horizontalPadding),
            minimumSize: Size(isCompact ? 64 : 88, 48),
          ),
          child: child,
        );
        break;

      case ShoofhaButtonVariant.tertiary:
        buttonWidget = TextButton(
          onPressed: effectiveOnPressed,
          style: TextButton.styleFrom(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(isCompact ? 12 : 16)),
            padding: EdgeInsets.symmetric(vertical: verticalPadding, horizontal: horizontalPadding),
            minimumSize: Size(isCompact ? 48 : 64, 48),
          ),
          child: child,
        );
        break;

      case ShoofhaButtonVariant.destructive:
        buttonWidget = ElevatedButton(
          onPressed: effectiveOnPressed,
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.actionDestructive,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(isCompact ? 12 : 16)),
            padding: EdgeInsets.symmetric(vertical: verticalPadding, horizontal: horizontalPadding),
            minimumSize: Size(isCompact ? 64 : 88, 48),
          ),
          child: child,
        );
        break;
    }

    return Semantics(
      button: true,
      enabled: !isDisabled && !isLoading,
      label: semanticLabel ?? label,
      child: isFullWidth ? SizedBox(width: double.infinity, child: buttonWidget) : buttonWidget,
    );
  }

  Color _getLabelColor(BuildContext context) {
    if (isDisabled) return AppColors.actionDisabled;

    switch (variant) {
      case ShoofhaButtonVariant.primary:
      case ShoofhaButtonVariant.destructive:
        return Colors.white;
      case ShoofhaButtonVariant.secondary:
      case ShoofhaButtonVariant.tertiary:
        return AppColors.teal;
    }
  }
}

/// Accessible Icon Button with enforced minimum 48px touch target and semantic label
class ShoofhaIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onPressed;
  final String semanticLabel;
  final Color? color;
  final double size;

  const ShoofhaIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    required this.semanticLabel,
    this.color,
    this.size = 22.0,
  });

  @override
  Widget build(BuildContext context) {
    final isLight = Theme.of(context).brightness == Brightness.light;

    return Semantics(
      button: true,
      enabled: onPressed != null,
      label: semanticLabel,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          width: 48,
          height: 48,
          alignment: Alignment.center,
          child: Icon(
            icon,
            size: size,
            color: color ?? (isLight ? AppColors.navy : Colors.white),
          ),
        ),
      ),
    );
  }
}
