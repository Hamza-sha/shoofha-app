import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shoofha/core/theme/app_colors.dart';
import 'package:shoofha/core/widgets/shoofha_buttons.dart';

enum ShoofhaStateType {
  loading,
  empty,
  filteredEmpty,
  recoverableError,
  fatalError,
  offline,
  unavailable,
  permissionDenied,
  accountRestricted,
  deletedContent
}

/// Shared V2 System States View (Loading, Empty, Errors, Offline, Unavailable, Diagnostics)
class ShoofhaStateView extends StatelessWidget {
  final ShoofhaStateType type;
  final String title;
  final String description;
  final String? actionLabel;
  final VoidCallback? onAction;
  final IconData? customIcon;
  final String? diagnosticDetails;

  const ShoofhaStateView({
    super.key,
    required this.type,
    required this.title,
    required this.description,
    this.actionLabel,
    this.onAction,
    this.customIcon,
    this.diagnosticDetails,
  });

  const ShoofhaStateView.loading({
    super.key,
    this.title = 'جاري التحميل...',
    this.description = 'يرجى الانتظار لحين جلب البيانات',
    this.actionLabel,
    this.onAction,
    this.customIcon,
    this.diagnosticDetails,
  }) : type = ShoofhaStateType.loading;

  const ShoofhaStateView.empty({
    super.key,
    this.title = 'لا يوجد محتوى',
    this.description = 'لم نجد أي عناصر لعرضها في الوقت الحالي',
    this.actionLabel = 'تحديث',
    this.onAction,
    this.customIcon = Icons.inbox_outlined,
    this.diagnosticDetails,
  }) : type = ShoofhaStateType.empty;

  const ShoofhaStateView.recoverableError({
    super.key,
    this.title = 'تعذر الاتصال بالخادم',
    this.description = 'يرجى التحقق من اتصال الإنترنت وإعادة المحاولة',
    this.actionLabel = 'إعادة المحاولة',
    required this.onAction,
    this.customIcon = Icons.wifi_off_rounded,
    this.diagnosticDetails,
  }) : type = ShoofhaStateType.recoverableError;

  const ShoofhaStateView.offline({
    super.key,
    this.title = 'أنت غير متصل بالإنترنت',
    this.description = 'تأكد من تفعيل الاتصال بالشبكة للمتابعة',
    this.actionLabel = 'إعادة المحاولة',
    this.onAction,
    this.customIcon = Icons.signal_cellular_connected_no_internet_4_bar_rounded,
    this.diagnosticDetails,
  }) : type = ShoofhaStateType.offline;

  const ShoofhaStateView.unavailable({
    super.key,
    this.title = 'هذه الميزة تحت التطوير',
    this.description = 'سيتم تفعيل هذه التجربة قريباً في التحديث القادم',
    this.actionLabel = 'العودة للرئيسية',
    this.onAction,
    this.customIcon = Icons.construction_rounded,
    this.diagnosticDetails,
  }) : type = ShoofhaStateType.unavailable;

  @override
  Widget build(BuildContext context) {
    final isLight = Theme.of(context).brightness == Brightness.light;

    IconData icon = customIcon ?? _getDefaultIcon();
    Color iconColor = _getIconColor();

    // Guard developer diagnostics UI strictly using kDebugMode
    final showDiagnostics = kDebugMode && (diagnosticDetails != null && diagnosticDetails!.isNotEmpty);

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            if (type == ShoofhaStateType.loading) ...[
              const SizedBox(
                width: 48,
                height: 48,
                child: CircularProgressIndicator(
                  strokeWidth: 3.5,
                  valueColor: AlwaysStoppedAnimation<Color>(AppColors.teal),
                ),
              ),
            ] else ...[
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: iconColor.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: iconColor, size: 36),
              ),
            ],
            const SizedBox(height: 20),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: isLight ? AppColors.navy : Colors.white,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              description,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 13,
                height: 1.45,
                color: isLight ? AppColors.textSecondaryLight : AppColors.textSecondaryDark,
              ),
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 24),
              ShoofhaButton(
                label: actionLabel!,
                onPressed: onAction,
                isCompact: true,
                variant: type == ShoofhaStateType.recoverableError || type == ShoofhaStateType.offline
                    ? ShoofhaButtonVariant.primary
                    : ShoofhaButtonVariant.secondary,
              ),
            ],
            if (showDiagnostics) ...[
              const SizedBox(height: 24),
              GestureDetector(
                onTap: () {
                  showDialog(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: const Text('تشخيص المطور', style: TextStyle(fontFamily: 'Cairo')),
                      content: SingleChildScrollView(
                        child: Text(diagnosticDetails!, style: const TextStyle(fontSize: 12, fontFamily: 'monospace')),
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.of(ctx).pop(),
                          child: const Text('إغلاق'),
                        )
                      ],
                    ),
                  );
                },
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.bug_report_outlined, size: 14, color: isLight ? AppColors.textMutedLight : AppColors.textMutedDark),
                    const SizedBox(width: 4),
                    Text(
                      'عرض بيانات التشخيص للمطور',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 11,
                        color: isLight ? AppColors.textMutedLight : AppColors.textMutedDark,
                        decoration: TextDecoration.underline,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  IconData _getDefaultIcon() {
    switch (type) {
      case ShoofhaStateType.loading:
        return Icons.hourglass_top_rounded;
      case ShoofhaStateType.empty:
      case ShoofhaStateType.filteredEmpty:
        return Icons.inbox_outlined;
      case ShoofhaStateType.recoverableError:
      case ShoofhaStateType.fatalError:
        return Icons.error_outline_rounded;
      case ShoofhaStateType.offline:
        return Icons.wifi_off_rounded;
      case ShoofhaStateType.unavailable:
        return Icons.construction_rounded;
      case ShoofhaStateType.permissionDenied:
      case ShoofhaStateType.accountRestricted:
        return Icons.lock_outline_rounded;
      case ShoofhaStateType.deletedContent:
        return Icons.delete_outline_rounded;
    }
  }

  Color _getIconColor() {
    switch (type) {
      case ShoofhaStateType.loading:
        return AppColors.teal;
      case ShoofhaStateType.empty:
      case ShoofhaStateType.filteredEmpty:
        return AppColors.purple;
      case ShoofhaStateType.recoverableError:
      case ShoofhaStateType.fatalError:
        return AppColors.statusError;
      case ShoofhaStateType.offline:
        return AppColors.orange;
      case ShoofhaStateType.unavailable:
        return AppColors.teal;
      case ShoofhaStateType.permissionDenied:
      case ShoofhaStateType.accountRestricted:
        return AppColors.orange;
      case ShoofhaStateType.deletedContent:
        return AppColors.greyText;
    }
  }
}
