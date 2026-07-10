import 'package:flutter/material.dart';
import 'package:shoofha/core/theme/app_colors.dart';

class PremiumDialog {
  static Future<T?> showConfirm<T>(
    BuildContext context, {
    required String title,
    required String content,
    String? confirmLabel,
    String? cancelLabel,
    IconData? icon,
    Color? iconColor,
    bool isDestructive = false,
  }) {
    final theme = Theme.of(context);
    final isLight = theme.brightness == Brightness.light;
    final primaryColor = isDestructive ? Colors.red : AppColors.teal;
    final resolvedIconColor = iconColor ?? (isDestructive ? Colors.red : AppColors.teal);

    return showGeneralDialog<T>(
      context: context,
      barrierDismissible: true,
      barrierLabel: '',
      barrierColor: Colors.black.withValues(alpha: 0.6),
      transitionDuration: const Duration(milliseconds: 300),
      pageBuilder: (ctx, anim1, anim2) => const SizedBox.shrink(),
      transitionBuilder: (ctx, anim1, anim2, child) {
        final curve = Curves.easeOutBack.transform(anim1.value);
        return Transform.scale(
          scale: curve,
          child: Opacity(
            opacity: anim1.value.clamp(0.0, 1.0),
            child: Directionality(
              textDirection: Directionality.of(context),
              child: AlertDialog(
                backgroundColor: isLight ? Colors.white : const Color(0xFF0F1535),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(24),
                  side: BorderSide(
                    color: Colors.white.withValues(alpha: isLight ? 0.05 : 0.08),
                    width: 1.5,
                  ),
                ),
                icon: icon != null
                    ? Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: resolvedIconColor.withValues(alpha: 0.1),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          icon,
                          color: resolvedIconColor,
                          size: 32,
                        ),
                      )
                    : null,
                title: Text(
                  title,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    fontSize: 18,
                    color: isLight ? AppColors.navy : Colors.white,
                  ),
                  textAlign: TextAlign.center,
                ),
                content: Text(
                  content,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontSize: 14,
                    color: isLight ? AppColors.greyText : Colors.white.withValues(alpha: 0.7),
                  ),
                  textAlign: TextAlign.center,
                ),
                actionsAlignment: MainAxisAlignment.spaceEvenly,
                actions: [
                  if (cancelLabel != null)
                    TextButton(
                      onPressed: () => Navigator.of(ctx).pop(false as T),
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                      ),
                      child: Text(
                        cancelLabel,
                        style: TextStyle(
                          color: isLight ? AppColors.greyText : Colors.white.withValues(alpha: 0.6),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  if (confirmLabel != null)
                    ElevatedButton(
                      onPressed: () => Navigator.of(ctx).pop(true as T),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: primaryColor,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: Text(
                        confirmLabel,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  static Future<void> showNotification(
    BuildContext context, {
    required String title,
    required String content,
    String? confirmLabel,
    IconData? icon,
    Color? iconColor,
  }) {
    final theme = Theme.of(context);
    final isLight = theme.brightness == Brightness.light;
    final resolvedIconColor = iconColor ?? AppColors.teal;

    return showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: '',
      barrierColor: Colors.black.withValues(alpha: 0.6),
      transitionDuration: const Duration(milliseconds: 300),
      pageBuilder: (ctx, anim1, anim2) => const SizedBox.shrink(),
      transitionBuilder: (ctx, anim1, anim2, child) {
        final curve = Curves.easeOutBack.transform(anim1.value);
        return Transform.scale(
          scale: curve,
          child: Opacity(
            opacity: anim1.value.clamp(0.0, 1.0),
            child: Directionality(
              textDirection: Directionality.of(context),
              child: AlertDialog(
                backgroundColor: isLight ? Colors.white : const Color(0xFF0F1535),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(24),
                  side: BorderSide(
                    color: Colors.white.withValues(alpha: isLight ? 0.05 : 0.08),
                    width: 1.5,
                  ),
                ),
                icon: icon != null
                    ? Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: resolvedIconColor.withValues(alpha: 0.1),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          icon,
                          color: resolvedIconColor,
                          size: 32,
                        ),
                      )
                    : null,
                title: Text(
                  title,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    fontSize: 18,
                    color: isLight ? AppColors.navy : Colors.white,
                  ),
                  textAlign: TextAlign.center,
                ),
                content: Text(
                  content,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontSize: 14,
                    color: isLight ? AppColors.greyText : Colors.white.withValues(alpha: 0.7),
                  ),
                  textAlign: TextAlign.center,
                ),
                actionsAlignment: MainAxisAlignment.center,
                actions: [
                  ElevatedButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.teal,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: Text(
                      confirmLabel ?? 'موافق',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
