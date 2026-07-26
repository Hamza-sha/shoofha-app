import 'dart:io';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import 'package:shoofha/core/api/order_api.dart';
import 'package:shoofha/core/api/review_api.dart';
import 'package:shoofha/core/api/upload_api.dart';
import 'package:shoofha/core/theme/app_colors.dart';
import 'package:shoofha/core/utils/time_format.dart';
import 'package:shoofha/core/widgets/empty_state.dart';
import 'package:shoofha/core/widgets/premium_snackbar.dart';
import 'package:shoofha/core/widgets/shimmer_loading.dart';
import 'package:shoofha/features/main_shell/presentation/main_shell.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:shoofha/core/localization/app_localizations.dart';

class OrdersListScreen extends StatefulWidget {
  const OrdersListScreen({super.key});

  @override
  State<OrdersListScreen> createState() => _OrdersListScreenState();
}

class _OrdersListScreenState extends State<OrdersListScreen> {
  List<_OrderItem> _orders = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _fetchOrders();
  }

  Future<void> _fetchOrders() async {
    try {
      final res = await OrderApi.listOrders();
      final List<dynamic> data = res['orders'] ?? [];
      if (mounted) {
        setState(() {
          _orders = data.map((o) {
            final status = (o['status'] ?? 'pending').toString();
            Color sColor = Colors.orange;
            String sLabel = 'قيد المراجعة';

            switch (status) {
              case 'confirmed':   sColor = AppColors.teal;   sLabel = 'مؤكد'; break;
              case 'preparing':   sColor = AppColors.purple; sLabel = 'قيد التحضير'; break;
              case 'shipped':     sColor = Colors.blue;      sLabel = 'في الطريق'; break;
              case 'delivered':   sColor = Colors.green;     sLabel = 'تم التوصيل'; break;
              case 'cancelled':   sColor = Colors.red;       sLabel = 'ملغي'; break;
            }

            final rawId = (o['id'] ?? '').toString();
            // The backend's SQLite serializer drops the UTC timezone marker
            // on the way out, so a raw `DateTime.parse` would treat the
            // value as local time and the user would always see a stale
            // "X hours ago" off by their UTC offset. parseBackendTimeOrNow
            // re-interprets naive timestamps as UTC before localizing.
            final DateTime dt = parseBackendTimeOrNow(o['created_at']?.toString());

            return _OrderItem(
              id: '#${o['order_number'] ?? rawId.substring(0, 8)}',
              rawId: rawId,
              storeName: (o['store_name'] ?? 'متجر غير معروف').toString(),
              status: status,
              statusLabel: sLabel,
              statusColor: sColor,
              dateLabel: DateFormat('yyyy/MM/dd - hh:mm a').format(dt),
              total: (o['total'] as num?)?.toDouble() ?? 0.0,
            );
          }).toList();
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _safeBack(BuildContext context) {
    final router = GoRouter.of(context);
    if (router.canPop()) {
      router.pop();
      return;
    }
    MainShellTabs.goOrdersHub();
    context.go('/app');
  }

  void _goHome(BuildContext context) {
    MainShellTabs.goHome();
    context.go('/app');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final size = MediaQuery.sizeOf(context);
    final width = size.width;
    final height = size.height;

    final horizontalPadding = width * 0.06;
    final vSpaceMd = height * 0.024;

    return Directionality(
      textDirection: AppLocalizations.of(context).isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        backgroundColor: theme.scaffoldBackgroundColor,
        body: SafeArea(
          child: Column(
            children: [
              _OrdersHeader(onBack: () => _safeBack(context)),
              Expanded(
                // First-load shows a shimmer list that matches the real
                // card layout. The empty state and loaded list both wrap
                // in RefreshIndicator so pull-to-refresh works regardless
                // of whether the user has any orders yet.
                child: _isLoading
                    ? ListView.separated(
                        padding: EdgeInsets.symmetric(
                          horizontal: horizontalPadding,
                          vertical: vSpaceMd,
                        ),
                        itemCount: 6,
                        separatorBuilder: (_, _) =>
                            SizedBox(height: height * 0.012),
                        itemBuilder: (_, _) => const ShimmerStoreCard(),
                      )
                    : RefreshIndicator(
                        onRefresh: _fetchOrders,
                        color: AppColors.teal,
                        child: _orders.isEmpty
                            ? ListView(
                                physics: const AlwaysScrollableScrollPhysics(),
                                children: [
                                  SizedBox(height: height * 0.04),
                                  ShoofhaEmptyState.orders(
                                    onAction: () => _goHome(context),
                                  ),
                                ],
                              )
                            : ListView(
                                physics: const AlwaysScrollableScrollPhysics(),
                                padding: EdgeInsets.symmetric(
                                  horizontal: horizontalPadding,
                                  vertical: vSpaceMd,
                                ),
                                children: [
                                  _OrdersSummary(
                                    count: _orders.length,
                                    delivered: _orders
                                        .where((o) => o.status == 'delivered')
                                        .length,
                                  ),
                                  SizedBox(height: height * 0.018),
                                  ..._orders.map((order) =>
                                      _OrderCard(order: order)),
                                ],
                              ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OrdersHeader extends StatelessWidget {
  final VoidCallback onBack;

  const _OrdersHeader({required this.onBack});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final size = MediaQuery.sizeOf(context);
    final width = size.width;
    final height = size.height;

    final headerHeight = height * 0.19;

    return Container(
      height: headerHeight,
      width: double.infinity,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [AppColors.navy, AppColors.purple],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: width * 0.06,
          vertical: height * 0.02,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Back + icon
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _BackButton(onPressed: onBack),
                Icon(
                  Icons.inventory_2_outlined,
                  color: Colors.white.withValues(alpha: .9),
                  size: height * 0.032,
                ),
              ],
            ),
            const Spacer(),
            Text(
              'طلباتي',
              style: theme.textTheme.titleLarge?.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.w800,
                fontSize: height * 0.030,
              ),
            ),
            SizedBox(height: height * 0.006),
            Text(
              'تابع حالة طلباتك السابقة والحالية بسهولة.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: Colors.white.withValues(alpha: .88),
                fontSize: height * 0.017,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BackButton extends StatelessWidget {
  final VoidCallback onPressed;

  const _BackButton({required this.onPressed});

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.sizeOf(context).height;

    return Container(
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: .15),
        borderRadius: BorderRadius.circular(height * 0.014),
      ),
      child: IconButton(
        icon: const Icon(Icons.arrow_back_ios_new, color: Colors.white),
        onPressed: onPressed,
      ),
    );
  }
}

/// Two-tile summary above the orders list — total + delivered counts.
/// Replaces the old "section label" which was just a dot + heading and
/// added no information. Gives the screen a proper "dashboard" feel.
class _OrdersSummary extends StatelessWidget {
  final int count;
  final int delivered;
  const _OrdersSummary({required this.count, required this.delivered});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Expanded(
          child: _SummaryTile(
            label: 'إجمالي الطلبات',
            value: '$count',
            icon: Icons.receipt_long_rounded,
            color: AppColors.navy,
            theme: theme,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _SummaryTile(
            label: 'تم توصيلها',
            value: '$delivered',
            icon: Icons.check_circle_rounded,
            color: AppColors.teal,
            theme: theme,
          ),
        ),
      ],
    );
  }
}

class _SummaryTile extends StatelessWidget {
  final String label, value;
  final IconData icon;
  final Color color;
  final ThemeData theme;
  const _SummaryTile({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
    required this.theme,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.12)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 18, color: color),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.greyText,
                    fontSize: 11,
                  ),
                ),
                Text(
                  value,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    color: AppColors.navy,
                    fontSize: 18,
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

class _OrderItem {
  final String id;       // formatted: #ABC12345
  final String rawId;    // actual UUID for API calls
  final String storeName;
  final String status;   // raw status: 'delivered', 'pending', etc.
  final String statusLabel;
  final Color statusColor;
  final String dateLabel;
  final double total;

  const _OrderItem({
    required this.id,
    required this.rawId,
    required this.storeName,
    required this.status,
    required this.statusLabel,
    required this.statusColor,
    required this.dateLabel,
    required this.total,
  });
}

class _OrderCard extends StatefulWidget {
  final _OrderItem order;

  const _OrderCard({required this.order});

  @override
  State<_OrderCard> createState() => _OrderCardState();
}

class _OrderCardState extends State<_OrderCard> {
  bool _hasReview = false;
  bool _checkingReview = false;

  @override
  void initState() {
    super.initState();
    if (widget.order.status == 'delivered') _checkReview();
  }

  Future<void> _checkReview() async {
    setState(() => _checkingReview = true);
    try {
      final res = await ReviewApi.getReviewForOrder(widget.order.rawId);
      if (mounted) setState(() => _hasReview = res['has_review'] == true);
    } catch (_) {}
    if (mounted) setState(() => _checkingReview = false);
  }

  void _showRatingSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _RatingBottomSheet(
        orderId: widget.order.rawId,
        storeName: widget.order.storeName,
        onSubmitted: () {
          if (mounted) setState(() => _hasReview = true);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final size = MediaQuery.sizeOf(context);
    final width = size.width;
    final height = size.height;
    final radius = height * 0.018;
    final isDelivered = widget.order.status == 'delivered';

    // Status icon mirrors the status color — gives a quick visual cue
    // without forcing the user to read the Arabic label.
    final statusIcon = switch (widget.order.status) {
      'delivered' => Icons.check_circle_rounded,
      'cancelled' => Icons.cancel_rounded,
      'shipped' => Icons.local_shipping_rounded,
      'preparing' => Icons.restaurant_rounded,
      'confirmed' => Icons.thumb_up_rounded,
      _ => Icons.hourglass_top_rounded,
    };
    // First letter of the store name as the avatar — same pattern used
    // across the rest of the app (chat tiles, store cards).
    final storeInitial = widget.order.storeName.isNotEmpty
        ? widget.order.storeName.characters.first
        : '?';

    return GestureDetector(
      onTap: () => context.push('/orders/${widget.order.rawId}'),
      child: Container(
        width: double.infinity,
        margin: EdgeInsets.only(bottom: height * 0.014),
        decoration: BoxDecoration(
          color: theme.cardColor,
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(color: AppColors.navy.withValues(alpha: 0.06)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha:
                theme.brightness == Brightness.light ? 0.03 : 0.20),
              blurRadius: height * 0.014,
              offset: Offset(0, height * 0.005),
            ),
          ],
        ),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: width * 0.040,
            vertical: height * 0.016,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Top row: store avatar + name + status pill (with icon)
              Row(
                children: [
                  Container(
                    width: height * 0.052,
                    height: height * 0.052,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          widget.order.statusColor.withValues(alpha: 0.85),
                          widget.order.statusColor.withValues(alpha: 0.55),
                        ],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      storeInitial,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                        fontSize: 18,
                      ),
                    ),
                  ),
                  SizedBox(width: width * 0.03),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.order.storeName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyLarge?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: AppColors.navy,
                            fontSize: 14.5,
                          ),
                        ),
                        SizedBox(height: height * 0.002),
                        Text(
                          widget.order.id,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: AppColors.greyText,
                            fontWeight: FontWeight.w600,
                            fontSize: 11.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  // Status pill with icon
                  Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: width * 0.025,
                      vertical: height * 0.005,
                    ),
                    decoration: BoxDecoration(
                      color: widget.order.statusColor.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(height * 0.012),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(statusIcon, size: 12, color: widget.order.statusColor),
                        const SizedBox(width: 4),
                        Text(
                          widget.order.statusLabel,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: widget.order.statusColor,
                            fontWeight: FontWeight.w700,
                            fontSize: 11.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              SizedBox(height: height * 0.012),
              Divider(
                height: 1,
                color: AppColors.navy.withValues(alpha: 0.06),
              ),
              SizedBox(height: height * 0.010),
              Row(
                children: [
                  Icon(Icons.schedule_rounded, size: height * 0.016,
                    color: theme.textTheme.bodySmall?.color?.withValues(alpha: 0.6)),
                  SizedBox(width: width * 0.010),
                  Text(widget.order.dateLabel,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.textTheme.bodySmall?.color?.withValues(alpha: 0.7),
                      fontSize: 11.5,
                    )),
                  const Spacer(),
                  Text('${widget.order.total.toStringAsFixed(2)} د.أ',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w900,
                      color: AppColors.navy,
                      fontSize: 16,
                    )),
                ],
              ),
              // Rating button for delivered orders
              if (isDelivered) ...[
                SizedBox(height: height * 0.012),
                _checkingReview
                    ? const SizedBox(height: 32, child: Center(child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))))
                    : _hasReview
                        ? Row(
                            children: [
                              Icon(Icons.star_rounded, color: Colors.amber, size: height * 0.02),
                              SizedBox(width: width * 0.015),
                              Text('تم التقييم', style: theme.textTheme.bodySmall?.copyWith(
                                color: Colors.amber.shade700, fontWeight: FontWeight.w600)),
                            ],
                          )
                        : SizedBox(
                            width: double.infinity,
                            child: OutlinedButton.icon(
                              onPressed: _showRatingSheet,
                              icon: const Icon(Icons.star_outline_rounded, size: 18),
                              label: const Text('قيّم الطلب'),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppColors.purple,
                                side: const BorderSide(color: AppColors.purple),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10)),
                                padding: EdgeInsets.symmetric(vertical: height * 0.010),
                              ),
                            ),
                          ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Rating bottom sheet shown when user taps "قيّم الطلب"
class _RatingBottomSheet extends StatefulWidget {
  final String orderId;
  final String storeName;
  final VoidCallback onSubmitted;

  const _RatingBottomSheet({
    required this.orderId,
    required this.storeName,
    required this.onSubmitted,
  });

  @override
  State<_RatingBottomSheet> createState() => _RatingBottomSheetState();
}

class _RatingBottomSheetState extends State<_RatingBottomSheet> {
  double _rating = 0;
  final _commentCtrl = TextEditingController();
  bool _submitting = false;
  File? _videoFile;
  bool _uploadingVideo = false;

  @override
  void dispose() {
    _commentCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickVideo() async {
    final picker = ImagePicker();
    final pickedFile = await picker.pickVideo(
      source: ImageSource.gallery,
      maxDuration: const Duration(seconds: 15),
    );
    if (pickedFile != null) {
      setState(() {
        _videoFile = File(pickedFile.path);
      });
      HapticFeedback.mediumImpact();
    }
  }

  Future<void> _submit() async {
    if (_rating == 0) {
      PremiumSnackBar.show(
        context,
        message: 'الرجاء اختيار تقييم من 1 إلى 5 نجوم',
        type: SnackBarType.error,
      );
      return;
    }
    setState(() => _submitting = true);
    String? uploadedUrl;
    try {
      if (_videoFile != null) {
        setState(() => _uploadingVideo = true);
        uploadedUrl = await UploadApi.uploadVideo(
          _videoFile!,
          purpose: UploadPurpose.reviewVideo,
        );
        setState(() => _uploadingVideo = false);
      }

      await ReviewApi.submitOrderReview(
        orderId: widget.orderId,
        rating: _rating,
        comment: _commentCtrl.text.trim().isEmpty ? null : _commentCtrl.text.trim(),
        videoUrl: uploadedUrl,
      );
      if (mounted) {
        Navigator.of(context).pop();
        widget.onSubmitted();
        PremiumSnackBar.show(
          context,
          message: 'تم إرسال تقييمك بنجاح! ✅',
          type: SnackBarType.success,
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _submitting = false;
          _uploadingVideo = false;
        });
        final msg = e.toString().contains('detail')
            ? e.toString().split('detail":')[1].replaceAll('"', '').split('}')[0]
            : 'حدث خطأ، حاول مجدداً';
        PremiumSnackBar.show(
          context,
          message: msg,
          type: SnackBarType.error,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final size = MediaQuery.sizeOf(context);
    final h = size.height;
    final w = size.width;

    return Directionality(
      textDirection: AppLocalizations.of(context).isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Stack(
        children: [
          Container(
            decoration: BoxDecoration(
              color: theme.scaffoldBackgroundColor,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            ),
            padding: EdgeInsets.fromLTRB(
              w * 0.06,
              h * 0.025,
              w * 0.06,
              h * 0.025 + MediaQuery.of(context).viewInsets.bottom,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Handle
                Container(
                  width: w * 0.12,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                SizedBox(height: h * 0.02),
                Text(
                  'قيّم تجربتك',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: AppColors.navy,
                  ),
                ),
                SizedBox(height: h * 0.006),
                Text(
                  widget.storeName,
                  style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.greyText),
                ),
                SizedBox(height: h * 0.02),
                // Stars
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(5, (i) {
                    final star = i + 1;
                    return GestureDetector(
                      onTap: () => setState(() => _rating = star.toDouble()),
                      child: Padding(
                        padding: EdgeInsets.symmetric(horizontal: w * 0.02),
                        child: Icon(
                          _rating >= star ? Icons.star_rounded : Icons.star_outline_rounded,
                          color: _rating >= star ? Colors.amber : Colors.grey.shade400,
                          size: h * 0.055,
                        ),
                      ),
                    );
                  }),
                ),
                SizedBox(height: h * 0.008),
                Text(
                  _rating == 0 ? 'اختر تقييمك' :
                  _rating == 1 ? 'سيء جداً 😞' :
                  _rating == 2 ? 'سيء 😕' :
                  _rating == 3 ? 'عادي 😐' :
                  _rating == 4 ? 'جيد 😊' : 'ممتاز! 🌟',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: _rating == 0 ? AppColors.greyText : AppColors.navy,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                SizedBox(height: h * 0.02),
                // Comment field
                TextField(
                  controller: _commentCtrl,
                  maxLines: 3,
                  decoration: InputDecoration(
                    hintText: 'اكتب تعليقك (اختياري - 10 أحرف كحد أدنى)',
                    hintStyle: TextStyle(color: AppColors.greyText, fontSize: h * 0.015),
                    filled: true,
                    fillColor: theme.cardColor,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                    contentPadding: EdgeInsets.all(h * 0.015),
                  ),
                ),
                SizedBox(height: h * 0.02),

                // Video Review Picker UI
                if (_videoFile == null)
                  OutlinedButton.icon(
                    onPressed: _pickVideo,
                    icon: const Icon(Icons.videocam_rounded, color: AppColors.purple),
                    label: const Text(
                      'أضف تقييم فيديو (15 ثانية)',
                      style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.purple,
                      side: BorderSide(color: AppColors.purple.withValues(alpha: 0.4)),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    ),
                  )
                else
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.purple.withValues(alpha: 0.05),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.purple.withValues(alpha: 0.2)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.video_file_rounded, color: AppColors.purple),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Text(
                            'تم اختيار فيديو التقييم بنجاح',
                            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, fontFamily: 'Cairo'),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.delete_outline_rounded, color: Colors.redAccent),
                          onPressed: () {
                            setState(() {
                              _videoFile = null;
                            });
                            HapticFeedback.lightImpact();
                          },
                        ),
                      ],
                    ),
                  ),

                SizedBox(height: h * 0.02),
                SizedBox(
                  width: double.infinity,
                  height: h * 0.058,
                  child: FilledButton(
                    onPressed: _submitting ? null : _submit,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.purple,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    child: _submitting
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                          )
                        : Text(
                            'إرسال التقييم',
                            style: TextStyle(fontSize: h * 0.018, fontWeight: FontWeight.w700),
                          ),
                  ),
                ),
              ],
            ),
          ),
          if (_uploadingVideo)
            Positioned.fill(
              child: ClipRRect(
                borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
                  child: Container(
                    color: Colors.black.withValues(alpha: 0.4),
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(20),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.1),
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white24),
                            ),
                            child: const CircularProgressIndicator(color: AppColors.teal),
                          ),
                          const SizedBox(height: 16),
                          const Text(
                            'جاري رفع فيديو التقييم...',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                              fontFamily: 'Cairo',
                            ),
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            'يرجى عدم إغلاق النافذة',
                            style: TextStyle(
                              color: Colors.white70,
                              fontSize: 12,
                              fontFamily: 'Cairo',
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}  // end _RatingBottomSheetState
// (The bespoke _EmptyOrders widget was replaced by the shared
// ShoofhaEmptyState.orders() factory so the empty-state visuals are
// consistent with the rest of the app — animated icon, rich subtitle,
// bounce-tap CTA.)
