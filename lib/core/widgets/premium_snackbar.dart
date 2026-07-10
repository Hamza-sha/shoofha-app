import 'package:flutter/material.dart';
import 'package:shoofha/core/theme/app_colors.dart';

enum SnackBarType { success, error, info }

class PremiumSnackBar {
  static ScaffoldFeatureController<SnackBar, SnackBarClosedReason> show(
    BuildContext context, {
    required String message,
    SnackBarType type = SnackBarType.info,
    Duration duration = const Duration(seconds: 3),
    String? actionLabel,
    VoidCallback? onActionPressed,
    bool clearQueue = true,
  }) {
    Theme.of(context);

    // Pick colors and icons based on type
    final Color bgColor;
    final Color iconColor;
    final IconData icon;
    final List<Color> gradientColors;

    switch (type) {
      case SnackBarType.success:
        bgColor = AppColors.teal;
        iconColor = Colors.white;
        icon = Icons.check_circle_rounded;
        gradientColors = [
          AppColors.teal,
          const Color(0xFF2DA39B),
        ];
        break;
      case SnackBarType.error:
        bgColor = const Color(0xFFE53935);
        iconColor = Colors.white;
        icon = Icons.error_outline_rounded;
        gradientColors = [
          const Color(0xFFE53935),
          const Color(0xFFD32F2F),
        ];
        break;
      case SnackBarType.info:
        bgColor = AppColors.navy;
        iconColor = Colors.white;
        icon = Icons.info_outline_rounded;
        gradientColors = [
          AppColors.navy,
          AppColors.purple,
        ];
        break;
    }

    final snackBar = SnackBar(
      backgroundColor: Colors.transparent,
      elevation: 0,
      behavior: SnackBarBehavior.floating,
      duration: duration,
      margin: const EdgeInsets.all(16),
      content: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0.0, end: 1.0),
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOutBack,
        builder: (context, val, child) {
          return Transform.scale(
            scale: val,
            child: Opacity(
              opacity: val.clamp(0.0, 1.0),
              child: child,
            ),
          );
        },
        child: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: gradientColors,
              begin: Alignment.centerRight,
              end: Alignment.centerLeft,
            ),
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: bgColor.withValues(alpha: 0.35),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Material(
            color: Colors.transparent,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Row(
                children: [
                  TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0.0, end: 1.0),
                    duration: const Duration(milliseconds: 500),
                    curve: Curves.elasticOut,
                    builder: (context, scale, child) {
                      return Transform.scale(
                        scale: scale,
                        child: child,
                      );
                    },
                    child: Icon(
                      icon,
                      color: iconColor,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      message,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (actionLabel != null && onActionPressed != null) ...[
                    const SizedBox(width: 8),
                    TextButton(
                      onPressed: () {
                        ScaffoldMessenger.of(context).hideCurrentSnackBar();
                        onActionPressed();
                      },
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        backgroundColor: Colors.white.withValues(alpha: 0.15),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      child: Text(
                        actionLabel,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );

    final messenger = ScaffoldMessenger.of(context);
    if (clearQueue) {
      messenger.clearSnackBars();
    } else {
      messenger.hideCurrentSnackBar();
    }
    return messenger.showSnackBar(snackBar);
  }
}

