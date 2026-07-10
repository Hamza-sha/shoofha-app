import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:shoofha/app/theme/app_theme.dart';
import 'package:shoofha/core/api/product_api.dart';
import 'package:shoofha/core/localization/app_localizations.dart';

enum OffersFilter { all, fashion, food, tech, beauty }

class TopOffersScreen extends StatefulWidget {
  const TopOffersScreen({super.key});

  @override
  State<TopOffersScreen> createState() => _TopOffersScreenState();
}

class _TopOffersScreenState extends State<TopOffersScreen>
    with TickerProviderStateMixin {
  OffersFilter _selected = OffersFilter.all;
  bool _isLoading = true;
  List<_OfferProduct> _products = [];

  late final AnimationController _headerController;
  late final Animation<double> _headerOpacity;
  late final Animation<Offset> _headerSlide;

  late final AnimationController _contentController;
  late final Animation<double> _contentOpacity;
  late final Animation<Offset> _contentSlide;

  @override
  void initState() {
    super.initState();

    _headerController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _headerOpacity = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _headerController, curve: Curves.easeOut),
    );
    _headerSlide =
        Tween<Offset>(begin: const Offset(-0.04, 0), end: Offset.zero).animate(
          CurvedAnimation(
            parent: _headerController,
            curve: Curves.easeOutCubic,
          ),
        );

    _contentController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _contentOpacity = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _contentController, curve: Curves.easeOut),
    );
    _contentSlide =
        Tween<Offset>(begin: const Offset(0, 0.04), end: Offset.zero).animate(
          CurvedAnimation(
            parent: _contentController,
            curve: Curves.easeOutCubic,
          ),
        );

    _startEntrance();
    _loadOffers();
  }

  Future<void> _loadOffers() async {
    try {
      final result = await ProductApi.listProducts(perPage: 50);
      final items = (result['products'] as List? ?? []);
      if (!mounted) return;
      setState(() {
        _products = items
            .map((p) => _OfferProduct.fromApi(p))
            .where((p) => p.hasDiscount)
            .toList();
        // Sort by discount percentage descending
        _products.sort((a, b) => b.discountPercent.compareTo(a.discountPercent));
        _isLoading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  List<_OfferProduct> get _filteredProducts {
    if (_selected == OffersFilter.all) return _products;
    final categoryKey = switch (_selected) {
      OffersFilter.fashion => 'fashion',
      OffersFilter.food => 'food',
      OffersFilter.tech => 'tech',
      OffersFilter.beauty => 'beauty',
      OffersFilter.all => '',
    };
    return _products.where((p) => p.category == categoryKey).toList();
  }

  Future<void> _startEntrance() async {
    await Future<void>.delayed(const Duration(milliseconds: 100));
    if (!mounted) return;
    _headerController.forward();
    await Future<void>.delayed(const Duration(milliseconds: 250));
    if (!mounted) return;
    _contentController.forward();
  }

  @override
  void dispose() {
    _headerController.dispose();
    _contentController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final shoofhaTheme = theme.extension<ShoofhaTheme>();
    final size = MediaQuery.sizeOf(context);
    final w = size.width;
    final h = size.height;
    final px = w * 0.05;

    final results = _filteredProducts;
    final bestDeal = results.isNotEmpty ? results.first : null;

    return Directionality(
      textDirection: AppLocalizations.of(context).isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        backgroundColor: cs.surface,
        body: SafeArea(
          child: Column(
            children: [
              // ====== الهيدر ======
              Padding(
                padding: EdgeInsets.fromLTRB(px, h * 0.02, px, 0),
                child: SlideTransition(
                  position: _headerSlide,
                  child: FadeTransition(
                    opacity: _headerOpacity,
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(
                                    Icons.local_fire_department_rounded,
                                    color: AppColors.orange,
                                    size: h * 0.028,
                                  ),
                                  SizedBox(width: w * 0.015),
                                  Text(
                                    'أقوى العروض',
                                    style: theme.textTheme.headlineSmall
                                        ?.copyWith(
                                          fontWeight: FontWeight.w900,
                                          letterSpacing: -0.3,
                                        ),
                                  ),
                                ],
                              ),
                              SizedBox(height: h * 0.005),
                              Text(
                                'خصومات وعروض حصرية من أفضل المتاجر',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: cs.onSurface.withValues(alpha: 0.5),
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (!_isLoading && _products.isNotEmpty)
                          Container(
                            padding: EdgeInsets.symmetric(
                              horizontal: w * 0.025,
                              vertical: h * 0.006,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.orange.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(h * 0.01),
                            ),
                            child: Text(
                              '${_products.length} عرض',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: AppColors.orange,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),

              SizedBox(height: h * 0.015),

              // ====== الفلاتر ======
              SizedBox(
                height: h * 0.042,
                child: FadeTransition(
                  opacity: _headerOpacity,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: EdgeInsets.symmetric(horizontal: px),
                    children: [
                      for (final f in [
                        (OffersFilter.all, 'الكل', Icons.grid_view_rounded),
                        (OffersFilter.fashion, 'أزياء', Icons.checkroom_outlined),
                        (OffersFilter.food, 'طعام', Icons.restaurant_menu),
                        (OffersFilter.tech, 'تقنية', Icons.devices_other),
                        (OffersFilter.beauty, 'جمال', Icons.brush_outlined),
                      ])
                        Padding(
                          padding: EdgeInsetsDirectional.only(end: w * 0.02),
                          child: _FilterChip(
                            label: f.$2,
                            icon: f.$3,
                            selected: _selected == f.$1,
                            onTap: () {
                              HapticFeedback.selectionClick();
                              setState(() => _selected = f.$1);
                            },
                          ),
                        ),
                    ],
                  ),
                ),
              ),

              SizedBox(height: h * 0.012),

              // ====== المحتوى ======
              Expanded(
                child: SlideTransition(
                  position: _contentSlide,
                  child: FadeTransition(
                    opacity: _contentOpacity,
                    child: _isLoading
                        ? Center(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                SizedBox(
                                  width: h * 0.04,
                                  height: h * 0.04,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.5,
                                    color: AppColors.teal,
                                  ),
                                ),
                                SizedBox(height: h * 0.015),
                                Text(
                                  'جاري تحميل العروض...',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: cs.onSurface.withValues(alpha: 0.4),
                                  ),
                                ),
                              ],
                            ),
                          )
                        : results.isEmpty
                            ? _EmptyOffers()
                            : RefreshIndicator(
                                onRefresh: _loadOffers,
                                color: AppColors.teal,
                                child: ListView(
                                  padding: EdgeInsets.fromLTRB(
                                    px,
                                    h * 0.005,
                                    px,
                                    h * 0.03,
                                  ),
                                  children: [
                                    // بانر الصندوق الغامض الذكي
                                    GestureDetector(
                                      onTap: () {
                                        HapticFeedback.mediumImpact();
                                        GoRouter.of(context).push('/explore/mystery-box');
                                      },
                                      child: Container(
                                        width: double.infinity,
                                        margin: EdgeInsets.only(bottom: h * 0.02),
                                        padding: const EdgeInsets.all(16),
                                        decoration: BoxDecoration(
                                          gradient: const LinearGradient(
                                            colors: [Color(0xFF8A2387), Color(0xFFE94057), Color(0xFFF27121)],
                                            begin: Alignment.topLeft,
                                            end: Alignment.bottomRight,
                                          ),
                                          borderRadius: BorderRadius.circular(16),
                                          boxShadow: [
                                            BoxShadow(
                                              color: const Color(0xFFE94057).withValues(alpha: 0.35),
                                              blurRadius: 12,
                                              offset: const Offset(0, 4),
                                            ),
                                          ],
                                        ),
                                        child: Row(
                                          children: [
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment: CrossAxisAlignment.start,
                                                children: [
                                                  Container(
                                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                                    decoration: BoxDecoration(
                                                      color: Colors.white24,
                                                      borderRadius: BorderRadius.circular(8),
                                                    ),
                                                    child: const Text(
                                                      'ميزة حصرية وجديدة 🔮',
                                                      style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold, fontFamily: 'Cairo'),
                                                    ),
                                                  ),
                                                  const SizedBox(height: 8),
                                                  const Text(
                                                    'الصندوق الغامض بالذكاء الاصطناعي',
                                                    style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w900, fontFamily: 'Cairo'),
                                                  ),
                                                  const SizedBox(height: 4),
                                                  Text(
                                                    'احصل على قطع عصرية مخصصة لمقاسك ولون بشرتك، مع فرصة الفوز بالصندوق الذهبي العملاق! 🎁🏆',
                                                    style: TextStyle(color: Colors.white.withValues(alpha: 0.87), fontSize: 10.5, fontFamily: 'Cairo', height: 1.4),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            const SizedBox(width: 12),
                                            Container(
                                              width: 50,
                                              height: 50,
                                              decoration: const BoxDecoration(
                                                color: Colors.white12,
                                                shape: BoxShape.circle,
                                              ),
                                              child: const Icon(Icons.inventory_2_rounded, color: Colors.white, size: 24),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),

                                    // البانر الرئيسي — أفضل عرض
                                    if (bestDeal != null) ...[
                                      _HeroDealCard(
                                        product: bestDeal,
                                        gradient:
                                            shoofhaTheme?.primaryButtonGradient ??
                                            const LinearGradient(
                                              colors: [
                                                AppColors.navy,
                                                AppColors.purple,
                                              ],
                                            ),
                                      ),
                                      SizedBox(height: h * 0.02),
                                    ],

                                    // عنوان القسم
                                    Row(
                                      children: [
                                        Icon(
                                          Icons.local_offer_rounded,
                                          size: h * 0.02,
                                          color: AppColors.teal,
                                        ),
                                        SizedBox(width: w * 0.015),
                                        Text(
                                          'جميع العروض',
                                          style: theme.textTheme.titleSmall
                                              ?.copyWith(
                                                fontWeight: FontWeight.w800,
                                              ),
                                        ),
                                        const Spacer(),
                                        Text(
                                          '${results.length} عرض',
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                                color: cs.onSurface
                                                    .withValues(alpha: 0.4),
                                              ),
                                        ),
                                      ],
                                    ),
                                    SizedBox(height: h * 0.012),

                                    // شبكة العروض
                                    GridView.builder(
                                      shrinkWrap: true,
                                      physics:
                                          const NeverScrollableScrollPhysics(),
                                      gridDelegate:
                                          SliverGridDelegateWithFixedCrossAxisCount(
                                        crossAxisCount: w >= 900 ? 3 : 2,
                                        crossAxisSpacing: w * 0.03,
                                        mainAxisSpacing: h * 0.012,
                                        childAspectRatio: 0.72,
                                      ),
                                      itemCount: results.length,
                                      itemBuilder: (_, i) =>
                                          _OfferProductCard(product: results[i]),
                                    ),
                                  ],
                                ),
                              ),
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

// ================================================================
//  DATA MODEL
// ================================================================

class _OfferProduct {
  final String id;
  final String name;
  final String storeName;
  final String category;
  final double price;
  final double discountPrice;
  final String? description;

  const _OfferProduct({
    required this.id,
    required this.name,
    required this.storeName,
    required this.category,
    required this.price,
    required this.discountPrice,
    this.description,
  });

  bool get hasDiscount => discountPrice > 0 && discountPrice < price;

  int get discountPercent =>
      hasDiscount ? ((1 - discountPrice / price) * 100).round() : 0;

  Color get categoryColor {
    const map = {
      'fashion': Color(0xFF880E4F),
      'food': Color(0xFFBF360C),
      'tech': AppColors.navy,
      'beauty': AppColors.purple,
      'furniture': Color(0xFF5D4037),
      'gifts': Color(0xFF3D155F),
      'education': Color(0xFF1565C0),
      'health': Color(0xFFC62828),
      'tourism': Color(0xFF00838F),
      'services': Color(0xFF4E342E),
      'sports': Color(0xFF2E7D32),
      'automotive': Color(0xFF37474F),
      'kids': Color(0xFFAD1457),
      'realestate': Color(0xFF455A64),
      'pets': Color(0xFF6A1B9A),
      'digital': Color(0xFF0277BD),
      'books': Color(0xFF2E7D32),
      'handmade': Color(0xFFE65100),
      'appliances': Color(0xFF558B2F),
      'grocery': Color(0xFF00695C),
    };
    return map[category] ?? AppColors.teal;
  }

  factory _OfferProduct.fromApi(Map<String, dynamic> json) {
    return _OfferProduct(
      id: json['id']?.toString() ?? '',
      name: json['name'] ?? '',
      storeName: json['store_name'] ?? '',
      category: json['category'] ?? '',
      price: (json['price'] as num?)?.toDouble() ?? 0,
      discountPrice: (json['discount_price'] as num?)?.toDouble() ?? 0,
      description: json['description'],
    );
  }
}

// ================================================================
//  WIDGETS
// ================================================================

class _FilterChip extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;
  const _FilterChip({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final h = MediaQuery.sizeOf(context).height;
    final w = MediaQuery.sizeOf(context).width;

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: EdgeInsets.symmetric(
          horizontal: w * 0.035,
          vertical: h * 0.008,
        ),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(h * 0.02),
          color: selected ? AppColors.teal : Colors.transparent,
          border: Border.all(
            color: selected ? AppColors.teal : cs.outline.withValues(alpha: 0.15),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: h * 0.016,
              color: selected ? Colors.white : cs.onSurface.withValues(alpha: 0.5),
            ),
            SizedBox(width: w * 0.012),
            Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: selected ? Colors.white : cs.onSurface.withValues(alpha: 0.7),
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HeroDealCard extends StatefulWidget {
  final _OfferProduct product;
  final Gradient gradient;
  const _HeroDealCard({required this.product, required this.gradient});

  @override
  State<_HeroDealCard> createState() => _HeroDealCardState();
}

class _HeroDealCardState extends State<_HeroDealCard> {
  double _scale = 1.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final h = MediaQuery.sizeOf(context).height;
    final w = MediaQuery.sizeOf(context).width;
    final product = widget.product;

    return GestureDetector(
      onTapDown: (_) => setState(() => _scale = 0.97),
      onTapUp: (_) => setState(() => _scale = 1.0),
      onTapCancel: () => setState(() => _scale = 1.0),
      onTap: () {
        HapticFeedback.lightImpact();
      },
      child: AnimatedScale(
        scale: _scale,
        duration: const Duration(milliseconds: 120),
        child: Container(
          width: double.infinity,
          padding: EdgeInsets.all(w * 0.05),
          decoration: BoxDecoration(
            gradient: widget.gradient,
            borderRadius: BorderRadius.circular(h * 0.022),
            boxShadow: [
              BoxShadow(
                color: AppColors.navy.withValues(alpha: 0.15),
                blurRadius: h * 0.02,
                offset: Offset(0, h * 0.008),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: w * 0.03,
                      vertical: h * 0.005,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.orange,
                      borderRadius: BorderRadius.circular(h * 0.008),
                    ),
                    child: Text(
                      'أفضل عرض',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: h * 0.013,
                      ),
                    ),
                  ),
                  const Spacer(),
                  Container(
                    padding: EdgeInsets.all(h * 0.012),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.15),
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      '${product.discountPercent}%',
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ],
              ),
              SizedBox(height: h * 0.015),
              Text(
                product.name,
                style: theme.textTheme.titleLarge?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              SizedBox(height: h * 0.006),
              Text(
                product.storeName.isNotEmpty
                    ? product.storeName
                    : 'متجر Shoofha',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: Colors.white.withValues(alpha: 0.7),
                ),
              ),
              SizedBox(height: h * 0.015),
              Row(
                children: [
                  // السعر بعد الخصم
                  Text(
                    '${product.discountPrice.toStringAsFixed(0)} د.أ',
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  SizedBox(width: w * 0.02),
                  // السعر الأصلي
                  Text(
                    '${product.price.toStringAsFixed(0)} د.أ',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: Colors.white.withValues(alpha: 0.5),
                      decoration: TextDecoration.lineThrough,
                      decorationColor: Colors.white.withValues(alpha: 0.5),
                    ),
                  ),
                  const Spacer(),
                  Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: w * 0.04,
                      vertical: h * 0.008,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(h * 0.012),
                      border:
                          Border.all(color: Colors.white.withValues(alpha: 0.2)),
                    ),
                    child: Text(
                      'تسوق الآن',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OfferProductCard extends StatefulWidget {
  final _OfferProduct product;
  const _OfferProductCard({required this.product});

  @override
  State<_OfferProductCard> createState() => _OfferProductCardState();
}

class _OfferProductCardState extends State<_OfferProductCard> {
  double _scale = 1.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isLight = theme.brightness == Brightness.light;
    final h = MediaQuery.sizeOf(context).height;
    final w = MediaQuery.sizeOf(context).width;
    final product = widget.product;

    return GestureDetector(
      onTapDown: (_) => setState(() => _scale = 0.96),
      onTapUp: (_) => setState(() => _scale = 1.0),
      onTapCancel: () => setState(() => _scale = 1.0),
      onTap: () {
        HapticFeedback.selectionClick();
      },
      child: AnimatedScale(
        scale: _scale,
        duration: const Duration(milliseconds: 100),
        child: Container(
          decoration: BoxDecoration(
            color: isLight
                ? theme.cardColor
                : cs.surfaceContainerHighest.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(h * 0.018),
            border: Border.all(color: cs.outline.withValues(alpha: 0.08)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // صورة المنتج (placeholder بلون الفئة)
              Expanded(
                flex: 3,
                child: Stack(
                  children: [
                    Container(
                      width: double.infinity,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            product.categoryColor.withValues(alpha: 0.15),
                            product.categoryColor.withValues(alpha: 0.05),
                          ],
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                        ),
                        borderRadius: BorderRadius.vertical(
                          top: Radius.circular(h * 0.018),
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Icon(
                        Icons.shopping_bag_outlined,
                        size: h * 0.045,
                        color: product.categoryColor.withValues(alpha: 0.3),
                      ),
                    ),
                    // شارة الخصم
                    Positioned(
                      top: h * 0.008,
                      right: w * 0.02,
                      child: Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: w * 0.02,
                          vertical: h * 0.004,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.orange,
                          borderRadius: BorderRadius.circular(h * 0.008),
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.orange.withValues(alpha: 0.3),
                              blurRadius: 4,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Text(
                          '-${product.discountPercent}%',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            fontSize: h * 0.013,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // معلومات المنتج
              Expanded(
                flex: 2,
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    w * 0.025,
                    h * 0.008,
                    w * 0.025,
                    h * 0.008,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        product.name,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          height: 1.2,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      SizedBox(height: h * 0.003),
                      if (product.storeName.isNotEmpty)
                        Text(
                          product.storeName,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: cs.onSurface.withValues(alpha: 0.4),
                            fontSize: h * 0.012,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      const Spacer(),
                      Row(
                        children: [
                          Text(
                            '${product.discountPrice.toStringAsFixed(0)} د.أ',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: AppColors.teal,
                            ),
                          ),
                          SizedBox(width: w * 0.015),
                          Text(
                            product.price.toStringAsFixed(0),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: cs.onSurface.withValues(alpha: 0.35),
                              decoration: TextDecoration.lineThrough,
                              fontSize: h * 0.012,
                            ),
                          ),
                        ],
                      ),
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

class _EmptyOffers extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final h = MediaQuery.sizeOf(context).height;
    final w = MediaQuery.sizeOf(context).width;

    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: EdgeInsets.all(h * 0.03),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.orange.withValues(alpha: 0.08),
            ),
            child: Icon(
              Icons.local_offer_outlined,
              size: h * 0.06,
              color: AppColors.orange.withValues(alpha: 0.4),
            ),
          ),
          SizedBox(height: h * 0.02),
          Text(
            'ما في عروض حالياً',
            style: theme.textTheme.bodyLarge?.copyWith(
              fontWeight: FontWeight.w700,
              color: cs.onSurface.withValues(alpha: 0.5),
            ),
          ),
          SizedBox(height: h * 0.008),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: w * 0.15),
            child: Text(
              'تابع المتاجر المفضلة لتكون أول من يعرف عن العروض الجديدة',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: cs.onSurface.withValues(alpha: 0.35),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
