import 'package:flutter/material.dart';
import 'package:shoofha/core/theme/design_system.dart';
import 'package:shoofha/core/widgets/shoofha_buttons.dart';

/// Shared V2 Bottom Sheets and Modal Dialogs
class ShoofhaBottomSheet {
  ShoofhaBottomSheet._();

  static Future<T?> showAdaptiveSheet<T>({
    required BuildContext context,
    required Widget child,
    String? title,
    bool isScrollControlled = true,
  }) {
    final isLight = Theme.of(context).brightness == Brightness.light;

    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: isScrollControlled,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.6),
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: Container(
          decoration: BoxDecoration(
            color: isLight ? Colors.white : AppColors.surfaceSecondaryDark,
            borderRadius: AppRadius.topSheet,
            border: Border.all(
              color: isLight ? AppColors.surfaceBorderLight : AppColors.surfaceBorderDark,
            ),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 12),
                Center(
                  child: Container(
                    width: 38,
                    height: 4.5,
                    decoration: BoxDecoration(
                      color: isLight ? Colors.black26 : Colors.white24,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
                if (title != null) ...[
                  const SizedBox(height: 16),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            title,
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: isLight ? AppColors.navy : Colors.white,
                            ),
                          ),
                        ),
                        ShoofhaIconButton(
                          icon: Icons.close,
                          semanticLabel: 'إغلاق',
                          onPressed: () => Navigator.of(ctx).pop(),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 16),
                ] else ...[
                  const SizedBox(height: 12),
                ],
                Flexible(child: child),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class ShoofhaDialog {
  ShoofhaDialog._();

  static Future<bool?> showConfirmation({
    required BuildContext context,
    required String title,
    required String message,
    String confirmLabel = 'تأكيد',
    String cancelLabel = 'إلغاء',
    bool isDestructive = false,
  }) {
    final isLight = Theme.of(context).brightness == Brightness.light;

    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: isLight ? Colors.white : AppColors.surfaceSecondaryDark,
        shape: RoundedRectangleBorder(borderRadius: AppRadius.xLarge),
        title: Text(
          title,
          style: TextStyle(
            fontFamily: 'Cairo',
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: isLight ? AppColors.navy : Colors.white,
          ),
        ),
        content: Text(
          message,
          style: TextStyle(
            fontFamily: 'Cairo',
            fontSize: 13,
            height: 1.45,
            color: isLight ? Colors.black87 : Colors.white70,
          ),
        ),
        actions: [
          ShoofhaButton.tertiary(
            label: cancelLabel,
            isCompact: true,
            onPressed: () => Navigator.of(ctx).pop(false),
          ),
          ShoofhaButton(
            label: confirmLabel,
            isCompact: true,
            variant: isDestructive ? ShoofhaButtonVariant.destructive : ShoofhaButtonVariant.primary,
            onPressed: () => Navigator.of(ctx).pop(true),
          ),
        ],
      ),
    );
  }
}
