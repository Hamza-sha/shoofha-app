import 'package:flutter/material.dart';
import 'package:shoofha/core/api/order_api.dart';
import 'package:shoofha/core/theme/app_colors.dart';
import 'package:shoofha/core/utils/time_format.dart';
import 'package:shoofha/core/widgets/premium_snackbar.dart';
import 'package:intl/intl.dart' as intl;
import 'package:shoofha/core/localization/app_localizations.dart';

class MerchantOrdersScreen extends StatefulWidget {
  const MerchantOrdersScreen({super.key});

  @override
  State<MerchantOrdersScreen> createState() => _MerchantOrdersScreenState();
}

class _MerchantOrdersScreenState extends State<MerchantOrdersScreen> {
  String _selectedFilter = 'الكل';
  bool _isLoading = true;
  String? _error;
  List<Map<String, dynamic>> _orders = [];

  // Filter label -> backend status value
  static const Map<String, String?> _filterMap = {
    'الكل': null,
    'بانتظار': 'pending',
    'مؤكد': 'confirmed',
    'قيد التحضير': 'preparing',
    'جاهز': 'shipped',
    'تم التوصيل': 'delivered',
  };

  static const Map<String, String> _statusToArabic = {
    'pending': 'بانتظار',
    'confirmed': 'مؤكد',
    'preparing': 'قيد التحضير',
    'shipped': 'جاهز',
    'delivered': 'تم التوصيل',
    'cancelled': 'ملغي',
  };

  @override
  void initState() {
    super.initState();
    _fetchOrders();
  }

  Future<void> _fetchOrders() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final statusValue = _filterMap[_selectedFilter];
      final orders = await OrderApi.listMerchantOrders(status: statusValue);
      if (mounted) {
        setState(() {
          _orders = orders;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _isLoading = false;
        });
      }
    }
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'pending':
        return AppColors.orange;
      case 'confirmed':
        return AppColors.teal;
      case 'preparing':
        return AppColors.purple;
      case 'shipped':
        return const Color(0xFF2196F3);
      case 'delivered':
        return AppColors.navy;
      case 'cancelled':
        return const Color(0xFFE53935);
      default:
        return AppColors.greyText;
    }
  }

  String? _nextStatus(String current) {
    switch (current) {
      case 'pending':
        return 'confirmed';
      case 'confirmed':
        return 'preparing';
      case 'preparing':
        return 'shipped';
      case 'shipped':
        return 'delivered';
      default:
        return null;
    }
  }

  String _actionLabel(String current) {
    switch (current) {
      case 'pending':
        return 'قبول الطلب';
      case 'confirmed':
        return 'بدء التحضير';
      case 'preparing':
        return 'جاهز للتوصيل';
      case 'shipped':
        return 'تم التوصيل';
      default:
        return '';
    }
  }

  IconData _actionIcon(String current) {
    switch (current) {
      case 'pending':
        return Icons.check_circle_outline;
      case 'confirmed':
        return Icons.restaurant;
      case 'preparing':
        return Icons.local_shipping_outlined;
      case 'shipped':
        return Icons.done_all;
      default:
        return Icons.check;
    }
  }

  Future<void> _updateStatus(String orderId, String newStatus) async {
    try {
      await OrderApi.updateOrderStatus(orderId, newStatus);
      await _fetchOrders();
      if (mounted) {
        PremiumSnackBar.show(
          context,
          message: 'تم تحديث حالة الطلب ✅',
          type: SnackBarType.success,
        );
      }
    } catch (e) {
      if (mounted) {
        PremiumSnackBar.show(
          context,
          message: 'فشل تحديث الحالة: $e',
          type: SnackBarType.error,
        );
      }
    }
  }

  String _formatDate(String? dateStr) {
    if (dateStr == null) return '';
    // parseBackendTime corrects the SQLite naive-UTC quirk that otherwise
    // makes every freshly-placed order read as "منذ 3 ساعة" in Jordan.
    final date = parseBackendTime(dateStr);
    if (date == null) return dateStr;
    final diff = DateTime.now().difference(date);

    if (diff.isNegative || diff.inSeconds < 60) return 'الآن';
    if (diff.inMinutes < 60) return 'منذ ${diff.inMinutes} دقيقة';
    if (diff.inHours < 24) return 'منذ ${diff.inHours} ساعة';
    if (diff.inDays < 7) return 'منذ ${diff.inDays} يوم';
    try {
      return intl.DateFormat('yyyy/MM/dd - HH:mm').format(date);
    } catch (_) {
      return dateStr;
    }
  }

  String _buildItemsSummary(List<dynamic>? items) {
    if (items == null || items.isEmpty) return 'لا توجد منتجات';
    final itemNames = items.map((item) {
      final name = item['product_name'] ?? '';
      final qty = item['quantity'] ?? 1;
      return '$name x$qty';
    }).toList();
    if (itemNames.length <= 2) return itemNames.join('، ');
    return '${itemNames.take(2).join('، ')} +${itemNames.length - 2} آخر';
  }

  @override
  Widget build(BuildContext context) {
    final h = MediaQuery.sizeOf(context).height;
    final w = MediaQuery.sizeOf(context).width;

    return Directionality(
      textDirection: AppLocalizations.of(context).isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        backgroundColor: AppColors.greyLight,
        appBar: AppBar(
          title: const Text(
            'الطلبات الواردة',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          backgroundColor: AppColors.navy,
          foregroundColor: Colors.white,
          centerTitle: true,
          elevation: 0,
        ),
        body: Column(
          children: [
            // Filter chips
            Container(
              color: Colors.white,
              padding: EdgeInsets.symmetric(
                vertical: h * 0.01,
                horizontal: w * 0.03,
              ),
              child: SizedBox(
                height: h * 0.048,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _filterMap.length,
                  separatorBuilder: (_, _) => SizedBox(width: w * 0.02),
                  itemBuilder: (_, i) {
                    final label = _filterMap.keys.elementAt(i);
                    final selected = label == _selectedFilter;
                    return FilterChip(
                      label: Text(label),
                      selected: selected,
                      onSelected: (_) {
                        setState(() => _selectedFilter = label);
                        _fetchOrders();
                      },
                      selectedColor: AppColors.navy,
                      labelStyle: TextStyle(
                        color: selected ? Colors.white : AppColors.navy,
                        fontWeight: FontWeight.w600,
                        fontSize: h * 0.014,
                      ),
                      checkmarkColor: Colors.white,
                      backgroundColor: AppColors.navy.withValues(alpha: 0.06),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                      ),
                      side: BorderSide.none,
                    );
                  },
                ),
              ),
            ),

            // Content area
            Expanded(
              child: _buildContent(h, w),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildContent(double h, double w) {
    if (_isLoading) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.navy),
      );
    }

    if (_error != null) {
      return Center(
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: w * 0.1),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.error_outline,
                size: h * 0.06,
                color: AppColors.greyText,
              ),
              SizedBox(height: h * 0.015),
              Text(
                'حدث خطأ أثناء تحميل الطلبات',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: AppColors.navy,
                  fontSize: h * 0.018,
                  fontWeight: FontWeight.w600,
                ),
              ),
              SizedBox(height: h * 0.008),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: AppColors.greyText,
                  fontSize: h * 0.014,
                ),
              ),
              SizedBox(height: h * 0.02),
              FilledButton.icon(
                onPressed: _fetchOrders,
                icon: const Icon(Icons.refresh, size: 18),
                label: const Text('إعادة المحاولة'),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.navy,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (_orders.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.inbox_outlined,
              size: h * 0.07,
              color: AppColors.greyText.withValues(alpha: 0.5),
            ),
            SizedBox(height: h * 0.015),
            Text(
              'لا توجد طلبات',
              style: TextStyle(
                color: AppColors.greyText,
                fontSize: h * 0.02,
                fontWeight: FontWeight.w600,
              ),
            ),
            SizedBox(height: h * 0.006),
            Text(
              _selectedFilter == 'الكل'
                  ? 'ستظهر الطلبات الجديدة هنا'
                  : 'لا توجد طلبات بحالة "$_selectedFilter"',
              style: TextStyle(
                color: AppColors.greyText.withValues(alpha: 0.7),
                fontSize: h * 0.015,
              ),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _fetchOrders,
      color: AppColors.navy,
      child: ListView.builder(
        padding: EdgeInsets.symmetric(
          horizontal: w * 0.04,
          vertical: h * 0.015,
        ),
        itemCount: _orders.length,
        itemBuilder: (_, i) => _buildOrderCard(_orders[i], h, w),
      ),
    );
  }

  Widget _buildOrderCard(Map<String, dynamic> order, double h, double w) {
    final status = order['status'] as String? ?? 'pending';
    final statusColor = _statusColor(status);
    final arabicStatus = _statusToArabic[status] ?? status;
    final next = _nextStatus(status);
    final orderId = order['id'] as String? ?? '';
    final orderNumber = order['order_number'] as String? ?? '';
    final customerName = order['customer_name'] as String? ?? 'غير معروف';
    final total = order['total'];
    final totalStr = total != null ? '${(total as num).toStringAsFixed(2)} د.أ' : '';
    final items = order['items'] as List<dynamic>?;
    final itemsCount = items?.length ?? 0;
    final createdAt = order['created_at'] as String?;
    final deliveryAddress = order['delivery_address'] as String?;
    final notes = order['notes'] as String?;

    return Container(
      margin: EdgeInsets.only(bottom: h * 0.012),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header with status badge
          Container(
            padding: EdgeInsets.symmetric(
              horizontal: w * 0.04,
              vertical: h * 0.012,
            ),
            decoration: BoxDecoration(
              color: statusColor.withValues(alpha: 0.06),
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(14),
                topRight: Radius.circular(14),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.receipt_long,
                      size: h * 0.02,
                      color: AppColors.navy,
                    ),
                    SizedBox(width: w * 0.015),
                    Text(
                      orderNumber,
                      style: TextStyle(
                        fontSize: h * 0.018,
                        fontWeight: FontWeight.w800,
                        color: AppColors.navy,
                      ),
                    ),
                  ],
                ),
                Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: w * 0.03,
                    vertical: h * 0.004,
                  ),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    arabicStatus,
                    style: TextStyle(
                      fontSize: h * 0.013,
                      fontWeight: FontWeight.w700,
                      color: statusColor,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Body
          Padding(
            padding: EdgeInsets.all(w * 0.04),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Customer info
                Row(
                  children: [
                    CircleAvatar(
                      radius: h * 0.018,
                      backgroundColor: AppColors.navy.withValues(alpha: 0.08),
                      child: Icon(
                        Icons.person_outline,
                        size: h * 0.018,
                        color: AppColors.navy,
                      ),
                    ),
                    SizedBox(width: w * 0.02),
                    Expanded(
                      child: Text(
                        customerName,
                        style: TextStyle(
                          fontSize: h * 0.016,
                          fontWeight: FontWeight.w600,
                          color: AppColors.navy,
                        ),
                      ),
                    ),
                    Text(
                      _formatDate(createdAt),
                      style: TextStyle(
                        fontSize: h * 0.013,
                        color: AppColors.greyText,
                      ),
                    ),
                  ],
                ),
                SizedBox(height: h * 0.012),

                // Items summary
                Container(
                  width: double.infinity,
                  padding: EdgeInsets.symmetric(
                    horizontal: w * 0.03,
                    vertical: h * 0.008,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.greyLight,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.shopping_bag_outlined,
                        size: h * 0.017,
                        color: AppColors.greyText,
                      ),
                      SizedBox(width: w * 0.015),
                      Expanded(
                        child: Text(
                          _buildItemsSummary(items),
                          style: TextStyle(
                            fontSize: h * 0.014,
                            color: AppColors.greyText,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Text(
                        '$itemsCount منتجات',
                        style: TextStyle(
                          fontSize: h * 0.013,
                          color: AppColors.greyText,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(height: h * 0.01),

                // Delivery address if present
                if (deliveryAddress != null && deliveryAddress.isNotEmpty) ...[
                  Row(
                    children: [
                      Icon(
                        Icons.location_on_outlined,
                        size: h * 0.016,
                        color: AppColors.greyText,
                      ),
                      SizedBox(width: w * 0.01),
                      Expanded(
                        child: Text(
                          deliveryAddress,
                          style: TextStyle(
                            fontSize: h * 0.013,
                            color: AppColors.greyText,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: h * 0.006),
                ],

                // Notes if present
                if (notes != null && notes.isNotEmpty) ...[
                  Row(
                    children: [
                      Icon(
                        Icons.note_outlined,
                        size: h * 0.016,
                        color: AppColors.greyText,
                      ),
                      SizedBox(width: w * 0.01),
                      Expanded(
                        child: Text(
                          notes,
                          style: TextStyle(
                            fontSize: h * 0.013,
                            color: AppColors.greyText,
                            fontStyle: FontStyle.italic,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: h * 0.006),
                ],

                // Total + action
                SizedBox(height: h * 0.006),
                Row(
                  children: [
                    Text(
                      totalStr,
                      style: TextStyle(
                        fontSize: h * 0.02,
                        fontWeight: FontWeight.w800,
                        color: AppColors.navy,
                      ),
                    ),
                    const Spacer(),
                    if (next != null)
                      SizedBox(
                        height: h * 0.04,
                        child: FilledButton.icon(
                          onPressed: () => _updateStatus(orderId, next),
                          icon: Icon(_actionIcon(status), size: h * 0.016),
                          label: Text(
                            _actionLabel(status),
                            style: TextStyle(
                              fontSize: h * 0.014,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          style: FilledButton.styleFrom(
                            backgroundColor: statusColor,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                            padding: EdgeInsets.symmetric(horizontal: w * 0.04),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
