import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:shoofha/core/api/store_api.dart';
import 'package:shoofha/core/theme/app_colors.dart';

/// Top-of-screen banner that surfaces the merchant's KYC verification state.
///
/// Renders nothing when the store is `approved` (no need to nag — the
/// dashboard is already fully unlocked). For `draft`, `pending`, and
/// `rejected` it shows a colored card with a single CTA that drops the
/// merchant into the verification wizard.
class VerificationBanner extends StatefulWidget {
  /// Optional pre-fetched status payload — pass it in if the parent already
  /// hit `/stores/me/verification` so we don't double-fetch on every build.
  final Map<String, dynamic>? initialStatus;

  /// Called after the user taps the CTA, AFTER routing back from the wizard.
  /// Lets the parent refetch its own state (e.g. dashboard refresh).
  final VoidCallback? onUpdated;

  const VerificationBanner({super.key, this.initialStatus, this.onUpdated});

  @override
  State<VerificationBanner> createState() => _VerificationBannerState();
}

class _VerificationBannerState extends State<VerificationBanner> {
  Map<String, dynamic>? _status;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    if (widget.initialStatus != null) {
      _status = widget.initialStatus;
      _loading = false;
    } else {
      _load();
    }
  }

  Future<void> _load() async {
    try {
      final res = await StoreApi.getVerificationStatus();
      if (mounted) {
        setState(() {
          _status = res;
          _loading = false;
        });
      }
    } catch (_) {
      // 404 => merchant hasn't created a store yet. Don't render the banner
      // in that case — the merchant onboarding flow will show its own UI.
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openWizard() async {
    await context.push('/store-verification');
    if (!mounted) return;
    // Refresh after returning so the banner reflects the new status
    // (draft → pending after a successful submit).
    setState(() => _loading = true);
    await _load();
    widget.onUpdated?.call();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading || _status == null) return const SizedBox.shrink();

    final status = (_status!['verification_status'] ?? 'draft').toString();
    if (status == 'approved') return const SizedBox.shrink();

    final theme = Theme.of(context);
    final w = MediaQuery.sizeOf(context).width;
    final config = _configFor(status);

    return Container(
      margin: EdgeInsets.symmetric(horizontal: w * 0.04, vertical: w * 0.025),
      padding: EdgeInsets.all(w * 0.04),
      decoration: BoxDecoration(
        color: config.color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: config.color.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Container(
            padding: EdgeInsets.all(w * 0.025),
            decoration: BoxDecoration(
              color: config.color.withValues(alpha: 0.15),
              shape: BoxShape.circle,
            ),
            child: Icon(config.icon, color: config.color, size: 22),
          ),
          SizedBox(width: w * 0.035),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  config.title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: config.color,
                  ),
                ),
                SizedBox(height: w * 0.008),
                Text(
                  _bodyText(status),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.textTheme.bodyMedium?.color?.withValues(alpha: 0.85),
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
          // Pending state has no action — just informational. Other states
          // route into the wizard so the merchant can submit / re-submit.
          if (status != 'pending') ...[
            SizedBox(width: w * 0.02),
            FilledButton(
              onPressed: _openWizard,
              style: FilledButton.styleFrom(
                backgroundColor: config.color,
                padding: EdgeInsets.symmetric(
                  horizontal: w * 0.035,
                  vertical: w * 0.025,
                ),
                visualDensity: VisualDensity.compact,
              ),
              child: Text(
                config.cta,
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ],
      ),
    );
  }

  String _bodyText(String status) {
    if (status == 'rejected') {
      final reason = (_status?['rejection_reason'] ?? '').toString();
      return reason.isNotEmpty
          ? 'سبب الرفض: $reason'
          : 'يرجى مراجعة البيانات وإعادة الإرسال';
    }
    if (status == 'pending') {
      return 'سنبلّغك حالما يتم اعتماد متجرك (24-48 ساعة عادة).';
    }
    // draft
    return 'وثّق متجرك لتبدأ استلام الطلبات والظهور في الاستكشاف.';
  }

  _BannerConfig _configFor(String status) {
    switch (status) {
      case 'pending':
        return const _BannerConfig(
          color: Color(0xFFE69500),
          icon: Icons.hourglass_top_rounded,
          title: 'قيد المراجعة',
          cta: '',
        );
      case 'rejected':
        return const _BannerConfig(
          color: Color(0xFFD32F2F),
          icon: Icons.error_outline_rounded,
          title: 'تم رفض التوثيق',
          cta: 'إعادة الإرسال',
        );
      case 'draft':
      default:
        return const _BannerConfig(
          color: AppColors.teal,
          icon: Icons.verified_outlined,
          title: 'وثّق متجرك',
          cta: 'ابدأ الآن',
        );
    }
  }
}

class _BannerConfig {
  final Color color;
  final IconData icon;
  final String title;
  final String cta;
  const _BannerConfig({
    required this.color,
    required this.icon,
    required this.title,
    required this.cta,
  });
}
