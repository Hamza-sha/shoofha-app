import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shoofha/core/theme/app_colors.dart';
import 'package:shoofha/core/theme/design_system.dart';
import 'package:shoofha/core/localization/app_localizations.dart';
import 'package:shoofha/core/widgets/premium_snackbar.dart';
import 'package:shoofha/features/cart/application/cart_controller.dart';
import 'package:shoofha/features/main_shell/presentation/main_shell.dart';
import 'package:shoofha/core/auth/guest_guard.dart';
import 'package:shoofha/core/api/upload_api.dart';
import 'package:shoofha/core/utils/currency_formatter.dart';
import 'package:shoofha/features/store/domain/store_models.dart';

class CartScreen extends ConsumerStatefulWidget {
  const CartScreen({super.key});

  @override
  ConsumerState<CartScreen> createState() => _CartScreenState();
}

class _CartScreenState extends ConsumerState<CartScreen>
    with TickerProviderStateMixin {
  late final AnimationController _bodyController;
  late final Animation<double> _bodyOpacity;
  late final Animation<Offset> _bodySlide;

  // --- Coupon State ---
  final TextEditingController _couponCtrl = TextEditingController();
  double _couponDiscount = 0.0;

  @override
  void initState() {
    super.initState();

    _bodyController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _bodyOpacity = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _bodyController, curve: Curves.easeOut),
    );
    _bodySlide = Tween<Offset>(begin: const Offset(0, 0.04), end: Offset.zero).animate(
      CurvedAnimation(parent: _bodyController, curve: Curves.easeOutCubic),
    );

    Future<void>.delayed(const Duration(milliseconds: 100), () {
      if (mounted) _bodyController.forward();
    });
  }

  @override
  void dispose() {
    _bodyController.dispose();
    _couponCtrl.dispose();
    super.dispose();
  }

  void _applyCoupon() {
    final code = _couponCtrl.text.trim().toUpperCase();
    if (code == 'SHOOFHA20' || code == 'SAVE20') {
      HapticFeedback.mediumImpact();
      setState(() {
        _couponDiscount = 0.20; // 20% discount
      });
      PremiumSnackBar.show(context, message: 'تم تطبيق الكود خصم 20% 🎉', type: SnackBarType.success);
    } else if (code.isEmpty) {
      // Clean
    } else {
      HapticFeedback.heavyImpact();
      PremiumSnackBar.show(context, message: 'كود الخصم غير صحيح ❌', type: SnackBarType.error);
    }
  }

  // --- Group Cart Sheet ---
  void _openGroupCartSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        return _GroupCartBottomSheet();
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final cartState = ref.watch(cartControllerProvider);
    final loc = AppLocalizations.of(context);

    final isEmpty = cartState.items.isEmpty;

    // Dynamic calculations
    final subtotal = cartState.total;
    final discountAmount = subtotal * _couponDiscount;
    final deliveryFee = subtotal > 50.0 ? 0.0 : 3.0; // Free delivery above 50
    final grandTotal = subtotal - discountAmount + deliveryFee;

    return Directionality(
      textDirection: loc.isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        backgroundColor: DesignSystem.backgroundDeepVelvet,
        appBar: AppBar(
          title: Text(loc.tr('cart'), style: const TextStyle(color: Colors.white, fontFamily: 'Cairo', fontSize: 16)),
          centerTitle: true,
          backgroundColor: Colors.transparent,
          elevation: 0,
          actions: [
            if (!isEmpty)
              IconButton(
                icon: const Icon(Icons.people_alt_outlined, color: Colors.white),
                onPressed: _openGroupCartSheet,
                tooltip: 'السلة الجماعية',
              ),
          ],
        ),
        bottomNavigationBar: isEmpty
            ? null
            : SafeArea(
                top: false,
                child: GlassContainer(
                  borderRadius: BorderRadius.zero,
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                  child: Row(
                    children: [
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('الإجمالي النهائي', style: TextStyle(color: Colors.white38, fontSize: 10, fontFamily: 'Cairo')),
                          Text(
                            CurrencyFormatter.format(grandTotal),
                            style: const TextStyle(color: AppColors.teal, fontWeight: FontWeight.bold, fontSize: 16),
                          ),
                        ],
                      ),
                      const Spacer(),
                      PremiumButton(
                        label: 'إتمام الطلب ➔',
                        onTap: () async {
                          final ok = await requireLogin(context);
                          if (ok && context.mounted) {
                            context.pushNamed('checkout');
                          }
                        },
                      ),
                    ],
                  ),
                ),
              ),
        body: isEmpty
            ? PremiumStatusView(
                icon: Icons.shopping_cart_outlined,
                iconColor: AppColors.teal,
                title: 'سلتك فارغة',
                desc: 'لم تقم بإضافة أي منتجات لعربة التسوق حتى الآن.',
                actionLabel: 'تصفح المتاجر الآن',
                onAction: () => MainShellTabs.goExplore(),
              )
            : SlideTransition(
                position: _bodySlide,
                child: FadeTransition(
                  opacity: _bodyOpacity,
                  child: ListView(
                    // Bottom padding 120 prevents floating bar overlaps
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 120),
                    children: [
                      // Items List
                      ...cartState.items.map((item) => Container(
                            margin: const EdgeInsets.only(bottom: 12),
                            child: _CartItemCard(item: item),
                          )),
                      const SizedBox(height: 14),

                      // Delivery Estimate Alert
                      GlassContainer(
                        padding: const EdgeInsets.all(12),
                        borderRadius: BorderRadius.circular(14),
                        child: Row(
                          children: [
                            const Icon(Icons.flash_on_rounded, color: AppColors.orange, size: 20),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text('التوصيل السريع للمنزل 🚀', style: TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.bold, fontFamily: 'Cairo')),
                                  Text(
                                    subtotal > 50.0 ? 'طلبك مؤهل للشحن المجاني! التوصيل المتوقع خلال 30-45 دقيقة.' : 'التوصيل المتوقع خلال 30-45 دقيقة • رسوم شحن ثابتة 3.0 د.أ.',
                                    style: const TextStyle(color: Colors.white38, fontSize: 10, fontFamily: 'Cairo'),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),

                      // Coupons Section
                      GlassContainer(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        borderRadius: BorderRadius.circular(16),
                        child: Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _couponCtrl,
                                style: const TextStyle(color: Colors.white, fontSize: 12, fontFamily: 'Cairo'),
                                decoration: const InputDecoration(
                                  hintText: 'أدخل كود الخصم (مثال: SAVE20)',
                                  hintStyle: TextStyle(color: Colors.white30, fontSize: 11),
                                  border: InputBorder.none,
                                  enabledBorder: InputBorder.none,
                                  focusedBorder: InputBorder.none,
                                  contentPadding: EdgeInsets.zero,
                                ),
                              ),
                            ),
                            TextButton(
                              onPressed: _applyCoupon,
                              style: TextButton.styleFrom(foregroundColor: AppColors.teal),
                              child: const Text('تطبيق', style: TextStyle(fontWeight: FontWeight.bold, fontFamily: 'Cairo', fontSize: 12)),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),

                      // Pricing Summary Sheet
                      GlassContainer(
                        padding: const EdgeInsets.all(16),
                        borderRadius: BorderRadius.circular(20),
                        child: Column(
                          children: [
                            _buildSummaryRow('المجموع الفرعي:', CurrencyFormatter.format(subtotal)),
                            if (_couponDiscount > 0) ...[
                              const SizedBox(height: 8),
                              _buildSummaryRow('خصم الكوبون:', '- ${CurrencyFormatter.format(discountAmount)}', highlight: true),
                            ],
                            const SizedBox(height: 8),
                            _buildSummaryRow('رسوم الشحن والتوصيل:', deliveryFee > 0 ? CurrencyFormatter.format(deliveryFee) : 'شحن مجاني'),
                            const Divider(color: Colors.white12, height: 24),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text('المجموع الإجمالي:', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13.5, fontFamily: 'Cairo')),
                                Text(
                                  CurrencyFormatter.format(grandTotal),
                                  style: const TextStyle(color: AppColors.teal, fontWeight: FontWeight.bold, fontSize: 15),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
      ),
    );
  }

  Widget _buildSummaryRow(String label, String val, {bool highlight = false}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: const TextStyle(color: Colors.white60, fontSize: 11.5, fontFamily: 'Cairo')),
        Text(
          val,
          style: TextStyle(
            color: highlight ? Colors.redAccent : Colors.white70,
            fontWeight: highlight ? FontWeight.bold : FontWeight.normal,
            fontSize: 11.5,
          ),
        ),
      ],
    );
  }
}

class _CartItemCard extends ConsumerWidget {
  final CartItem item;
  const _CartItemCard({required this.item});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final product = item.product;
    final hasImg = product.imageUrl != null && product.imageUrl!.isNotEmpty;
    final cartNotifier = ref.read(cartControllerProvider.notifier);

    return GlassContainer(
      padding: const EdgeInsets.all(12),
      borderRadius: BorderRadius.circular(18),
      child: Row(
        children: [
          // Cached Image with placeholder fallback
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              width: 65,
              height: 65,
              child: hasImg
                  ? Image.network(
                      UploadApi.fullUrl(product.imageUrl!),
                      fit: BoxFit.cover,
                      errorBuilder: (context, error, stackTrace) => _imagePlaceholder(product),
                    )
                  : _imagePlaceholder(product),
            ),
          ),
          const SizedBox(width: 14),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        product.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12.5, fontFamily: 'Cairo'),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.delete_outline_rounded, color: Colors.white38, size: 18),
                      onPressed: () {
                        final p = item.product;
                        final q = item.quantity;
                        cartNotifier.removeItem(p.id);
                        PremiumSnackBar.show(
                          context,
                          message: 'تم حذف ${p.name}',
                          actionLabel: 'تراجع',
                          onActionPressed: () {
                            cartNotifier.addItem(p, quantity: q);
                          },
                          type: SnackBarType.info,
                        );
                      },
                    ),
                  ],
                ),
                Text(
                  CurrencyFormatter.format(product.price),
                  style: const TextStyle(color: Colors.white38, fontSize: 10.5),
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    // Premium stepper
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.02),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Colors.white10),
                      ),
                      child: Row(
                        children: [
                          _StepperTap(
                            icon: Icons.remove,
                            onTap: item.quantity > 1
                                ? () => cartNotifier.updateQuantity(product.id, item.quantity - 1)
                                : null,
                          ),
                          Text(
                            '${item.quantity}',
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12),
                          ),
                          _StepperTap(
                            icon: Icons.add,
                            onTap: () => cartNotifier.updateQuantity(product.id, item.quantity + 1),
                          ),
                        ],
                      ),
                    ),

                    Text(
                      CurrencyFormatter.format(item.totalPrice),
                      style: const TextStyle(color: AppColors.teal, fontWeight: FontWeight.bold, fontSize: 12.5),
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

  Widget _imagePlaceholder(StoreProduct prod) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [prod.color.withValues(alpha: 0.4), prod.color.withValues(alpha: 0.1)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Center(
        child: Icon(Icons.shopping_bag_outlined, color: prod.color, size: 20),
      ),
    );
  }
}

class _StepperTap extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;
  const _StepperTap({required this.icon, this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkResponse(
      onTap: onTap != null
          ? () {
              HapticFeedback.selectionClick();
              onTap!();
            }
          : null,
      radius: 16,
      child: SizedBox(
        width: 32,
        height: 32,
        child: Icon(
          icon,
          size: 14,
          color: onTap != null ? Colors.white70 : Colors.white10,
        ),
      ),
    );
  }
}

// Curated Group Cart bottom sheet
class _GroupCartBottomSheet extends ConsumerStatefulWidget {
  @override
  ConsumerState<_GroupCartBottomSheet> createState() => _GroupCartBottomSheetState();
}

class _GroupCartBottomSheetState extends ConsumerState<_GroupCartBottomSheet> {
  bool _audioConnected = false;
  final List<String> _friends = ['سارة', 'أحمد', 'رانية'];
  final List<bool> _invited = [true, true, false];

  @override
  Widget build(BuildContext context) {
    final cartState = ref.watch(cartControllerProvider);

    return GlassContainer(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 26),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.white24,
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
          const SizedBox(height: 20),
          const Row(
            children: [
              Icon(Icons.people_alt_rounded, color: AppColors.teal, size: 24),
              SizedBox(width: 12),
              Text('السلة المشتركة للأصدقاء 👥', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14, fontFamily: 'Cairo')),
            ],
          ),
          const SizedBox(height: 14),
          const Text(
            'قم بدعوة أصدقائك لتصفح المنتجات وإضافتها معك في السلة المشتركة في نفس الوقت والمحادثة صوتياً.',
            style: TextStyle(color: Colors.white38, fontSize: 11, fontFamily: 'Cairo', height: 1.5),
          ),
          const SizedBox(height: 20),

          // Invite Chips
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: List.generate(_friends.length, (i) {
              final name = _friends[i];
              final isInv = _invited[i];
              return ChoiceChip(
                label: Text(name, style: const TextStyle(fontFamily: 'Cairo', fontSize: 12)),
                selected: isInv,
                selectedColor: AppColors.teal.withValues(alpha: 0.15),
                labelStyle: TextStyle(
                  color: isInv ? AppColors.teal : Colors.white60,
                  fontWeight: isInv ? FontWeight.bold : FontWeight.normal,
                ),
                onSelected: (selected) {
                  HapticFeedback.lightImpact();
                  setState(() => _invited[i] = selected);
                },
              );
            }),
          ),
          const SizedBox(height: 24),

          // Split Bill Info Box
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.02),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.white10),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('تقاسم الفاتورة بالتساوي (3 أشخاص):', style: TextStyle(color: Colors.white70, fontSize: 11.5, fontFamily: 'Cairo')),
                Text(
                  CurrencyFormatter.format(cartState.total / 3),
                  style: const TextStyle(color: AppColors.orange, fontWeight: FontWeight.bold, fontSize: 13.5),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // Voice Watch party room
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(
              _audioConnected ? Icons.volume_up_rounded : Icons.volume_off_rounded,
              color: _audioConnected ? AppColors.orange : Colors.white38,
            ),
            title: const Text('الغرفة الصوتية للتسوق المشترك', style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold, fontFamily: 'Cairo')),
            subtitle: const Text('تحدث صوتياً مع الأصدقاء لتنسيق الطلبات والمظاهر حياً.', style: TextStyle(color: Colors.white38, fontSize: 10, fontFamily: 'Cairo')),
            trailing: TextButton(
              onPressed: () {
                HapticFeedback.mediumImpact();
                setState(() => _audioConnected = !_audioConnected);
              },
              child: Text(
                _audioConnected ? 'مغادرة ❌' : 'انضمام 🎙️',
                style: TextStyle(color: _audioConnected ? Colors.redAccent : AppColors.teal, fontWeight: FontWeight.bold, fontFamily: 'Cairo'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
