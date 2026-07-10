import 'package:flutter/material.dart';
import 'package:shoofha/core/api/complaint_api.dart';
import 'package:shoofha/core/theme/app_colors.dart';
import 'package:shoofha/core/widgets/empty_state.dart';
import 'package:shoofha/core/widgets/shimmer_loading.dart';
import 'package:shoofha/core/localization/app_localizations.dart';
import 'package:shoofha/core/widgets/premium_snackbar.dart';

class ComplaintsScreen extends StatefulWidget {
  const ComplaintsScreen({super.key});

  @override
  State<ComplaintsScreen> createState() => _ComplaintsScreenState();
}

class _ComplaintsScreenState extends State<ComplaintsScreen> {
  List<Map<String, dynamic>> _complaints = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadComplaints();
  }

  Future<void> _loadComplaints() async {
    try {
      final data = await ComplaintApi.listComplaints();
      if (mounted) {
        setState(() {
          _complaints = data.cast<Map<String, dynamic>>();
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _showNewComplaint() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _NewComplaintSheet(onSubmitted: _loadComplaints),
    );
  }

  @override
  Widget build(BuildContext context) {
    final h = MediaQuery.sizeOf(context).height;
    final w = MediaQuery.sizeOf(context).width;

    return Directionality(
      textDirection: AppLocalizations.of(context).isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('الشكاوى والنزاعات'),
          centerTitle: true,
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: _showNewComplaint,
          icon: const Icon(Icons.add),
          label: const Text('شكوى جديدة'),
          backgroundColor: AppColors.teal,
          foregroundColor: Colors.white,
        ),
        body: _loading
            // Loading: render shimmer list of complaint-shaped rows so the
            // page structure is visible immediately instead of a blank spinner.
            ? ListView.separated(
                padding: EdgeInsets.all(w * 0.05),
                itemCount: 5,
                separatorBuilder: (_, _) => SizedBox(height: h * 0.012),
                itemBuilder: (_, _) => const ShimmerStoreCard(),
              )
            : _complaints.isEmpty
                // Empty: use the shared branded empty state so complaints
                // match the visual language of cart / favorites / orders.
                ? ShoofhaEmptyState(
                    icon: Icons.support_agent,
                    title: AppLocalizations.of(context).tr('no_complaints'),
                    subtitle: AppLocalizations.of(context).tr('complaints_empty_subtitle'),
                    iconColor: AppColors.teal,
                  )
                : ListView.builder(
                    padding: EdgeInsets.all(w * 0.05),
                    itemCount: _complaints.length,
                    itemBuilder: (_, i) {
                      final c = _complaints[i];
                      return _ComplaintCard(complaint: c, h: h, w: w);
                    },
                  ),
      ),
    );
  }
}

class _ComplaintCard extends StatelessWidget {
  final Map<String, dynamic> complaint;
  final double h, w;

  const _ComplaintCard({required this.complaint, required this.h, required this.w});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final status = (complaint['status'] ?? 'open').toString();
    final statusInfo = _statusInfo(status);

    return Container(
      margin: EdgeInsets.only(bottom: h * 0.012),
      padding: EdgeInsets.all(w * 0.04),
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: theme.dividerColor.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  complaint['subject'] ?? '',
                  style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
                ),
              ),
              Container(
                padding: EdgeInsets.symmetric(horizontal: w * 0.025, vertical: h * 0.004),
                decoration: BoxDecoration(
                  color: statusInfo.$2.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  statusInfo.$1,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: statusInfo.$2,
                    fontWeight: FontWeight.w700,
                    fontSize: 11,
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: h * 0.008),
          Text(
            complaint['description'] ?? '',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.hintColor,
              height: 1.4,
            ),
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
          ),
          if (complaint['admin_reply'] != null && complaint['admin_reply'].toString().isNotEmpty) ...[
            SizedBox(height: h * 0.01),
            Container(
              width: double.infinity,
              padding: EdgeInsets.all(w * 0.03),
              decoration: BoxDecoration(
                color: AppColors.teal.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'رد الإدارة:',
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: AppColors.teal,
                    ),
                  ),
                  SizedBox(height: h * 0.004),
                  Text(
                    complaint['admin_reply'].toString(),
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  (String, Color) _statusInfo(String status) {
    switch (status) {
      case 'open':
        return ('مفتوحة', Colors.orange);
      case 'in_review':
        return ('قيد المراجعة', Colors.blue);
      case 'resolved':
        return ('تم الحل', AppColors.teal);
      case 'closed':
        return ('مغلقة', Colors.grey);
      default:
        return ('غير معروف', Colors.grey);
    }
  }
}

class _NewComplaintSheet extends StatefulWidget {
  final VoidCallback onSubmitted;
  const _NewComplaintSheet({required this.onSubmitted});

  @override
  State<_NewComplaintSheet> createState() => _NewComplaintSheetState();
}

class _NewComplaintSheetState extends State<_NewComplaintSheet> {
  final _subjectCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  bool _submitting = false;

  @override
  void dispose() {
    _subjectCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_subjectCtrl.text.trim().isEmpty || _descCtrl.text.trim().isEmpty) return;
    setState(() => _submitting = true);

    try {
      await ComplaintApi.submitComplaint(
        subject: _subjectCtrl.text.trim(),
        description: _descCtrl.text.trim(),
      );
      widget.onSubmitted();
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        PremiumSnackBar.show(
          context,
          message: 'خطأ: ${e.toString()}',
          type: SnackBarType.error,
        );
        setState(() => _submitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final h = MediaQuery.sizeOf(context).height;
    final w = MediaQuery.sizeOf(context).width;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Directionality(
      textDirection: AppLocalizations.of(context).isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Padding(
        padding: EdgeInsets.fromLTRB(w * 0.06, h * 0.025, w * 0.06, bottomInset + h * 0.02),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: w * 0.1, height: 4,
              decoration: BoxDecoration(color: theme.dividerColor, borderRadius: BorderRadius.circular(2)),
            ),
            SizedBox(height: h * 0.02),
            Text('تقديم شكوى', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
            SizedBox(height: h * 0.02),

            TextField(
              controller: _subjectCtrl,
              decoration: InputDecoration(
                labelText: AppLocalizations.of(context).tr('complaint_subject'),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
            SizedBox(height: h * 0.015),
            TextField(
              controller: _descCtrl,
              maxLines: 4,
              decoration: InputDecoration(
                labelText: AppLocalizations.of(context).tr('complaint_details'),
                alignLabelWithHint: true,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
            SizedBox(height: h * 0.02),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _submitting ? null : _submit,
                style: FilledButton.styleFrom(backgroundColor: AppColors.teal),
                child: _submitting
                    ? const SizedBox(
                        width: 20, height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : Text(AppLocalizations.of(context).tr('send_complaint')),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
