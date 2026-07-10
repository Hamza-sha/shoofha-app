import 'dart:async';
import 'package:flutter/material.dart';
import 'package:shoofha/core/api/order_api.dart';
import 'package:shoofha/core/theme/app_colors.dart';
import 'package:shoofha/core/utils/time_format.dart';
import 'package:shoofha/core/widgets/shimmer_loading.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:shoofha/core/localization/app_localizations.dart';

class OrderTrackingScreen extends StatefulWidget {
  final String orderId;
  const OrderTrackingScreen({super.key, required this.orderId});

  @override
  State<OrderTrackingScreen> createState() => _OrderTrackingScreenState();
}

class _OrderTrackingScreenState extends State<OrderTrackingScreen> {
  Map<String, dynamic>? _order;
  bool _isLoading = true;
  Timer? _pollTimer;

  @override
  void initState() {
    super.initState();
    _fetchDetails();
    // Auto-refresh every 30 seconds
    _pollTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      _fetchDetails(silent: true);
    });
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  Future<void> _fetchDetails({bool silent = false}) async {
    try {
      final res = await OrderApi.getOrder(widget.orderId);
      if (mounted) {
        setState(() {
          _order = res;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted && !silent) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final size = MediaQuery.sizeOf(context);
    final h = size.height;
    final w = size.width;

    if (_isLoading) {
      // Skeleton matching the header + timeline + items layout. The
      // previous bare spinner left the user with no context for ~1-2s.
      return Directionality(
        textDirection: AppLocalizations.of(context).isArabic ? TextDirection.rtl : TextDirection.ltr,
        child: Scaffold(
          appBar: AppBar(
            title: const Text('تتبع الطلب'),
            centerTitle: true,
          ),
          body: ListView(
            padding: EdgeInsets.all(w * 0.05),
            children: [
              ShimmerBox(width: double.infinity, height: h * 0.10),
              SizedBox(height: h * 0.022),
              ShimmerBox(width: double.infinity, height: h * 0.18),
              SizedBox(height: h * 0.022),
              ShimmerBox(width: w * 0.4, height: h * 0.025),
              SizedBox(height: h * 0.014),
              ShimmerBox(width: double.infinity, height: h * 0.08),
              SizedBox(height: h * 0.012),
              ShimmerBox(width: double.infinity, height: h * 0.08),
            ],
          ),
        ),
      );
    }

    if (_order == null) {
      // Friendly retry state with icon + CTA — replaces a centered Text
      // line that left the user with no recovery action.
      return Directionality(
        textDirection: AppLocalizations.of(context).isArabic ? TextDirection.rtl : TextDirection.ltr,
        child: Scaffold(
          appBar: AppBar(
            title: const Text('تتبع الطلب'),
            centerTitle: true,
          ),
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: AppColors.purple.withValues(alpha: 0.1),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.receipt_long_outlined,
                      size: 36,
                      color: AppColors.purple,
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    'تعذّر تحميل تفاصيل الطلب',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'تأكد من اتصالك وحاول من جديد',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.hintColor,
                    ),
                  ),
                  const SizedBox(height: 18),
                  FilledButton.icon(
                    onPressed: () => _fetchDetails(),
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: const Text('إعادة المحاولة'),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.purple,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 22, vertical: 12,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final status = (_order!['status'] ?? 'pending').toString();
    final items = (_order!['items'] as List? ?? []);
    final total = (_order!['total'] as num?)?.toDouble() ?? 0.0;
    final orderNum = _order!['order_number'] ?? _order!['id'].toString().substring(0, 8);
    final isCancelled = status == 'cancelled';

    return Directionality(
      textDirection: AppLocalizations.of(context).isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        backgroundColor: theme.scaffoldBackgroundColor,
        body: CustomScrollView(
          slivers: [
            // Header
            SliverAppBar(
              expandedHeight: h * 0.18,
              pinned: true,
              flexibleSpace: FlexibleSpaceBar(
                background: Container(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      colors: [AppColors.navy, AppColors.purple],
                      begin: Alignment.topRight,
                      end: Alignment.bottomLeft,
                    ),
                  ),
                  child: SafeArea(
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: w * 0.06),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'تتبع الطلب',
                            style: theme.textTheme.titleLarge?.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: h * 0.028,
                            ),
                          ),
                          SizedBox(height: h * 0.005),
                          Text(
                            '#$orderNum',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: Colors.white.withValues(alpha: 0.85),
                              fontSize: h * 0.017,
                            ),
                          ),
                          SizedBox(height: h * 0.018),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              backgroundColor: AppColors.navy,
              foregroundColor: Colors.white,
            ),

            SliverPadding(
              padding: EdgeInsets.all(w * 0.05),
              sliver: SliverList(
                delegate: SliverChildListDelegate([
                  // Store info card
                  _buildStoreHeader(theme, w, h),
                  SizedBox(height: h * 0.03),

                  // Status section
                  Text(
                    'حالة الطلب',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  SizedBox(height: h * 0.02),

                  if (isCancelled)
                    _buildCancelledBanner(theme, h, w)
                  else
                    _buildTimeline(status, theme, h),

                  SizedBox(height: h * 0.035),

                  // Items
                  Text(
                    'ملخص المنتجات',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  SizedBox(height: h * 0.015),
                  ...items.map((it) => _buildItemRow(it, theme, w, h)),

                  Divider(height: h * 0.04),

                  // Total
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'الإجمالي:',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        '${total.toStringAsFixed(2)} د.أ',
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: AppColors.navy,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: h * 0.05),
                ]),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStoreHeader(ThemeData theme, double w, double h) {
    final createdAt = _order!['created_at']?.toString();
    String dateStr = '';
    final parsed = parseBackendTime(createdAt);
    if (parsed != null) {
      // Backend sends UTC without an explicit zone marker on SQLite — see
      // parseBackendTime for why we re-interpret naive strings as UTC.
      dateStr = DateFormat('yyyy/MM/dd - hh:mm a').format(parsed);
    }

    return Container(
      padding: EdgeInsets.all(w * 0.04),
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.navy.withValues(alpha: 0.1)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: theme.brightness == Brightness.light ? 0.04 : 0.15),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: h * 0.025,
            backgroundColor: AppColors.navy,
            child: Icon(Icons.store, color: Colors.white, size: h * 0.025),
          ),
          SizedBox(width: w * 0.03),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _order!['store_name'] ?? 'متجر غير معروف',
                  style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
                ),
                if (dateStr.isNotEmpty) ...[
                  SizedBox(height: h * 0.004),
                  Row(
                    children: [
                      Icon(Icons.schedule, size: h * 0.016, color: theme.hintColor),
                      SizedBox(width: w * 0.01),
                      Text(dateStr, style: theme.textTheme.bodySmall),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCancelledBanner(ThemeData theme, double h, double w) {
    return Container(
      padding: EdgeInsets.all(w * 0.04),
      decoration: BoxDecoration(
        color: Colors.red.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.red.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          Icon(Icons.cancel_outlined, color: Colors.red, size: h * 0.035),
          SizedBox(width: w * 0.03),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'تم إلغاء الطلب',
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: Colors.red,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                SizedBox(height: h * 0.004),
                Text(
                  'تم إلغاء هذا الطلب. إذا كنت بحاجة لمساعدة تواصل معنا.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: Colors.red.withValues(alpha: 0.8),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTimeline(String currentStatus, ThemeData theme, double h) {
    final stages = [
      ('pending', 'تم استلام الطلب', 'استلمنا طلبك وبانتظار التأكيد', Icons.receipt_long),
      ('confirmed', 'تم التأكيد', 'تم تأكيد الطلب من المتجر', Icons.check_circle_outline),
      ('preparing', 'قيد التجهيز', 'المتجر يقوم بتجهيز منتجاتك الآن', Icons.inventory_2_outlined),
      ('shipped', 'في الطريق إليك', 'خرج الطلب مع مندوب التوصيل', Icons.local_shipping_outlined),
      ('delivered', 'تم التوصيل', 'نتمنى أن تكون قد استمتعت بطلبك!', Icons.done_all),
    ];

    // Also support legacy 'processing' mapped to 'preparing'
    String normalizedStatus = currentStatus;
    if (currentStatus == 'processing') normalizedStatus = 'preparing';

    int currentIndex = stages.indexWhere((s) => s.$1 == normalizedStatus);
    if (currentIndex == -1) currentIndex = 0;

    return Column(
      children: List.generate(stages.length, (index) {
        final isLast = index == stages.length - 1;
        final isDone = index <= currentIndex;
        final isCurrent = index == currentIndex;
        final stage = stages[index];

        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Column(
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 400),
                  width: h * 0.038,
                  height: h * 0.038,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isDone ? AppColors.teal : theme.disabledColor.withValues(alpha: 0.15),
                    border: isCurrent
                        ? Border.all(color: AppColors.teal.withValues(alpha: 0.4), width: 4)
                        : null,
                    boxShadow: isCurrent
                        ? [BoxShadow(color: AppColors.teal.withValues(alpha: 0.3), blurRadius: 8)]
                        : null,
                  ),
                  child: isDone
                      ? Icon(stage.$4, size: h * 0.018, color: Colors.white)
                      : Icon(stage.$4, size: h * 0.018, color: theme.disabledColor),
                ),
                if (!isLast)
                  Container(
                    width: 2.5,
                    height: h * 0.06,
                    decoration: BoxDecoration(
                      gradient: isDone
                          ? const LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [AppColors.teal, AppColors.teal],
                            )
                          : null,
                      color: isDone ? null : theme.disabledColor.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
              ],
            ),
            SizedBox(width: h * 0.018),
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(top: h * 0.006),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      stage.$2,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: isDone ? theme.textTheme.bodyLarge?.color : theme.disabledColor,
                      ),
                    ),
                    SizedBox(height: h * 0.003),
                    Text(
                      stage.$3,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: isDone
                            ? theme.textTheme.bodySmall?.color?.withValues(alpha: 0.7)
                            : theme.disabledColor,
                      ),
                    ),
                    SizedBox(height: h * 0.015),
                  ],
                ),
              ),
            ),
          ],
        );
      }),
    );
  }

  Widget _buildItemRow(dynamic item, ThemeData theme, double w, double h) {
    final qty = (item['quantity'] as num?) ?? 1;
    final price = (item['price'] as num?) ?? 0;
    final name = item['product_name'] ?? 'منتج';

    return Container(
      margin: EdgeInsets.only(bottom: h * 0.008),
      padding: EdgeInsets.symmetric(horizontal: w * 0.03, vertical: h * 0.01),
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: theme.dividerColor.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Container(
            width: h * 0.04,
            height: h * 0.04,
            decoration: BoxDecoration(
              color: AppColors.teal.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Center(
              child: Text(
                '${qty}x',
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: AppColors.teal,
                ),
              ),
            ),
          ),
          SizedBox(width: w * 0.03),
          Expanded(
            child: Text(
              name.toString(),
              style: theme.textTheme.bodyMedium,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Text(
            '${(price * qty).toStringAsFixed(2)} د.أ',
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.bold,
              color: AppColors.navy,
            ),
          ),
        ],
      ),
    );
  }
}
