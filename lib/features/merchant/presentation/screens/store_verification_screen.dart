import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shoofha/core/localization/app_localizations.dart';

import 'package:shoofha/core/api/store_api.dart';
import 'package:shoofha/core/api/upload_api.dart';
import 'package:shoofha/core/theme/app_colors.dart';
import 'package:shoofha/core/widgets/premium_dialog.dart';

/// Multi-step KYC wizard for merchants. Three steps:
///   1. Commercial register (image / scan)
///   2. National ID (image / scan)
///   3. IBAN + holder name
///
/// On submit, all three docs are uploaded then the merchant's store is
/// flipped to `verification_status="pending"` for admin review.
class StoreVerificationScreen extends StatefulWidget {
  const StoreVerificationScreen({super.key});

  @override
  State<StoreVerificationScreen> createState() => _StoreVerificationScreenState();
}

class _StoreVerificationScreenState extends State<StoreVerificationScreen> {
  final _picker = ImagePicker();
  final _ibanCtrl = TextEditingController();
  final _holderCtrl = TextEditingController();
  // Stable PageController kept across rebuilds. Recreating the controller
  // inside build() (which the previous version did) loses page state and
  // makes setState-driven step changes silently fail to scroll the PageView.
  final _pageCtrl = PageController();

  int _step = 0;
  File? _commercialRegisterFile;
  File? _nationalIdFile;
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _ibanCtrl.dispose();
    _holderCtrl.dispose();
    _pageCtrl.dispose();
    super.dispose();
  }

  void _goToStep(int next) {
    setState(() => _step = next);
    // Drive the PageView from the stable controller so the visual page
    // actually advances. Using NeverScrollable physics means this is the
    // ONLY way the page changes.
    _pageCtrl.animateToPage(
      next,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  bool get _canSubmit {
    if (_submitting) return false;
    if (_commercialRegisterFile == null) return false;
    if (_nationalIdFile == null) return false;
    final iban = _ibanCtrl.text.replaceAll(' ', '').toUpperCase();
    if (!(iban.startsWith('JO') && iban.length == 30)) return false;
    if (_holderCtrl.text.trim().length < 3) return false;
    return true;
  }

  Future<void> _pickDoc({required bool forCommercial}) async {
    HapticFeedback.lightImpact();
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.camera_alt_outlined),
              title: Text(AppLocalizations.of(context).tr('verification_camera')),
              onTap: () => Navigator.pop(sheetCtx, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: Text(AppLocalizations.of(context).tr('verification_gallery')),
              onTap: () => Navigator.pop(sheetCtx, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null) return;

    final picked = await _picker.pickImage(
      source: source,
      maxWidth: 2000,
      imageQuality: 85,
    );
    if (picked == null) return;

    setState(() {
      if (forCommercial) {
        _commercialRegisterFile = File(picked.path);
      } else {
        _nationalIdFile = File(picked.path);
      }
    });
  }

  Future<void> _submit() async {
    if (!_canSubmit) return;
    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      // Upload docs in parallel — they're independent files and uploading
      // serially doubles wait time on slow connections.
      // KYC purpose. The server currently refuses this with 503
      // PRIVATE_STORAGE_NOT_CONFIGURED because the only configured storage
      // destination is public and these files are a commercial register and a
      // national ID. The refusal propagates to `_error` below and is shown to
      // the merchant — it must never be swallowed into a fake success.
      final results = await Future.wait([
        UploadApi.uploadImage(
          _commercialRegisterFile!,
          purpose: UploadPurpose.verificationDocument,
        ),
        UploadApi.uploadImage(
          _nationalIdFile!,
          purpose: UploadPurpose.verificationDocument,
        ),
      ]);
      final commercialUrl = results[0];
      final idUrl = results[1];

      await StoreApi.submitVerification(
        commercialRegisterUrl: commercialUrl,
        nationalIdUrl: idUrl,
        iban: _ibanCtrl.text.replaceAll(' ', '').toUpperCase(),
        ibanHolderName: _holderCtrl.text.trim(),
      );

      if (!mounted) return;
      HapticFeedback.heavyImpact();
      // Show success and pop back to dashboard. The dashboard banner will
      // pick up the new "pending" state on next status fetch.
      await PremiumDialog.showNotification(
        context,
        title: AppLocalizations.of(context).tr('verification_sent'),
        content: AppLocalizations.of(context).tr('verification_sent_details'),
        confirmLabel: AppLocalizations.of(context).tr('close'),
        icon: Icons.check_circle_rounded,
        iconColor: AppColors.teal,
      );
      // After submit, send the user back into the regular customer shell.
      // We can't `pop()` reliably — when the wizard was reached via
      // `context.go('/store-verification')` from the post-setup flow, the
      // GoRouter stack is empty (no parent route to return to) and pop
      // throws "There is nothing to pop". `go('/app')` always works.
      if (mounted) {
        if (context.canPop()) {
          context.pop();
        } else {
          context.go('/app');
        }
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceAll('Exception: ', '');
        _submitting = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final w = MediaQuery.sizeOf(context).width;
    final h = MediaQuery.sizeOf(context).height;

    return Directionality(
      textDirection: AppLocalizations.of(context).isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        appBar: AppBar(
          title: Text(AppLocalizations.of(context).tr('verification_title')),
          centerTitle: true,
        ),
        body: Column(
          children: [
            _ProgressBar(step: _step, total: 3),
            Expanded(
              child: PageView(
                physics: const NeverScrollableScrollPhysics(),
                onPageChanged: (i) => setState(() => _step = i),
                controller: _pageCtrl,
                children: [
                  _DocStep(
                    title: AppLocalizations.of(context).tr('verification_step_1_title'),
                    subtitle: AppLocalizations.of(context).tr('verification_step_1_subtitle'),
                    icon: Icons.business_center_outlined,
                    file: _commercialRegisterFile,
                    onPick: () => _pickDoc(forCommercial: true),
                    h: h, w: w,
                  ),
                  _DocStep(
                    title: AppLocalizations.of(context).tr('verification_step_2_title'),
                    subtitle: AppLocalizations.of(context).tr('verification_step_2_subtitle'),
                    icon: Icons.badge_outlined,
                    file: _nationalIdFile,
                    onPick: () => _pickDoc(forCommercial: false),
                    h: h, w: w,
                  ),
                  _IbanStep(
                    ibanCtrl: _ibanCtrl,
                    holderCtrl: _holderCtrl,
                    onChanged: () => setState(() {}),
                    h: h, w: w,
                  ),
                ],
              ),
            ),
            if (_error != null)
              Container(
                margin: EdgeInsets.symmetric(horizontal: w * 0.05),
                padding: EdgeInsets.all(w * 0.03),
                decoration: BoxDecoration(
                  color: Colors.red.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.red.withValues(alpha: 0.3)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.error_outline, color: Colors.red, size: 18),
                    SizedBox(width: w * 0.02),
                    Expanded(
                      child: Text(
                        _error!,
                        style: theme.textTheme.bodySmall?.copyWith(color: Colors.red),
                      ),
                    ),
                  ],
                ),
              ),
            SafeArea(
              top: false,
              child: Padding(
                padding: EdgeInsets.all(w * 0.05),
                child: Row(
                  children: [
                    if (_step > 0)
                      Expanded(
                        child: OutlinedButton(
                          onPressed: _submitting ? null : () => _goToStep(_step - 1),
                          child: Text(AppLocalizations.of(context).tr('verification_prev')),
                        ),
                      ),
                    if (_step > 0) SizedBox(width: w * 0.03),
                    Expanded(
                      flex: 2,
                      child: FilledButton(
                        onPressed: _onPrimary(),
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.teal,
                          padding: EdgeInsets.symmetric(vertical: h * 0.018),
                        ),
                        child: _submitting
                            ? const SizedBox(
                                width: 20, height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2, color: Colors.white,
                                ),
                              )
                            : Text(_step == 2
                                ? AppLocalizations.of(context).tr('verification_submit')
                                : AppLocalizations.of(context).tr('verification_next')),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Decide the primary CTA action: next step, or submit on the last step.
  /// Returns null when the current step is incomplete so the button
  /// disables itself naturally.
  VoidCallback? _onPrimary() {
    if (_submitting) return null;
    if (_step == 0) {
      return _commercialRegisterFile == null ? null : () => _goToStep(1);
    }
    if (_step == 1) {
      return _nationalIdFile == null ? null : () => _goToStep(2);
    }
    return _canSubmit ? _submit : null;
  }
}

// ─── Subwidgets ────────────────────────────────────────────────────

class _ProgressBar extends StatelessWidget {
  final int step;
  final int total;
  const _ProgressBar({required this.step, required this.total});

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: w * 0.05, vertical: 12),
      child: Row(
        children: List.generate(total, (i) {
          final active = i <= step;
          return Expanded(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              height: 4,
              margin: EdgeInsets.only(right: i < total - 1 ? 6 : 0),
              decoration: BoxDecoration(
                color: active
                    ? AppColors.teal
                    : Theme.of(context).dividerColor.withValues(alpha: 0.4),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          );
        }),
      ),
    );
  }
}

class _DocStep extends StatelessWidget {
  final String title, subtitle;
  final IconData icon;
  final File? file;
  final VoidCallback onPick;
  final double h, w;

  const _DocStep({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.file,
    required this.onPick,
    required this.h,
    required this.w,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: w * 0.06, vertical: h * 0.02),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: EdgeInsets.all(w * 0.04),
            decoration: BoxDecoration(
              color: AppColors.teal.withValues(alpha: 0.08),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: AppColors.teal, size: 32),
          ),
          SizedBox(height: h * 0.02),
          Text(
            title,
            style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
          ),
          SizedBox(height: h * 0.008),
          Text(
            subtitle,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.hintColor,
              height: 1.5,
            ),
          ),
          SizedBox(height: h * 0.03),
          GestureDetector(
            onTap: onPick,
            child: Container(
              width: double.infinity,
              height: h * 0.32,
              decoration: BoxDecoration(
                color: theme.cardColor,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: file == null
                      ? theme.dividerColor
                      : AppColors.teal,
                  width: file == null ? 1 : 2,
                  style: file == null ? BorderStyle.solid : BorderStyle.solid,
                ),
              ),
              child: file == null
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.add_a_photo_outlined,
                            size: 40,
                            color: theme.hintColor,
                          ),
                          SizedBox(height: h * 0.012),
                          Text(
                            AppLocalizations.of(context).tr('verification_pick_image'),
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.hintColor,
                            ),
                          ),
                        ],
                      ),
                    )
                  : Stack(
                      fit: StackFit.expand,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(15),
                          child: Image.file(file!, fit: BoxFit.cover),
                        ),
                        Positioned(
                          top: 8,
                          left: 8,
                          child: GestureDetector(
                            onTap: onPick,
                            child: Container(
                              padding: const EdgeInsets.all(6),
                              decoration: const BoxDecoration(
                                color: Colors.black54,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.refresh,
                                color: Colors.white,
                                size: 18,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _IbanStep extends StatelessWidget {
  final TextEditingController ibanCtrl;
  final TextEditingController holderCtrl;
  final VoidCallback onChanged;
  final double h, w;

  const _IbanStep({
    required this.ibanCtrl,
    required this.holderCtrl,
    required this.onChanged,
    required this.h,
    required this.w,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SingleChildScrollView(
      padding: EdgeInsets.symmetric(horizontal: w * 0.06, vertical: h * 0.02),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: EdgeInsets.all(w * 0.04),
            decoration: BoxDecoration(
              color: AppColors.teal.withValues(alpha: 0.08),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.account_balance_outlined, color: AppColors.teal, size: 32),
          ),
          SizedBox(height: h * 0.02),
          Text(
            AppLocalizations.of(context).tr('verification_step_3_title'),
            style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
          ),
          SizedBox(height: h * 0.008),
          Text(
            AppLocalizations.of(context).tr('verification_step_3_subtitle'),
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.hintColor,
              height: 1.5,
            ),
          ),
          SizedBox(height: h * 0.03),
          TextField(
            controller: holderCtrl,
            onChanged: (_) => onChanged(),
            decoration: InputDecoration(
              labelText: AppLocalizations.of(context).tr('verification_iban_holder_label'),
              hintText: AppLocalizations.of(context).tr('verification_iban_holder_hint'),
              prefixIcon: const Icon(Icons.person_outline),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
          SizedBox(height: h * 0.018),
          TextField(
            controller: ibanCtrl,
            onChanged: (_) => onChanged(),
            textCapitalization: TextCapitalization.characters,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9 ]')),
              LengthLimitingTextInputFormatter(34),
            ],
            decoration: InputDecoration(
              labelText: AppLocalizations.of(context).tr('verification_iban_label'),
              hintText: 'JO94CBJO0010000000000131000302',
              helperText: AppLocalizations.of(context).tr('verification_iban_helper'),
              prefixIcon: const Icon(Icons.numbers),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
          SizedBox(height: h * 0.025),
          Container(
            padding: EdgeInsets.all(w * 0.035),
            decoration: BoxDecoration(
              color: AppColors.teal.withValues(alpha: 0.06),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.teal.withValues(alpha: 0.2)),
            ),
            child: Row(
              children: [
                const Icon(Icons.lock_outline, color: AppColors.teal, size: 20),
                SizedBox(width: w * 0.025),
                Expanded(
                  child: Text(
                    AppLocalizations.of(context).tr('verification_lock_hint'),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.teal,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

