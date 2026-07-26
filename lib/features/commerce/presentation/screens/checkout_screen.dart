import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:shoofha/core/responsive/responsive.dart';
import 'package:shoofha/core/theme/app_colors.dart';
import 'package:shoofha/core/widgets/premium_dialog.dart';
import 'package:shoofha/core/widgets/premium_snackbar.dart';
import 'package:shoofha/features/cart/application/cart_controller.dart';
import 'package:shoofha/features/feed/application/feed_interaction_logger.dart';
import 'package:shoofha/features/main_shell/presentation/main_shell.dart';
import 'package:shoofha/features/store/domain/store_models.dart';
import 'package:shoofha/features/commerce/presentation/screens/order_success_screen.dart';
import 'package:shoofha/core/api/order_api.dart';
import 'package:shoofha/core/services/stripe_service.dart';
import 'package:shoofha/core/api/coupon_api.dart';
import 'package:shoofha/core/config/feature_gates.dart';
import 'package:shoofha/core/auth/guest_guard.dart';
import 'package:shoofha/core/localization/app_localizations.dart';

enum DeliveryMethod { delivery, pickup, coordinate }

enum PaymentMethod { cashOnDelivery, visa }

class CheckoutScreen extends ConsumerStatefulWidget {
  const CheckoutScreen({super.key});

  @override
  ConsumerState<CheckoutScreen> createState() => _CheckoutScreenState();
}

/// SharedPreferences key for the user's saved delivery address. Stored
/// as a single free-text string (city + area + street + notes), produced
/// by the address editor below and reused across sessions.
const _kSavedDeliveryAddress = 'shoofha_delivery_address';

class _CheckoutScreenState extends ConsumerState<CheckoutScreen>
    with TickerProviderStateMixin {
  bool _submitting = false;

  DeliveryMethod _deliveryMethod = DeliveryMethod.delivery;
  PaymentMethod _paymentMethod = PaymentMethod.cashOnDelivery;

  /// The resolved delivery address used for the order. Seeded from
  /// SharedPreferences in initState and updated via the editor sheet.
  String _deliveryAddress = '';

  // Coupon
  final _couponCtrl = TextEditingController();
  bool _couponLoading = false;
  double _couponDiscount = 0.0;
  String? _couponId;
  String? _couponMessage;
  bool _couponApplied = false;

  final List<_UndoRemoval> _undoQueue = <_UndoRemoval>[];
  bool _snackShowing = false;

  late final AnimationController _bodyController;
  late final Animation<double> _bodyOpacity;
  late final Animation<Offset> _bodySlide;

  @override
  void initState() {
    super.initState();
    // Funnel milestone: the user entered checkout (EVENT_TAXONOMY_V1).
    ref.read(feedInteractionLoggerProvider).logCheckoutStarted(surface: 'checkout');

    _bodyController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _bodyOpacity = Tween<double>(
      begin: 0.0,
      end: 1.0,
    ).animate(CurvedAnimation(parent: _bodyController, curve: Curves.easeOut));
    _bodySlide = Tween<Offset>(begin: const Offset(0, 0.03), end: Offset.zero)
        .animate(
          CurvedAnimation(parent: _bodyController, curve: Curves.easeOutCubic),
        );

    Future<void>.delayed(const Duration(milliseconds: 150), () {
      if (mounted) _bodyController.forward();
    });

    _loadSavedAddress();
  }

  Future<void> _loadSavedAddress() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_kSavedDeliveryAddress);
      if (saved != null && saved.trim().isNotEmpty && mounted) {
        setState(() => _deliveryAddress = saved);
      }
    } catch (_) {
      // Non-fatal — keep the default city fallback.
    }
  }

  Future<void> _editAddress() async {
    final result = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => _AddressEditorSheet(initial: _deliveryAddress),
    );

    if (result == null || result.trim().isEmpty) return;

    setState(() => _deliveryAddress = result.trim());

    // Persist for future checkouts.
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kSavedDeliveryAddress, result.trim());
    } catch (_) {}
  }

  @override
  void dispose() {
    _bodyController.dispose();
    _couponCtrl.dispose();
    super.dispose();
  }

  // _generateOrderId() removed: it fabricated an 'SH-<millis>' order number
  // that was shown to the user as if it were a real order id when the server
  // response lacked one. Order identifiers now come only from the backend.

  Future<void> _applyCoupon() async {
    final code = _couponCtrl.text.trim();
    if (code.isEmpty) return;

    final cartState = ref.read(cartControllerProvider);
    setState(() => _couponLoading = true);

    try {
      final res = await CouponApi.validateCoupon(
        code: code,
        orderTotal: cartState.subTotal,
      );
      if (mounted) {
        setState(() {
          _couponDiscount = (res['discount'] as num?)?.toDouble() ?? 0.0;
          _couponId = res['coupon_id'] as String?;
          _couponMessage = res['message'] as String?;
          _couponApplied = true;
          _couponLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _couponDiscount = 0.0;
          _couponId = null;
          _couponMessage = _friendlyCouponError(e);
          _couponApplied = false;
          _couponLoading = false;
        });
      }
    }
  }

  String _friendlyCouponError(Object e) {
    final s = e.toString();
    if (s.contains('404')) return 'coupon_invalid_or_expired';
    if (s.contains('400')) return 'coupon_conditions_not_met';
    if (s.contains('403')) return 'coupon_already_used';
    if (s.contains('SocketException') || s.contains('TimeoutException')) return 'check_internet';
    return 'coupon_invalid';
  }

  void _removeCoupon() {
    setState(() {
      _couponDiscount = 0.0;
      _couponId = null;
      _couponMessage = null;
      _couponApplied = false;
      _couponCtrl.clear();
    });
  }

  void _safeBack(BuildContext context) {
    final router = GoRouter.of(context);
    if (router.canPop()) {
      router.pop();
      return;
    }

    // ✅ fallback آمن
    MainShellTabs.goCart();
    context.go('/app');
  }

  Future<void> _placeOrder(BuildContext context) async {
    final allowed = await requireLogin(context);
    if (!allowed) return;
    if (!context.mounted) return;

    if (_deliveryMethod == DeliveryMethod.delivery && _deliveryAddress.isEmpty) {
      PremiumSnackBar.show(
        context,
        message: AppLocalizations.of(context).tr('checkout_enter_address'),
        type: SnackBarType.error,
      );
      return;
    }

    if (_submitting) return;

    final cartState = ref.read(cartControllerProvider);
    if (cartState.items.isEmpty) return;

    // Group the cart by store. One order is created per store group so
    // products from multiple merchants aren't silently merged into a
    // single order targeting the first item's store.
    final groups = cartState.itemsByStore;
    final isMultiStore = groups.length > 1;

    // Warn the user that checkout will create N separate orders when the
    // cart spans multiple stores, and that Visa will be charged once per
    // store.
    if (isMultiStore) {
      final confirmed = await PremiumDialog.showConfirm<bool>(
        context,
        title: AppLocalizations.of(context).tr('multi_store_orders_title'),
        content: AppLocalizations.of(context).tr('multi_store_content').replaceAll('%n', groups.length.toString()),
        confirmLabel: AppLocalizations.of(context).tr('continue_btn'),
        cancelLabel: AppLocalizations.of(context).tr('cancel'),
        icon: Icons.storefront_rounded,
        iconColor: AppColors.teal,
      );
      if (confirmed != true) return;
    }

    setState(() => _submitting = true);

    final deliveryAddress = _deliveryMethod == DeliveryMethod.delivery
        ? _deliveryAddress
        : (_deliveryMethod == DeliveryMethod.pickup
            ? 'استلام من المتجر'
            : 'تنسيق مباشر مع البائع');
    final paymentLabel = _paymentMethod == PaymentMethod.visa
        ? 'مدفوع إلكترونياً'
        : 'الدفع عند الاستلام';

    final placedOrderIds = <String>[];
    double placedTotal = 0.0;

    try {
      for (final entry in groups.entries) {
        final storeId = entry.key;
        final storeItems = entry.value
            .map((i) => {
                  'product_id': i.product.id,
                  'quantity': i.quantity,
                  if (i.originReelId != null) 'origin_reel_id': i.originReelId,
                })
            .toList();

        // 1. If Visa, present Stripe payment sheet for THIS store's subtotal.
        //    Throws PaymentUnavailableException while payments are contained;
        //    that propagates to the catch below and is shown to the user. No
        //    order is created in that case.
        if (_paymentMethod == PaymentMethod.visa) {
          final paid = await StripeService.presentPaymentSheet(
            storeId: storeId,
            items: storeItems,
            deliveryAddress: deliveryAddress,
            notes: 'طلب تم دفعه إلكترونياً',
          );
          if (!paid) {
            // User cancelled or payment failed on this store's sheet.
            // Stop here — previously placed (and paid) orders stand.
            break;
          }
        }

        // 2. Create the order on backend for this store.
        final res = await OrderApi.createOrder(
          storeId: storeId,
          items: storeItems,
          deliveryAddress: deliveryAddress,
          notes: paymentLabel,
          paymentMethod:
              _paymentMethod == PaymentMethod.visa ? 'stripe' : 'cod',
        );

        // Use the server's identifier only. Falling back to a client-generated
        // 'SH-<millis>' here showed the user a fabricated order number that
        // matched no database row (CLAUDE.md: never present frontend-generated
        // ids as real database ids). If the server returned neither, that is a
        // contract failure and must surface as an error, not a pretty fake.
        final orderId = (res['order_number'] ?? res['id'])?.toString();
        if (orderId == null || orderId.isEmpty) {
          throw Exception(
            'لم يُرجع الخادم رقم الطلب. لم يتم تأكيد الطلب.',
          );
        }
        placedOrderIds.add(orderId);
        placedTotal += (res['total'] as num?)?.toDouble() ?? 0.0;

        // Server-confirmed order_created: logged only after the backend
        // returned the real order — never a client-invented success.
        final serverOrderId = res['id']?.toString();
        if (serverOrderId != null && serverOrderId.isNotEmpty) {
          ref.read(feedInteractionLoggerProvider)
              .logOrderCreated(serverOrderId, storeId: storeId);
        }

        // Clear only this store's items from the cart so a retry picks up
        // where we left off without duplicating.
        ref.read(cartControllerProvider.notifier).removeItemsForStore(storeId);
      }

      // Mark coupon as used once, after the full batch completes.
      if (placedOrderIds.isNotEmpty && _couponApplied && _couponId != null) {
        CouponApi.useCoupon(_couponId!);
      }

      if (placedOrderIds.isEmpty) {
        // Nothing placed (e.g. user backed out of the first Stripe sheet).
        if (context.mounted) setState(() => _submitting = false);
        return;
      }

      if (context.mounted) {
        context.goNamed(
          'order-success',
          extra: OrderSuccessArgs(
            // If multiple orders were created, show the first id with a
            // +N hint; OrderSuccessScreen can decide what to display.
            orderId: isMultiStore && placedOrderIds.length > 1
                ? '${placedOrderIds.first} (+${placedOrderIds.length - 1})'
                : placedOrderIds.first,
            total: placedTotal,
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        final partial = placedOrderIds.isNotEmpty
            ? '\n${AppLocalizations.of(context).tr('partial_orders_created').replaceAll('%n', placedOrderIds.length.toString())}'
            : '';
        PremiumSnackBar.show(
          context,
          message: '${_friendlyCheckoutError(e)}$partial',
          type: SnackBarType.error,
        );
        setState(() => _submitting = false);
      }
    }
  }

  /// Translate raw exception strings to a user-friendly Arabic message so
  /// we never leak `Exception:`, `ApiException(500): ...` or stack frames
  /// into the snackbar. Maps known backend codes to specific guidance.
  ///
  /// Returns **translated text**, not a localization key. This previously
  /// returned bare keys such as `'store_not_verified'`, and the only caller
  /// passes the result straight to `PremiumSnackBar.show(...)` — so the user
  /// was shown the raw identifier instead of the Arabic sentence that already
  /// existed in `AppLocalizations`. Resolving the key here keeps every exit
  /// path of this function a finished, user-presentable string.
  String _friendlyCheckoutError(Object e) {
    // Containment already carries a finished, user-presentable Arabic
    // sentence — pass it through rather than flattening it into a generic
    // "unexpected error", which would hide *why* payment is unavailable.
    if (e is PaymentUnavailableException) {
      return e.message;
    }

    final t = AppLocalizations.of(context);
    final s = e.toString();
    if (s.contains('403') || s.contains('غير موثّق') || s.contains('التوثيق')) {
      return t.tr('store_not_verified');
    }
    if (s.contains('409')) {
      return t.tr('products_unavailable');
    }
    if (s.contains('401')) {
      return t.tr('session_expired');
    }
    if (s.contains('SocketException') || s.contains('TimeoutException')) {
      return t.tr('connection_failed_retry');
    }
    if (s.contains('Stripe')) {
      return t.tr('stripe_payment_failed');
    }
    return t.tr('unexpected_error_retry');
  }

  void _enqueueUndo({
    required ScaffoldMessengerState messenger,
    required _UndoRemoval removal,
  }) {
    _undoQueue.add(removal);
    _showNextUndoIfNeeded(messenger);
  }

  void _showNextUndoIfNeeded(ScaffoldMessengerState messenger) {
    if (_snackShowing) return;
    if (_undoQueue.isEmpty) return;
    if (!mounted) return; // ✅ حماية إضافية

    _snackShowing = true;

    final current = _undoQueue.first;

    // ما نمسح القديم: نعمل hide للحالي عشان يصير Queue مرتب
    messenger.hideCurrentSnackBar();

    PremiumSnackBar.show(
      context,
      message: '${AppLocalizations.of(context).tr("item_removed")}: ${current.productName}',
      actionLabel: AppLocalizations.of(context).tr('undo'),
      onActionPressed: () {
        current.undo();
        current.didUndo = true;
      },
      type: SnackBarType.info,
      duration: const Duration(seconds: 3),
      clearQueue: false,
    )
        .closed
        .then((_) {
          // ✅ لو انسكر السناك: نشيل العنصر ونعرض اللي بعده
          if (_undoQueue.isNotEmpty && identical(_undoQueue.first, current)) {
            _undoQueue.removeAt(0);
          } else {
            // احتياط لو صار اختلاف
            _undoQueue.remove(current);
          }

          _snackShowing = false;

          if (!mounted) return;

          // ✅ (اختياري) لو بدك Feedback صغير بعد التراجع
          // if (current.didUndo) {
          //   messenger.showSnackBar(
          //     const SnackBar(
          //       content: Text('تم التراجع عن الحذف'),
          //       duration: Duration(milliseconds: 900),
          //       behavior: SnackBarBehavior.floating,
          //     ),
          //   );
          // }

          _showNextUndoIfNeeded(messenger);
        });
  }

  void _removeItemWithUndo(BuildContext context, CartItem item) {
    final cartNotifier = ref.read(cartControllerProvider.notifier);
    final messenger = ScaffoldMessenger.of(context);

    // احذف
    cartNotifier.removeItem(item.product.id);

    // جهّز undo entry (بدون ref داخل SnackBar)
    final removal = _UndoRemoval(
      productName: item.product.name,
      undo: () {
        cartNotifier.addItem(item.product, quantity: item.quantity);
      },
      // didUndo: false // ✅ مش ضروري لأنه صار default
    );

    _enqueueUndo(messenger: messenger, removal: removal);
  }

  @override
  Widget build(BuildContext context) {
    final cartState = ref.watch(cartControllerProvider);
    final cartItems = cartState.items;

    final w = Responsive.width(context);
    final h = Responsive.height(context);
    final cs = Theme.of(context).colorScheme;
    final theme = Theme.of(context);

    return Directionality(
      textDirection: AppLocalizations.of(context).isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        appBar: AppBar(
          title: Text(AppLocalizations.of(context).tr('complete_order_title')),
          centerTitle: true,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_ios_new),
            onPressed: () => _safeBack(context),
          ),
        ),

        /// ===== Body =====
        body: SlideTransition(
          position: _bodySlide,
          child: FadeTransition(
            opacity: _bodyOpacity,
            child: cartItems.isEmpty
                ? Center(
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: w * 0.1),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'لا يوجد عناصر في السلة لإتمام الطلب.',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          SizedBox(height: h * 0.02),
                          SizedBox(
                            width: double.infinity,
                            child: OutlinedButton(
                              onPressed: () => _safeBack(context),
                              child: Text(AppLocalizations.of(context).tr('back_to_cart')),
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : SingleChildScrollView(
                    padding: EdgeInsets.symmetric(
                      horizontal: w * 0.06,
                      vertical: h * 0.02,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        /// ===== Delivery Method =====
                        Text(
                          'طريقة الاستلام',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        SizedBox(height: h * 0.010),

                        Container(
                          width: double.infinity,
                          padding: EdgeInsets.all(w * 0.035),
                          decoration: BoxDecoration(
                            color: cs.surface,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: cs.outline.withValues(alpha: 0.25),
                            ),
                          ),
                          child: Column(
                            children: [
                              _ChoiceRow(
                                icon: Icons.local_shipping_outlined,
                                title: AppLocalizations.of(context).tr('deliver_to_address'),
                                selected:
                                    _deliveryMethod == DeliveryMethod.delivery,
                                onTap: () {
                                  setState(() {
                                    _deliveryMethod = DeliveryMethod.delivery;
                                  });
                                },
                              ),
                              SizedBox(height: h * 0.008),
                              _ChoiceRow(
                                icon: Icons.store_mall_directory_outlined,
                                title: AppLocalizations.of(context).tr('pickup_from_store_option'),
                                selected:
                                    _deliveryMethod == DeliveryMethod.pickup,
                                onTap: () {
                                  setState(() {
                                    _deliveryMethod = DeliveryMethod.pickup;
                                  });
                                },
                              ),
                              SizedBox(height: h * 0.008),
                              _ChoiceRow(
                                icon: Icons.chat_bubble_outline_rounded,
                                title: 'تنسيق وتواصل مباشر مع البائع (معاينة أو تسليم شخصي)',
                                selected:
                                    _deliveryMethod == DeliveryMethod.coordinate,
                                onTap: () {
                                  setState(() {
                                    _deliveryMethod = DeliveryMethod.coordinate;
                                  });
                                },
                              ),
                            ],
                          ),
                        ),

                        SizedBox(height: h * 0.025),

                        /// ===== Address =====
                        Text(
                          _deliveryMethod == DeliveryMethod.delivery
                              ? 'عنوان التوصيل'
                              : (_deliveryMethod == DeliveryMethod.pickup
                                  ? 'موقع الاستلام'
                                  : 'طريقة التنسيق'),
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        SizedBox(height: h * 0.008),

                        if (_deliveryMethod == DeliveryMethod.delivery)
                          Container(
                            width: double.infinity,
                            padding: EdgeInsets.all(w * 0.035),
                            decoration: BoxDecoration(
                              color: cs.surface,
                              borderRadius: BorderRadius.circular(16),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.04),
                                  blurRadius: 8,
                                  offset: const Offset(0, 3),
                                ),
                              ],
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.location_on_outlined,
                                  color: cs.primary,
                                  size: w * 0.07,
                                ),
                                SizedBox(width: w * 0.03),
                                Expanded(
                                  child: Text(
                                    _deliveryAddress.isEmpty ? 'لم يتم تحديد عنوان التوصيل' : _deliveryAddress,
                                    style: theme.textTheme.bodyMedium,
                                  ),
                                ),
                                TextButton(
                                  onPressed: _editAddress,
                                  child: Text(AppLocalizations.of(context).tr('edit')),
                                ),
                              ],
                            ),
                          )
                        else if (_deliveryMethod == DeliveryMethod.pickup)
                          Container(
                            width: double.infinity,
                            padding: EdgeInsets.all(w * 0.035),
                            decoration: BoxDecoration(
                              color: cs.surface,
                              borderRadius: BorderRadius.circular(16),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.04),
                                  blurRadius: 8,
                                  offset: const Offset(0, 3),
                                ),
                              ],
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.storefront_outlined,
                                  color: cs.primary,
                                  size: w * 0.07,
                                ),
                                SizedBox(width: w * 0.03),
                                Expanded(
                                  child: Text(
                                    'سيتم تجهيز الطلب للاستلام من المتجر.\n(سيظهر عنوان المتجر الحقيقي لاحقاً)',
                                    style: theme.textTheme.bodyMedium,
                                  ),
                                ),
                              ],
                            ),
                          )
                        else
                          Container(
                            width: double.infinity,
                            padding: EdgeInsets.all(w * 0.035),
                            decoration: BoxDecoration(
                              color: cs.surface,
                              borderRadius: BorderRadius.circular(16),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.04),
                                  blurRadius: 8,
                                  offset: const Offset(0, 3),
                                ),
                              ],
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.chat_bubble_outline_rounded,
                                  color: cs.primary,
                                  size: w * 0.07,
                                ),
                                SizedBox(width: w * 0.03),
                                Expanded(
                                  child: Text(
                                    'سيتم التواصل مع البائع مباشرة عبر المحادثات بعد تأكيد الطلب لتنسيق موعد ومكان المعاينة أو التسليم الخاص.',
                                    style: theme.textTheme.bodyMedium,
                                  ),
                                ),
                              ],
                            ),
                          ),

                        SizedBox(height: h * 0.025),

                        /// ===== Products =====
                        Text(
                          'المنتجات',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        SizedBox(height: h * 0.010),

                        ...cartItems.map((item) {
                          final store = kStores.firstWhere(
                            (s) => s.id == item.product.storeId,
                            orElse: () => StoreModel(
                              id: 'unknown',
                              name: AppLocalizations.of(context).tr('store'),
                              category: '',
                              rating: 0,
                              distanceKm: 0,
                              color: cs.primary,
                            ),
                          );

                          return Padding(
                            padding: EdgeInsets.only(bottom: h * 0.010),
                            child: _CheckoutItemTile(
                              product: item.product,
                              quantity: item.quantity,
                              storeName: store.name,
                              onRemove: () =>
                                  _removeItemWithUndo(context, item),
                            ),
                          );
                        }),

                        SizedBox(height: h * 0.02),

                        /// ===== Payment =====
                        Text(
                          'طريقة الدفع',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        SizedBox(height: h * 0.010),

                        Container(
                          width: double.infinity,
                          padding: EdgeInsets.all(w * 0.035),
                          decoration: BoxDecoration(
                            color: cs.surface,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: cs.outline.withValues(alpha: 0.25),
                            ),
                          ),
                          child: Column(
                            children: [
                              _ChoiceRow(
                                icon: Icons.payments_outlined,
                                title: AppLocalizations.of(context).tr('cash_on_delivery'),
                                selected:
                                    _paymentMethod ==
                                    PaymentMethod.cashOnDelivery,
                                trailing: Icon(
                                  Icons.check_circle,
                                  color: Colors.green.withValues(alpha: 0.95),
                                ),
                                onTap: () {
                                  setState(() {
                                    _paymentMethod =
                                        PaymentMethod.cashOnDelivery;
                                  });
                                },
                              ),
                              SizedBox(height: h * 0.010),
                              // P0-PAY-CONTAINMENT: electronic payment is
                              // disabled until the payment cycle is complete.
                              // The row stays visible but non-selectable and
                              // states why, so the option cannot be tapped into
                              // a dead end (previously it 404'd and silently
                              // did nothing).
                              _ChoiceRow(
                                icon: Icons.credit_card,
                                title: 'Visa / MasterCard',
                                subtitle: FeatureGates.electronicPaymentsEnabled
                                    ? AppLocalizations.of(context)
                                        .tr('secure_stripe_payment')
                                    : 'الدفع الإلكتروني غير متاح حالياً',
                                enabled: FeatureGates.electronicPaymentsEnabled,
                                selected: _paymentMethod == PaymentMethod.visa,
                                onTap: () {
                                  setState(() {
                                    _paymentMethod = PaymentMethod.visa;
                                  });
                                },
                              ),
                            ],
                          ),
                        ),

                        SizedBox(height: h * 0.025),

                        /// ===== Coupon =====
                        Text(
                          'كوبون خصم',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        SizedBox(height: h * 0.010),

                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _couponCtrl,
                                enabled: !_couponApplied,
                                decoration: InputDecoration(
                                  hintText: AppLocalizations.of(context).tr('enter_coupon_code'),
                                  isDense: true,
                                  contentPadding: EdgeInsets.symmetric(
                                    horizontal: w * 0.035,
                                    vertical: h * 0.012,
                                  ),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                              ),
                            ),
                            SizedBox(width: w * 0.02),
                            if (_couponApplied)
                              IconButton(
                                onPressed: _removeCoupon,
                                icon: Icon(Icons.close, color: cs.error),
                              )
                            else
                              FilledButton(
                                onPressed: _couponLoading ? null : _applyCoupon,
                                style: FilledButton.styleFrom(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: w * 0.04,
                                    vertical: h * 0.012,
                                  ),
                                ),
                                child: _couponLoading
                                    ? SizedBox(
                                        width: h * 0.02,
                                        height: h * 0.02,
                                        child: const CircularProgressIndicator(strokeWidth: 2),
                                      )
                                    : Text(AppLocalizations.of(context).tr('apply_coupon')),
                              ),
                          ],
                        ),

                        if (_couponMessage != null) ...[
                          SizedBox(height: h * 0.008),
                          Text(
                            _couponMessage!,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: _couponApplied ? Colors.green : cs.error,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],

                        SizedBox(height: h * 0.03),
                      ],
                    ),
                  ),
          ),
        ),

        /// ===== Bottom CTA =====
        bottomNavigationBar: cartItems.isEmpty
            ? null
            : SafeArea(
                top: false,
                child: Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: w * 0.06,
                    vertical: h * 0.02,
                  ),
                  decoration: BoxDecoration(
                    color: cs.surface,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.06),
                        blurRadius: 8,
                        offset: const Offset(0, -2),
                      ),
                    ],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _SummaryRow(label: AppLocalizations.of(context).tr('subtotal'), value: cartState.subTotal),
                      SizedBox(height: h * 0.006),
                      _SummaryRow(
                        label: AppLocalizations.of(context).tr('delivery_fee'),
                        value: _deliveryMethod == DeliveryMethod.pickup
                            ? 0
                            : cartState.deliveryFee,
                      ),
                      if (_couponApplied && _couponDiscount > 0) ...[
                        SizedBox(height: h * 0.006),
                        _SummaryRow(
                          label: AppLocalizations.of(context).tr('coupon_discount'),
                          value: -_couponDiscount,
                          isDiscount: true,
                        ),
                      ],
                      Divider(height: h * 0.03),
                      _SummaryRow(
                        label: AppLocalizations.of(context).tr('total'),
                        value: (_deliveryMethod == DeliveryMethod.pickup
                            ? cartState.subTotal
                            : cartState.total) - _couponDiscount,
                        isBold: true,
                      ),
                      SizedBox(height: h * 0.015),
                      if (_submitting) ...[
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: cs.primary,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Text(
                              AppLocalizations.of(context).tr('confirming_order'),
                              style: const TextStyle(fontFamily: 'Cairo', fontSize: 13, color: Colors.white70),
                            ),
                          ],
                        ),
                      ] else ...[
                        // Slide to Pay (Premium Option)
                        Directionality(
                          textDirection: TextDirection.ltr,
                          child: SlideToPay(
                            isSubmitting: _submitting,
                            onSlideComplete: () {
                              _placeOrder(context);
                            },
                          ),
                        ),
                        const SizedBox(height: 12),
                        // Alternative standard payment buttons
                        Row(
                          children: [
                            // Apple Pay / Google Pay Mock Button
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () {
                                  HapticFeedback.lightImpact();
                                  _placeOrder(context);
                                },
                                icon: const Icon(Icons.apple, size: 18, color: Colors.white),
                                label: const Text('Apple Pay', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11)),
                                style: OutlinedButton.styleFrom(
                                  side: const BorderSide(color: Colors.white24),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                  padding: const EdgeInsets.symmetric(vertical: 10),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            // Visa / Cash Traditional Button
                            Expanded(
                              child: FilledButton(
                                onPressed: () {
                                  HapticFeedback.lightImpact();
                                  _placeOrder(context);
                                },
                                style: FilledButton.styleFrom(
                                  backgroundColor: AppColors.teal,
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                  padding: const EdgeInsets.symmetric(vertical: 10),
                                ),
                                child: const Text(
                                  'دفع الآن عادياً',
                                  style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 11, color: Colors.white),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ),
      ),
    );
  }
}

class _UndoRemoval {
  final String productName;
  final VoidCallback undo;

  // ✅ FIX: لازم قيمة افتراضية لأنه non-nullable
  bool didUndo;

  _UndoRemoval({
    required this.productName,
    required this.undo,
    // ignore: unused_element_parameter
    this.didUndo = false, // ✅ أهم تعديل لحل الخطأ
  });
}

/// ✅ نفس ستايلك، بس Widget صغير يساعدنا نعمل اختيار (Radio-like)
class _ChoiceRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final bool selected;
  final bool enabled;
  final Widget? trailing;
  final VoidCallback onTap;

  const _ChoiceRow({
    required this.icon,
    required this.title,
    required this.selected,
    required this.onTap,
    this.subtitle,
    this.enabled = true,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final w = Responsive.width(context);
    final cs = Theme.of(context).colorScheme;
    final theme = Theme.of(context);

    return Opacity(
      opacity: enabled ? 1 : 0.55,
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: w * 0.01),
          child: Row(
            children: [
              Icon(icon, color: cs.primary),
              SizedBox(width: w * 0.03),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: theme.textTheme.bodyMedium),
                    if (subtitle != null)
                      Padding(
                        padding: EdgeInsets.only(top: w * 0.01),
                        child: Text(
                          subtitle!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.hintColor,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              if (trailing != null) ...[trailing!, SizedBox(width: w * 0.02)],
              Icon(
                selected ? Icons.radio_button_checked : Icons.radio_button_off,
                color: selected ? cs.primary : cs.outline,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CheckoutItemTile extends StatelessWidget {
  final StoreProduct product;
  final int quantity;
  final String storeName;
  final VoidCallback onRemove;

  const _CheckoutItemTile({
    required this.product,
    required this.quantity,
    required this.storeName,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final w = Responsive.width(context);
    final h = Responsive.height(context);
    final cs = Theme.of(context).colorScheme;
    final theme = Theme.of(context);

    return Container(
      padding: EdgeInsets.all(w * 0.03),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: cs.outline.withValues(alpha: 0.30)),
      ),
      child: Row(
        children: [
          Container(
            width: w * 0.12,
            height: w * 0.12,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                colors: [
                  product.color.withValues(alpha: 0.90),
                  product.color.withValues(alpha: 0.60),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
            child: Center(
              child: Text(
                product.name.isNotEmpty ? product.name.characters.first : '?',
                style: TextStyle(
                  fontSize: w * 0.05,
                  fontWeight: FontWeight.bold,
                  color: Colors.white.withValues(alpha: 0.98),
                ),
              ),
            ),
          ),
          SizedBox(width: w * 0.03),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        product.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyLarge?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    InkWell(
                      onTap: onRemove,
                      borderRadius: BorderRadius.circular(10),
                      child: Padding(
                        padding: EdgeInsets.all(w * 0.015),
                        child: Icon(
                          Icons.delete_outline_rounded,
                          size: w * 0.055,
                          color: cs.error.withValues(alpha: 0.95),
                        ),
                      ),
                    ),
                  ],
                ),
                SizedBox(height: h * 0.003),
                Text(
                  storeName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: cs.primary.withValues(alpha: 0.75),
                  ),
                ),
                SizedBox(height: h * 0.003),
                Text(
                  '${product.price.toStringAsFixed(2)} ${AppLocalizations.of(context).tr('currency_per_unit')}',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
          SizedBox(width: w * 0.02),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text('x$quantity', style: theme.textTheme.bodyMedium),
              SizedBox(height: h * 0.003),
              Text(
                '${(product.price * quantity).toStringAsFixed(2)} ${AppLocalizations.of(context).tr('currency')}',
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  final String label;
  final double value;
  final bool isBold;
  final bool isDiscount;

  const _SummaryRow({
    required this.label,
    required this.value,
    this.isBold = false,
    this.isDiscount = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final style =
        (isBold
                ? theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  )
                : theme.textTheme.bodyMedium)
            ?.copyWith(height: 1.2);

    final discountStyle = isDiscount ? style?.copyWith(color: Colors.green) : style;

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: discountStyle),
        Text('${value.toStringAsFixed(2)} ${AppLocalizations.of(context).tr('currency')}', style: discountStyle),
      ],
    );
  }
}

/// Modal sheet that collects a delivery address as structured fields
/// (city, area, street, building, landmark / notes) and returns it as a
/// single formatted string the caller can persist and reuse.
///
/// Kept intentionally minimal — no geocoding, no map pin — because those
/// dependencies are outside Sprint 1 scope. We can upgrade to a map picker
/// later without changing the call-site.
class _AddressEditorSheet extends StatefulWidget {
  final String initial;
  const _AddressEditorSheet({required this.initial});

  @override
  State<_AddressEditorSheet> createState() => _AddressEditorSheetState();
}

class _AddressEditorSheetState extends State<_AddressEditorSheet> {
  late final TextEditingController _recipientName;
  late final TextEditingController _recipientPhone;
  late final TextEditingController _city;
  late final TextEditingController _area;
  late final TextEditingController _street;
  late final TextEditingController _building;
  late final TextEditingController _notes;

  @override
  void initState() {
    super.initState();
    _recipientName = TextEditingController();
    _recipientPhone = TextEditingController();
    _city = TextEditingController();
    _area = TextEditingController();
    _street = TextEditingController();
    _building = TextEditingController();
    _notes = TextEditingController();

    // Best-effort parse initial value if present
    if (widget.initial.isNotEmpty) {
      try {
        final lines = widget.initial.split('\n');
        for (final line in lines) {
          if (line.startsWith('الاسم: ')) {
            _recipientName.text = line.substring(7);
          } else if (line.startsWith('الهاتف: ')) {
            _recipientPhone.text = line.substring(8);
          } else if (line.startsWith('العنوان: ')) {
            final addrPart = line.substring(9);
            final parts = addrPart.split('،').map((e) => e.trim()).toList();
            if (parts.isNotEmpty) _city.text = parts.first;
            if (parts.length > 1) _area.text = parts[1];
            if (parts.length > 2) _street.text = parts[2];
            if (parts.length > 3) _building.text = parts[3];
          }
        }
      } catch (_) {}
    }
  }

  @override
  void dispose() {
    _recipientName.dispose();
    _recipientPhone.dispose();
    _city.dispose();
    _area.dispose();
    _street.dispose();
    _building.dispose();
    _notes.dispose();
    super.dispose();
  }

  String _compose() {
    final tokens = <String>[
      _city.text.trim(),
      _area.text.trim(),
      _street.text.trim(),
      _building.text.trim(),
    ].where((t) => t.isNotEmpty).toList();
    final base = tokens.join('، ');
    final notes = _notes.text.trim();
    final address = notes.isEmpty ? base : '$base\n($notes)';
    
    final name = _recipientName.text.trim();
    final phone = _recipientPhone.text.trim();
    return 'الاسم: $name\nالهاتف: $phone\nالعنوان: $address';
  }

  InputDecoration _addressFieldDecoration(String label, {String? hint}) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      filled: true,
      fillColor: const Color(0xFFF7F8FA),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: AppColors.navy.withValues(alpha: 0.08)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.teal, width: 1.5),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final viewInsets = MediaQuery.viewInsetsOf(context);

    return Directionality(
      textDirection: AppLocalizations.of(context).isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Padding(
        padding: EdgeInsets.only(bottom: viewInsets.bottom),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Center(
                child: Container(
                  width: 44,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.black26,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'تفاصيل التوصيل والمستلم',
                style: theme.textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.w800, fontFamily: 'Cairo'),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _recipientName,
                decoration: _addressFieldDecoration('اسم المستلم الكامل *', hint: 'أحمد محمد'),
                textInputAction: TextInputAction.next,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _recipientPhone,
                decoration: _addressFieldDecoration('رقم هاتف التواصل *', hint: '0791234567'),
                keyboardType: TextInputType.phone,
                textInputAction: TextInputAction.next,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _city,
                decoration: _addressFieldDecoration('المدينة *', hint: 'عمّان'),
                textInputAction: TextInputAction.next,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _area,
                decoration: _addressFieldDecoration('المنطقة / الحي *', hint: 'الصويفية'),
                textInputAction: TextInputAction.next,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _street,
                decoration: _addressFieldDecoration('الشارع'),
                textInputAction: TextInputAction.next,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _building,
                decoration: _addressFieldDecoration('رقم المبنى / الطابق / الشقة'),
                textInputAction: TextInputAction.next,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _notes,
                decoration: _addressFieldDecoration(
                  'ملاحظات للسائق (اختياري)',
                  hint: 'بجانب صيدلية العالم الجديد',
                ),
                maxLines: 2,
              ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: () {
                  final name = _recipientName.text.trim();
                  final phone = _recipientPhone.text.trim();
                  final city = _city.text.trim();
                  final area = _area.text.trim();

                  if (name.isEmpty) {
                    PremiumSnackBar.show(context, message: 'يرجى إدخال اسم المستلم', type: SnackBarType.error);
                    return;
                  }
                  if (phone.length < 9) {
                    PremiumSnackBar.show(context, message: 'يرجى إدخال رقم هاتف صحيح (9 أرقام على الأقل)', type: SnackBarType.error);
                    return;
                  }
                  if (city.isEmpty) {
                    PremiumSnackBar.show(context, message: 'يرجى تحديد المدينة', type: SnackBarType.error);
                    return;
                  }
                  if (area.isEmpty) {
                    PremiumSnackBar.show(context, message: 'يرجى تحديد المنطقة / الحي', type: SnackBarType.error);
                    return;
                  }

                  Navigator.pop(context, _compose());
                },
                child: const Text('حفظ العنوان والمستلم', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class SlideToPay extends StatefulWidget {
  final VoidCallback onSlideComplete;
  final bool isSubmitting;

  const SlideToPay({
    super.key,
    required this.onSlideComplete,
    required this.isSubmitting,
  });

  @override
  State<SlideToPay> createState() => _SlideToPayState();
}

class _SlideToPayState extends State<SlideToPay> {
  double _value = 0.0;
  bool _completed = false;

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;

    return Container(
      height: 52,
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: Colors.white10),
      ),
      child: Stack(
        children: [
          // Background Hint Text
          Center(
            child: Opacity(
              opacity: (1.0 - _value).clamp(0.2, 1.0),
              child: const Text(
                'اسحب للتأكيد والشراء 💳 ➔',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontFamily: 'Cairo',
                  fontSize: 12.5,
                ),
              ),
            ),
          ),

          // Sliding Handle
          Positioned(
            left: _value * (w - 48 - 48), // Calculate max offset dynamically
            top: 2,
            bottom: 2,
            child: GestureDetector(
              onHorizontalDragUpdate: widget.isSubmitting || _completed
                  ? null
                  : (details) {
                      setState(() {
                        final maxDrag = w - 48 - 48;
                        _value = (_value + details.delta.dx / maxDrag).clamp(0.0, 1.0);
                      });
                    },
              onHorizontalDragEnd: widget.isSubmitting || _completed
                  ? null
                  : (details) {
                      if (_value > 0.82) {
                        HapticFeedback.heavyImpact();
                        setState(() {
                          _value = 1.0;
                          _completed = true;
                        });
                        widget.onSlideComplete();
                      } else {
                        HapticFeedback.lightImpact();
                        setState(() {
                          _value = 0.0;
                        });
                      }
                    },
              child: Container(
                width: 48,
                height: 48,
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [AppColors.teal, AppColors.purple],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(color: Colors.black26, blurRadius: 4),
                  ],
                ),
                child: const Icon(
                  Icons.arrow_forward_rounded,
                  color: Colors.white,
                  size: 20,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
