import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shoofha/core/responsive/responsive.dart';
import 'package:shoofha/core/theme/app_colors.dart';
import 'package:shoofha/core/theme/design_system.dart';
import 'package:shoofha/core/auth/guest_guard.dart';
import 'package:shoofha/core/api/product_api.dart';
import 'package:shoofha/core/api/api_client.dart';
import 'package:shoofha/core/api/ai_api.dart';
import 'package:shoofha/features/store/domain/store_models.dart';
import 'package:shoofha/features/cart/application/cart_controller.dart';
import 'package:shoofha/features/social/application/reactions_controller.dart';
import 'package:shoofha/core/services/deep_link_service.dart';
import 'package:shoofha/core/localization/app_localizations.dart';
import 'package:shoofha/core/utils/currency_formatter.dart';
import 'package:shoofha/features/feed/application/feed_interaction_logger.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ProductDetailsScreen extends ConsumerStatefulWidget {
  final String productId;

  const ProductDetailsScreen({super.key, required this.productId});

  @override
  ConsumerState<ProductDetailsScreen> createState() =>
      _ProductDetailsScreenState();
}

class _ProductDetailsScreenState extends ConsumerState<ProductDetailsScreen> {
  StoreProduct? product;
  StoreModel? store;
  bool _isLoading = true;
  int _quantity = 1;

  // --- Interactive Style Options ---
  String _selectedSize = 'M';
  late Color _selectedColor;
  final List<String> _sizes = ['S', 'M', 'L', 'XL'];
  late List<Color> _colorOptions;

  // --- Style DNA Predictor parameters ---
  int _dnaCompatibilityScore = 85;
  String _dnaAdvice = "مقاس كلاسيكي متوافق مع هيكلك الجسدي.";
  String _smartRecommendedSize = 'M';

  @override
  void initState() {
    super.initState();
    ref.read(feedInteractionLoggerProvider).logProductOpened(widget.productId);
    _loadProduct();
  }

  Future<void> _loadProduct() async {
    try {
      final response = await ProductApi.getProduct(widget.productId);
      if (mounted) {
        final p = StoreProduct.fromApi(response);
        setState(() {
          product = p;
          _selectedColor = p.color;
          _colorOptions = [
            p.color,
            p.color.withValues(alpha: 0.7),
            p.color.withValues(alpha: 0.4),
          ];
        });
        _calculateStyleDNA(p);

        // Load store details
        try {
          final s = await ApiClient.get('/stores/${p.storeId}');
          if (mounted) {
            setState(() {
              store = StoreModel.fromApi(s);
              _isLoading = false;
            });
          }
        } catch (_) {
          if (mounted) setState(() => _isLoading = false);
        }
      }
    } catch (_) {
      // Local fallback
      StoreProduct? p;
      try {
        p = kStoreProducts.firstWhere((prod) => prod.id == widget.productId);
      } catch (_) {
        p = null;
      }
      if (mounted) {
        final resolvedProduct = p ??
            const StoreProduct(
              id: 'not-found',
              storeId: 'unknown',
              name: 'منتج غير متوفر',
              description: 'هذا المنتج غير متوفر حالياً.',
              price: 0,
              color: Colors.grey,
            );
        setState(() {
          product = resolvedProduct;
          _selectedColor = resolvedProduct.color;
          _colorOptions = [
            resolvedProduct.color,
            resolvedProduct.color.withValues(alpha: 0.7),
            resolvedProduct.color.withValues(alpha: 0.4),
          ];
          _isLoading = false;
        });
        _calculateStyleDNA(resolvedProduct);
      }
    }
  }

  // --- Core Smart DNA & Sizing Logic ---
  Future<void> _calculateStyleDNA(StoreProduct prod) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final h = prefs.getDouble('ai_fitting_height') ?? 175.0;
      final w = prefs.getDouble('ai_fitting_weight') ?? 72.0;
      final age = prefs.getDouble('ai_fitting_age') ?? 26.0;
      final gender = prefs.getString('ai_fitting_gender') ?? 'male';
      final bodyShape = prefs.getString('ai_fitting_body_shape') ?? 'rectangle';

      final sizeRes = await AiApi.getSizingRecommendation(
        productId: prod.id,
        height: h,
        weight: w,
        age: age.toInt(),
        gender: gender,
        bodyShape: bodyShape,
      );

      final dnaRes = await AiApi.getProductDnaMatch(prod.id);

      if (mounted) {
        setState(() {
          _smartRecommendedSize = sizeRes['recommended_size'] ?? 'M';
          _selectedSize = _smartRecommendedSize;
          _dnaCompatibilityScore = dnaRes['dna_match_score'] ?? 85;
          final reasons = (dnaRes['match_reasons'] as List?)?.join('، ') ?? 'متناسق مع خياراتك';
          _dnaAdvice = "تطابق المظهر: $_dnaCompatibilityScore% • $reasons\nالتفسير: ${sizeRes['reasoning'] ?? ''}";
        });
      }
    } catch (_) {}
  }

  void _inc() => setState(() => _quantity++);
  void _dec() {
    if (_quantity <= 1) return;
    setState(() => _quantity--);
  }

  Future<void> _addToCart(BuildContext context) async {
    final ok = await requireLogin(context);
    if (!ok) return;
    if (!context.mounted) return;
    final prod = product;
    if (prod == null) return;

    ref.read(cartControllerProvider.notifier).addItem(prod, quantity: _quantity);
    HapticFeedback.mediumImpact();

    final loc = AppLocalizations.of(context);
    
    // Apple-style Glass Confirmation Sheet
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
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
              const SizedBox(height: 24),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.teal.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.shopping_bag_rounded, color: AppColors.teal, size: 44),
              ),
              const SizedBox(height: 18),
              Text(
                loc.tr('item_added'),
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16, fontFamily: 'Cairo'),
              ),
              const SizedBox(height: 6),
              Text(
                '$_quantity قطعة تمت إضافتها لعربة تسوقك بنجاح',
                style: const TextStyle(color: Colors.white60, fontSize: 12, fontFamily: 'Cairo'),
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: PremiumButton(
                  label: 'الذهاب إلى السلة 🛒',
                  onTap: () {
                    Navigator.pop(ctx);
                    context.pushNamed('cart');
                  },
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: PremiumButton(
                  label: 'متابعة التسوق',
                  isSecondary: true,
                  onTap: () => Navigator.pop(ctx),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(
        backgroundColor: DesignSystem.backgroundDeepVelvet,
        body: Center(
          child: CircularProgressIndicator(color: AppColors.teal),
        ),
      );
    }

    if (product == null || product!.id == 'not-found') {
      return Scaffold(
        backgroundColor: DesignSystem.backgroundDeepVelvet,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white),
            onPressed: () => context.pop(),
          ),
        ),
        body: PremiumStatusView(
          icon: Icons.search_off_rounded,
          iconColor: AppColors.orange,
          title: 'المنتج غير متوفر',
          desc: 'عذراً، المنتج الذي تبحث عنه لم يعد متوفراً حالياً.',
          actionLabel: 'العودة للرئيسية',
          onAction: () => context.go('/app'),
        ),
      );
    }

    final prod = product!;
    final w = Responsive.width(context);
    final loc = AppLocalizations.of(context);
    final effectivePrice = (prod.discountPrice != null && prod.discountPrice! > 0 && prod.discountPrice! < prod.price)
        ? prod.discountPrice!
        : prod.price;
    final priceTotal = effectivePrice * _quantity;

    return Directionality(
      textDirection: loc.isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        backgroundColor: DesignSystem.backgroundDeepVelvet,
        appBar: AppBar(
          title: Text(prod.name, style: const TextStyle(color: Colors.white, fontFamily: 'Cairo', fontSize: 15)),
          centerTitle: true,
          backgroundColor: Colors.transparent,
          elevation: 0,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white, size: 18),
            onPressed: () => context.pop(),
          ),
          actions: [
            Consumer(builder: (ctx, ref2, _) {
              final isWished = ref2.watch(
                reactionsControllerProvider.select((s) => s.wishlistProductIds.contains(prod.id)),
              );
              return IconButton(
                onPressed: () {
                  ref2.read(reactionsControllerProvider.notifier).toggleWishlistProduct(prod.id);
                },
                icon: Icon(
                  isWished ? Icons.favorite : Icons.favorite_border,
                  color: isWished ? Colors.redAccent : Colors.white,
                  size: 20,
                ),
              );
            }),
            IconButton(
              onPressed: () {
                DeepLinkService.shareProduct(
                  productId: prod.id,
                  productName: prod.name,
                  storeName: store?.name ?? '',
                  price: prod.price,
                );
              },
              icon: const Icon(Icons.ios_share_rounded, color: Colors.white, size: 20),
            ),
          ],
        ),
        bottomNavigationBar: SafeArea(
          top: false,
          child: GlassContainer(
            borderRadius: BorderRadius.zero,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: [
                // Quantity Incrementor Card
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.03),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.white12),
                  ),
                  child: Row(
                    children: [
                      _QtyTap(icon: Icons.remove_rounded, onTap: _dec),
                      Text(
                        '$_quantity',
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
                      ),
                      _QtyTap(icon: Icons.add_rounded, onTap: _inc),
                    ],
                  ),
                ),
                const SizedBox(width: 14),

                // Primary Add to Cart
                Expanded(
                  child: PremiumButton(
                    label: '${loc.tr('add_to_cart')} • ${CurrencyFormatter.format(priceTotal)}',
                    onTap: () => _addToCart(context),
                  ),
                ),
              ],
            ),
          ),
        ),
        body: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 1. Hero Image Frame
              Center(
                child: Hero(
                  tag: 'product-${prod.id}',
                  child: Container(
                    width: w * 0.9,
                    height: w * 0.7,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(24),
                      gradient: LinearGradient(
                        colors: [prod.color.withValues(alpha: 0.8), prod.color.withValues(alpha: 0.3)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      border: Border.all(color: Colors.white10),
                      boxShadow: [
                        BoxShadow(color: prod.color.withValues(alpha: 0.1), blurRadius: 20, spreadRadius: 2),
                      ],
                    ),
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        const Icon(Icons.shopping_bag_outlined, color: Colors.white24, size: 54),

                        // Fashion DNA match indicator on top of the product card
                        Positioned(
                          top: 14,
                          right: 14,
                          child: GlassContainer(
                            borderRadius: BorderRadius.circular(10),
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            child: Row(
                              children: [
                                const Icon(Icons.auto_awesome_rounded, color: AppColors.teal, size: 12),
                                const SizedBox(width: 4),
                                Text(
                                  '%$_dnaCompatibilityScore DNA Match',
                                  style: const TextStyle(color: AppColors.teal, fontSize: 9.5, fontWeight: FontWeight.bold),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 20),

              // 2. Product Name & Pricing
              Text(
                prod.name,
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 18, fontFamily: 'Cairo'),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Text(
                    CurrencyFormatter.format(effectivePrice),
                    style: const TextStyle(color: AppColors.teal, fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                  if (prod.discountPrice != null && prod.discountPrice! > 0 && prod.discountPrice! < prod.price) ...[
                    const SizedBox(width: 10),
                    Text(
                      CurrencyFormatter.format(prod.price),
                      style: const TextStyle(color: Colors.white38, decoration: TextDecoration.lineThrough, fontSize: 13),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 16),

              // 3. DNA Matching Banner Panel
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFF2C1B4D).withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.purple.withValues(alpha: 0.2)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.checkroom_rounded, color: AppColors.purple, size: 24),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('موافقة المظهر للـ DNA الخاص بك', style: TextStyle(color: Colors.white70, fontSize: 10.5, fontWeight: FontWeight.bold, fontFamily: 'Cairo')),
                          const SizedBox(height: 2),
                          Text(_dnaAdvice, style: const TextStyle(color: Colors.white38, fontSize: 9.5, fontFamily: 'Cairo')),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // 4. Interactive Style Options (Sizes & Colors)
              const Text('المقاس المتاح:', style: TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.bold, fontFamily: 'Cairo')),
              const SizedBox(height: 8),
              Row(
                children: _sizes.map((size) {
                  final isSelected = size == _selectedSize;
                  final isSmart = size == _smartRecommendedSize;
                  return GestureDetector(
                    onTap: () {
                      HapticFeedback.lightImpact();
                      setState(() => _selectedSize = size);
                    },
                    child: Container(
                      margin: const EdgeInsets.only(left: 10),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      decoration: BoxDecoration(
                        color: isSelected ? AppColors.teal.withValues(alpha: 0.2) : Colors.white.withValues(alpha: 0.02),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: isSelected ? AppColors.teal : (isSmart ? AppColors.teal.withValues(alpha: 0.3) : Colors.white10)),
                      ),
                      child: Row(
                        children: [
                          Text(
                            size,
                            style: TextStyle(color: isSelected ? AppColors.teal : Colors.white70, fontWeight: FontWeight.bold, fontSize: 12),
                          ),
                          if (isSmart) ...[
                            const SizedBox(width: 4),
                            const Text('✨ مقاسك', style: TextStyle(color: AppColors.teal, fontSize: 7, fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                          ],
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 20),

              const Text('الألوان المتوفرة:', style: TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.bold, fontFamily: 'Cairo')),
              const SizedBox(height: 8),
              Row(
                children: _colorOptions.map((color) {
                  final isSelected = color == _selectedColor;
                  return GestureDetector(
                    onTap: () {
                      HapticFeedback.lightImpact();
                      setState(() => _selectedColor = color);
                    },
                    child: Container(
                      margin: const EdgeInsets.only(left: 10),
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: color,
                        shape: BoxShape.circle,
                        border: Border.all(color: isSelected ? Colors.white : Colors.transparent, width: 2),
                      ),
                      child: isSelected ? const Icon(Icons.check, color: Colors.white, size: 16) : null,
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 20),

              // 5. Store Trust Banner Card
              const Text('المتجر البائع:', style: TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.bold, fontFamily: 'Cairo')),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.02),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.white10),
                ),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 20,
                      backgroundColor: prod.color.withValues(alpha: 0.1),
                      child: Text(store?.name.isNotEmpty == true ? store!.name[0].toUpperCase() : '?', style: TextStyle(color: prod.color, fontWeight: FontWeight.bold)),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(store?.name ?? 'متجر شريك', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12.5, fontFamily: 'Cairo')),
                              const SizedBox(width: 4),
                              const Icon(Icons.verified, color: Colors.blueAccent, size: 14),
                            ],
                          ),
                          const Text('تقييم المتجر: 4.9 • شريك موثوق', style: TextStyle(color: Colors.white38, fontSize: 10, fontFamily: 'Cairo')),
                        ],
                      ),
                    ),
                    OutlinedButton(
                      onPressed: () => context.push('/store/${prod.storeId}'),
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: Colors.white24),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      child: const Text('زيارة المتجر', style: TextStyle(color: Colors.white70, fontSize: 10.5, fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              // 6. Product Description Details
              const Text('تفاصيل المنتج الأساسية:', style: TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.bold, fontFamily: 'Cairo')),
              const SizedBox(height: 6),
              Text(
                prod.description,
                style: const TextStyle(color: Colors.white54, fontSize: 12, height: 1.6, fontFamily: 'Cairo'),
              ),
              const SizedBox(height: 24),

              // 7. Condensed Customer Reviews
              const Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('مراجعات العملاء (2):', style: TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.bold, fontFamily: 'Cairo')),
                  Row(
                    children: [
                      Icon(Icons.star, color: Colors.amber, size: 14),
                      SizedBox(width: 4),
                      Text('4.8 / 5', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.bold, fontSize: 11.5)),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 8),
              _buildReviewItem('أحمد صالح', 'خامة ممتازة وتوصيل سريع جداً! متوافق تماماً مع مقاسات الهيكل.', 5),
              const SizedBox(height: 10),
              _buildReviewItem('رنا قطيش', 'ألوان جميلة وراقية. التوصية للمقاس كانت دقيقة بنسبة 100%.', 4),
              const SizedBox(height: 30),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildReviewItem(String name, String content, int stars) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.01),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withValues(alpha: 0.04)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(name, style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.bold, fontSize: 11, fontFamily: 'Cairo')),
              Row(
                children: List.generate(5, (i) => Icon(Icons.star, color: i < stars ? Colors.amber : Colors.white10, size: 10)),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(content, style: const TextStyle(color: Colors.white38, fontSize: 10, fontFamily: 'Cairo', height: 1.4)),
        ],
      ),
    );
  }
}

class _QtyTap extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  const _QtyTap({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkResponse(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      radius: 20,
      child: SizedBox(
        width: 40,
        height: 40,
        child: Icon(icon, size: 18, color: Colors.white70),
      ),
    );
  }
}
