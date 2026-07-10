import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shoofha/core/theme/app_colors.dart';
import 'package:shoofha/core/api/store_api.dart';
import 'package:shoofha/core/api/product_api.dart';
import 'package:shoofha/core/api/reel_api.dart';
import 'package:shoofha/core/localization/app_localizations.dart';

class CategoryDetailScreen extends ConsumerStatefulWidget {
  const CategoryDetailScreen({
    super.key,
    required this.categoryId,
    required this.categoryName,
    required this.categoryIcon,
    required this.categoryColor,
    required this.subcategories,
  });

  final String categoryId;
  final String categoryName;
  final IconData categoryIcon;
  final Color categoryColor;
  final List<String> subcategories;

  @override
  ConsumerState<CategoryDetailScreen> createState() =>
      _CategoryDetailScreenState();
}

class _CategoryDetailScreenState extends ConsumerState<CategoryDetailScreen>
    with TickerProviderStateMixin {
  int _selectedSubcategory = 0;
  bool _loading = true;

  List<_ProductItem> _products = [];
  List<_StoreItem> _stores = [];
  List<_ReelItem> _reels = [];

  late final AnimationController _entranceController;
  late final Animation<double> _chipsOpacity;
  late final Animation<Offset> _chipsSlide;
  late final Animation<double> _trendingOpacity;
  late final Animation<Offset> _trendingSlide;
  late final Animation<double> _storesOpacity;
  late final Animation<Offset> _storesSlide;
  late final Animation<double> _reelsOpacity;
  late final Animation<Offset> _reelsSlide;

  static const _productColors = [
    AppColors.navy,
    AppColors.purple,
    AppColors.teal,
    Color(0xFFB23A48),
    Color(0xFF3D155F),
    Color(0xFFBF360C),
  ];

  @override
  void initState() {
    super.initState();
    _entranceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );

    _chipsOpacity = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.0, 0.4, curve: Curves.easeOut),
      ),
    );
    _chipsSlide =
        Tween<Offset>(begin: const Offset(0, 0.06), end: Offset.zero).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.0, 0.4, curve: Curves.easeOutCubic),
      ),
    );

    _trendingOpacity = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.15, 0.55, curve: Curves.easeOut),
      ),
    );
    _trendingSlide =
        Tween<Offset>(begin: const Offset(0, 0.06), end: Offset.zero).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.15, 0.55, curve: Curves.easeOutCubic),
      ),
    );

    _storesOpacity = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.35, 0.7, curve: Curves.easeOut),
      ),
    );
    _storesSlide =
        Tween<Offset>(begin: const Offset(0, 0.06), end: Offset.zero).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.35, 0.7, curve: Curves.easeOutCubic),
      ),
    );

    _reelsOpacity = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.55, 0.9, curve: Curves.easeOut),
      ),
    );
    _reelsSlide =
        Tween<Offset>(begin: const Offset(0, 0.06), end: Offset.zero).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.55, 0.9, curve: Curves.easeOutCubic),
      ),
    );

    _loadData();
    Future<void>.delayed(const Duration(milliseconds: 150), () {
      if (mounted) _entranceController.forward();
    });
  }

  Future<void> _loadData() async {
    try {
      final subcategory = _selectedSubcategory == 0
          ? null
          : _allSubcategories[_selectedSubcategory];

      final results = await Future.wait([
        ProductApi.listProducts(category: widget.categoryId, subcategory: subcategory, perPage: 12),
        StoreApi.listStores(category: widget.categoryId, perPage: 10),
        ReelApi.listReels(category: widget.categoryId, perPage: 10),
      ]);

      if (!mounted) return;

      final productsData = results[0];
      final storesData = results[1];
      final reelsData = results[2];

      setState(() {
        _products = (productsData['products'] as List? ?? []).map((p) => _ProductItem(
          p['id'] ?? '',
          p['name'] ?? '',
          (p['price'] as num?)?.toDouble() ?? 0,
          p['store_name'] ?? '',
          discountPrice: (p['discount_price'] as num?)?.toDouble(),
        )).toList();

        _stores = (storesData['stores'] as List? ?? []).map((s) => _StoreItem(
          s['id'] ?? '',
          s['name'] ?? '',
          (s['rating'] as num?)?.toDouble() ?? 0,
          (s['followers_count'] as num?)?.toInt() ?? 0,
          isVerified: (s['is_verified'] == true) ||
              (s['verification_status']?.toString() == 'approved'),
        )).toList();

        _reels = (reelsData['reels'] as List? ?? []).map((r) => _ReelItem(
          r['id'] ?? '',
          r['store_name'] ?? '',
          r['title'] ?? '',
        )).toList();

        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    _entranceController.dispose();
    super.dispose();
  }

  List<String> get _allSubcategories => ['الكل', ...widget.subcategories];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final size = MediaQuery.sizeOf(context);
    final w = size.width;
    final h = size.height;
    final px = w * 0.05;

    return Directionality(
      textDirection: AppLocalizations.of(context).isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        backgroundColor: cs.surface,
        body: CustomScrollView(
          physics: const BouncingScrollPhysics(),
          slivers: [
            SliverAppBar(
              expandedHeight: h * 0.25,
              pinned: true,
              stretch: true,
              backgroundColor: widget.categoryColor,
              leading: IconButton(
                icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
                onPressed: () {
                  HapticFeedback.selectionClick();
                  Navigator.of(context).pop();
                },
              ),
              flexibleSpace: FlexibleSpaceBar(
                collapseMode: CollapseMode.parallax,
                titlePadding:
                    EdgeInsets.symmetric(horizontal: px + 40, vertical: 14),
                title: Text(
                  AppLocalizations.of(context).translateString(widget.categoryName),
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                background: Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        widget.categoryColor,
                        widget.categoryColor.withValues(alpha: 0.7),
                        widget.categoryColor.withValues(alpha: 0.5),
                      ],
                    ),
                  ),
                  child: SafeArea(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          widget.categoryIcon,
                          size: h * 0.06,
                          color: Colors.white.withValues(alpha: 0.9),
                        ),
                        SizedBox(height: h * 0.01),
                        Text(
                          AppLocalizations.of(context).translateString(widget.categoryName),
                          style: theme.textTheme.headlineSmall?.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        SizedBox(height: h * 0.005),
                        Text(
                          AppLocalizations.of(context).translateString('تصفّح أفضل المتاجر والمنتجات'),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: Colors.white.withValues(alpha: 0.75),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),

            SliverToBoxAdapter(
              child: AnimatedBuilder(
                animation: _entranceController,
                builder: (context, _) => Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(height: h * 0.018),

                    SlideTransition(
                      position: _chipsSlide,
                      child: FadeTransition(
                        opacity: _chipsOpacity,
                        child: _buildSubcategoryChips(theme, cs, w, h, px),
                      ),
                    ),

                    SizedBox(height: h * 0.025),

                    if (_loading)
                      Padding(
                        padding: EdgeInsets.symmetric(vertical: h * 0.1),
                        child: const Center(child: CircularProgressIndicator(color: AppColors.teal)),
                      )
                    else ...[
                      SlideTransition(
                        position: _trendingSlide,
                        child: FadeTransition(
                          opacity: _trendingOpacity,
                          child: _buildTrendingSection(theme, cs, w, h, px),
                        ),
                      ),

                      SizedBox(height: h * 0.025),

                      SlideTransition(
                        position: _storesSlide,
                        child: FadeTransition(
                          opacity: _storesOpacity,
                          child: _buildFeaturedStoresSection(theme, cs, w, h, px),
                        ),
                      ),

                      SizedBox(height: h * 0.025),

                      SlideTransition(
                        position: _reelsSlide,
                        child: FadeTransition(
                          opacity: _reelsOpacity,
                          child: _buildHotReelsSection(theme, cs, w, h, px),
                        ),
                      ),
                    ],

                    SizedBox(height: h * 0.04),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSubcategoryChips(
    ThemeData theme,
    ColorScheme cs,
    double w,
    double h,
    double px,
  ) {
    return SizedBox(
      height: h * 0.045,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.symmetric(horizontal: px),
        itemCount: _allSubcategories.length,
        separatorBuilder: (_, _) => SizedBox(width: w * 0.02),
        itemBuilder: (context, index) {
          final selected = _selectedSubcategory == index;
          return GestureDetector(
            onTap: () {
              HapticFeedback.selectionClick();
              setState(() {
                _selectedSubcategory = index;
                _loading = true;
              });
              _loadData();
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeOut,
              padding: EdgeInsets.symmetric(
                horizontal: w * 0.04,
                vertical: h * 0.008,
              ),
              decoration: BoxDecoration(
                color: selected
                    ? AppColors.teal
                    : cs.surfaceContainerHighest.withValues(alpha: 0.4),
                borderRadius: BorderRadius.circular(h * 0.025),
                border: Border.all(
                  color: selected
                      ? AppColors.teal
                      : cs.outline.withValues(alpha: 0.1),
                ),
              ),
              alignment: Alignment.center,
              child: Text(
                AppLocalizations.of(context).translateString(_allSubcategories[index]),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: selected
                      ? Colors.white
                      : cs.onSurface.withValues(alpha: 0.7),
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildTrendingSection(
    ThemeData theme,
    ColorScheme cs,
    double w,
    double h,
    double px,
  ) {
    if (_products.isEmpty) {
      return _buildEmptySection(
        theme, cs, w, h, px,
        icon: Icons.shopping_bag_outlined,
        title: AppLocalizations.of(context).translateString('لا توجد منتجات بعد'),
        subtitle: AppLocalizations.of(context).translateString('المنتجات في هذا التصنيف ستظهر هنا'),
        sectionTitle: AppLocalizations.of(context).translateString('المنتجات'),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.symmetric(horizontal: px),
          child: Text(
            AppLocalizations.of(context).translateString('المنتجات'),
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        SizedBox(height: h * 0.012),
        SizedBox(
          height: h * 0.22,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: EdgeInsets.symmetric(horizontal: px),
            itemCount: _products.length,
            separatorBuilder: (_, _) => SizedBox(width: w * 0.03),
            itemBuilder: (context, index) {
              final product = _products[index];
              final color = _productColors[index % _productColors.length];
              return GestureDetector(
                onTap: () {
                  HapticFeedback.selectionClick();
                  context.push('/product/${product.id}');
                },
                child: Container(
                  width: w * 0.38,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(h * 0.02),
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [color, color.withValues(alpha: 0.75)],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: color.withValues(alpha: 0.25),
                        blurRadius: h * 0.015,
                        offset: Offset(0, h * 0.006),
                      ),
                    ],
                  ),
                  padding: EdgeInsets.all(h * 0.015),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: h * 0.055,
                        height: h * 0.055,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(h * 0.012),
                        ),
                        child: Icon(
                          Icons.shopping_bag_outlined,
                          color: Colors.white.withValues(alpha: 0.8),
                          size: h * 0.028,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        product.name,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      SizedBox(height: h * 0.004),
                      // Two-price layout when a discount exists: the
                      // discounted price in front (white, bold), the
                      // original price next to it struck through (faded).
                      // Without the original price visible, customers
                      // never see the saving and the discount feels
                      // invisible — the whole point of a discount.
                      if (product.hasDiscount)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '${product.discountPrice!.toStringAsFixed(0)} د.أ',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w900,
                                fontSize: 13,
                              ),
                            ),
                            SizedBox(width: w * 0.015),
                            Text(
                              product.price.toStringAsFixed(0),
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: Colors.white.withValues(alpha: 0.6),
                                decoration: TextDecoration.lineThrough,
                                decorationColor:
                                    Colors.white.withValues(alpha: 0.6),
                                fontSize: 11,
                              ),
                            ),
                            SizedBox(width: w * 0.015),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5, vertical: 1.5,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.red.shade400,
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                '-${product.discountPercent}%',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 9,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ],
                        )
                      else
                        Text(
                          '${product.price.toStringAsFixed(0)} د.أ',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: Colors.white.withValues(alpha: 0.9),
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      SizedBox(height: h * 0.004),
                      Text(
                        product.storeName,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: Colors.white.withValues(alpha: 0.65),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildFeaturedStoresSection(
    ThemeData theme,
    ColorScheme cs,
    double w,
    double h,
    double px,
  ) {
    if (_stores.isEmpty) {
      return _buildEmptySection(
        theme, cs, w, h, px,
        icon: Icons.store_outlined,
        title: AppLocalizations.of(context).translateString('لا توجد متاجر بعد'),
        subtitle: AppLocalizations.of(context).translateString('المتاجر في هذا التصنيف ستظهر هنا'),
        sectionTitle: AppLocalizations.of(context).translateString('المتاجر'),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.symmetric(horizontal: px),
          child: Text(
            AppLocalizations.of(context).translateString('المتاجر'),
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        SizedBox(height: h * 0.012),
        SizedBox(
          height: h * 0.15,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: EdgeInsets.symmetric(horizontal: px),
            itemCount: _stores.length,
            separatorBuilder: (_, _) => SizedBox(width: w * 0.03),
            itemBuilder: (context, index) {
              final store = _stores[index];
              final gradientColors = [
                _productColors[index % _productColors.length],
                _productColors[(index + 1) % _productColors.length].withValues(alpha: 0.7),
              ];
              return GestureDetector(
                onTap: () {
                  HapticFeedback.selectionClick();
                  context.push('/store/${store.id}');
                },
                child: Container(
                  width: w * 0.42,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(h * 0.018),
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: gradientColors,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: gradientColors.first.withValues(alpha: 0.2),
                        blurRadius: h * 0.012,
                        offset: Offset(0, h * 0.005),
                      ),
                    ],
                  ),
                  padding: EdgeInsets.all(h * 0.015),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: h * 0.045,
                        height: h * 0.045,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.25),
                          borderRadius: BorderRadius.circular(h * 0.01),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          store.name.isNotEmpty ? store.name.characters.first : '?',
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                      const Spacer(),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text(
                              store.name,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (store.isVerified) ...[
                            SizedBox(width: w * 0.012),
                            const Icon(
                              Icons.verified_rounded,
                              size: 16,
                              color: Color(0xFF1DA1F2),
                            ),
                          ],
                        ],
                      ),
                      SizedBox(height: h * 0.004),
                      Row(
                        children: [
                          Icon(Icons.star_rounded, color: AppColors.orange, size: h * 0.016),
                          SizedBox(width: w * 0.01),
                          Text(
                            store.rating.toStringAsFixed(1),
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: Colors.white.withValues(alpha: 0.9),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          SizedBox(width: w * 0.03),
                          Icon(Icons.people_outlined, color: Colors.white.withValues(alpha: 0.7), size: h * 0.015),
                          SizedBox(width: w * 0.005),
                          Text(
                            '${store.followersCount}',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: Colors.white.withValues(alpha: 0.7),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildHotReelsSection(
    ThemeData theme,
    ColorScheme cs,
    double w,
    double h,
    double px,
  ) {
    if (_reels.isEmpty) {
      return _buildEmptySection(
        theme, cs, w, h, px,
        icon: Icons.videocam_outlined,
        title: AppLocalizations.of(context).translateString('لا توجد ريلز بعد'),
        subtitle: AppLocalizations.of(context).translateString('ريلز هذا التصنيف ستظهر هنا'),
        sectionTitle: AppLocalizations.of(context).translateString('ريلز'),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.symmetric(horizontal: px),
          child: Text(
            AppLocalizations.of(context).translateString('ريلز'),
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        SizedBox(height: h * 0.012),
        SizedBox(
          height: h * 0.2,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: EdgeInsets.symmetric(horizontal: px),
            itemCount: _reels.length,
            separatorBuilder: (_, _) => SizedBox(width: w * 0.03),
            itemBuilder: (context, index) {
              final reel = _reels[index];
              final color = _productColors[index % _productColors.length];
              return GestureDetector(
                onTap: () => HapticFeedback.selectionClick(),
                child: Container(
                  width: w * 0.34,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(h * 0.018),
                    color: color,
                    boxShadow: [
                      BoxShadow(
                        color: color.withValues(alpha: 0.25),
                        blurRadius: h * 0.012,
                        offset: Offset(0, h * 0.005),
                      ),
                    ],
                  ),
                  padding: EdgeInsets.all(h * 0.015),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: h * 0.045,
                        height: h * 0.045,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.2),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.play_arrow_rounded,
                          color: Colors.white.withValues(alpha: 0.9),
                          size: h * 0.026,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        reel.store,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: Colors.white.withValues(alpha: 0.7),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      SizedBox(height: h * 0.003),
                      Text(
                        reel.title,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildEmptySection(
    ThemeData theme,
    ColorScheme cs,
    double w,
    double h,
    double px, {
    required IconData icon,
    required String title,
    required String subtitle,
    required String sectionTitle,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.symmetric(horizontal: px),
          child: Text(
            sectionTitle,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        SizedBox(height: h * 0.012),
        Container(
          width: double.infinity,
          margin: EdgeInsets.symmetric(horizontal: px),
          padding: EdgeInsets.symmetric(vertical: h * 0.035),
          decoration: BoxDecoration(
            color: cs.surfaceContainerHighest.withValues(alpha: 0.2),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: cs.outline.withValues(alpha: 0.06)),
          ),
          child: Column(
            children: [
              Icon(icon, color: AppColors.greyText.withValues(alpha: 0.35), size: h * 0.04),
              SizedBox(height: h * 0.008),
              Text(title, style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600, color: AppColors.greyText,
              )),
              SizedBox(height: h * 0.003),
              Text(subtitle, style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.greyText.withValues(alpha: 0.7),
              )),
            ],
          ),
        ),
      ],
    );
  }
}

class _ProductItem {
  const _ProductItem(
    this.id,
    this.name,
    this.price,
    this.storeName, {
    this.discountPrice,
  });
  final String id;
  final String name;
  final double price; // original price (struck-through when discounted)
  final String storeName;
  // When non-null AND lower than price, this is the active sale price.
  // The card UI shows both (struck-through original + new red price)
  // so customers can see how much they're saving — currently the card
  // only showed `price`, hiding the discount entirely.
  final double? discountPrice;

  bool get hasDiscount =>
      discountPrice != null && discountPrice! > 0 && discountPrice! < price;
  double get effectivePrice => hasDiscount ? discountPrice! : price;
  int get discountPercent =>
      hasDiscount ? ((1 - discountPrice! / price) * 100).round() : 0;
}

class _StoreItem {
  const _StoreItem(this.id, this.name, this.rating, this.followersCount,
      {this.isVerified = false});
  final String id;
  final String name;
  final double rating;
  final int followersCount;
  // Drives the ✓ verified badge — set from `is_verified` /
  // `verification_status == "approved"` in the API response.
  final bool isVerified;
}

class _ReelItem {
  const _ReelItem(this.id, this.store, this.title);
  final String id;
  final String store;
  final String title;
}
