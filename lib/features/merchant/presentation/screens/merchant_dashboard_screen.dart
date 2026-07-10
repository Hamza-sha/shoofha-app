import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:shoofha/core/api/product_api.dart';
import 'package:shoofha/core/api/reel_api.dart';
import 'package:shoofha/core/api/store_api.dart';
import 'package:shoofha/core/api/upload_api.dart';
import 'package:shoofha/core/localization/app_localizations.dart';
import 'package:shoofha/core/theme/app_colors.dart';
import 'package:shoofha/features/auth/application/auth_notifier.dart';
import 'package:shoofha/features/merchant/presentation/widgets/verification_banner.dart';

class MerchantDashboardScreen extends StatefulWidget {
  const MerchantDashboardScreen({super.key});

  @override
  State<MerchantDashboardScreen> createState() =>
      _MerchantDashboardScreenState();
}

class _MerchantDashboardScreenState extends State<MerchantDashboardScreen>
    with TickerProviderStateMixin {
  late final AnimationController _staggerCtrl;
  late final List<Animation<double>> _fadeAnims;
  late final List<Animation<Offset>> _slideAnims;
  late final TabController _tabCtrl;

  // Data state
  Map<String, dynamic>? _store;
  List<dynamic> _products = [];
  List<dynamic> _reels = [];
  bool _loadingStore = true;
  bool _loadingProducts = true;
  bool _loadingReels = true;
  // ignore: unused_field
  String? _error;

  @override
  void initState() {
    super.initState();

    _tabCtrl = TabController(length: 2, vsync: this);

    _staggerCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );

    _fadeAnims = List.generate(6, (i) {
      final start = i * 0.12;
      final end = (start + 0.4).clamp(0.0, 1.0);
      return Tween<double>(begin: 0, end: 1).animate(
        CurvedAnimation(
          parent: _staggerCtrl,
          curve: Interval(start, end, curve: Curves.easeOut),
        ),
      );
    });

    _slideAnims = List.generate(6, (i) {
      final start = i * 0.12;
      final end = (start + 0.4).clamp(0.0, 1.0);
      return Tween<Offset>(
        begin: const Offset(0, 0.3),
        end: Offset.zero,
      ).animate(
        CurvedAnimation(
          parent: _staggerCtrl,
          curve: Interval(start, end, curve: Curves.easeOutCubic),
        ),
      );
    });

    _staggerCtrl.forward();
    _loadAllData();
  }

  Future<void> _loadAllData() async {
    // Store MUST resolve first — _loadProducts reads _store['id']. Running
    // them in parallel created a race where _loadProducts saw _store == null
    // on a fresh load, fell back to user.id (which is NOT the store id),
    // and the backend returned an empty list. Result: products vanished
    // after every pull-to-refresh.
    await _loadStore();
    await Future.wait([
      _loadProducts(),
      _loadReels(),
    ]);
  }

  Future<void> _loadStore() async {
    if (!mounted) return;
    setState(() => _loadingStore = true);
    try {
      final res = await StoreApi.getMyStore();
      if (!mounted) return;
      setState(() {
        _store = res;
        _loadingStore = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingStore = false;
        _error = e.toString();
      });
    }
  }

  Future<void> _loadProducts() async {
    if (!mounted) return;
    // Without a store, there are no products to fetch — the previous
    // fallback to `authNotifier.user?.id` was wrong (user.id ≠ store.id)
    // and silently returned 0 results, making the products list flicker
    // empty after every refresh. Fail closed instead.
    final storeId = _store?['id']?.toString();
    if (storeId == null || storeId.isEmpty) {
      setState(() {
        _products = [];
        _loadingProducts = false;
      });
      return;
    }
    setState(() => _loadingProducts = true);
    try {
      final res = await ProductApi.listProducts(
        storeId: storeId,
        perPage: 50,
      );
      if (!mounted) return;
      setState(() {
        _products = (res['products'] as List<dynamic>?) ?? [];
        _loadingProducts = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadingProducts = false);
    }
  }

  Future<void> _loadReels() async {
    if (!mounted) return;
    // Same race-condition fix as _loadProducts: skip the fetch when we
    // don't have a store yet, otherwise the merchant's reels tab would
    // show every reel in the marketplace (because no store_id filter
    // was applied), which felt like reels from other merchants leaked
    // into a brand-new account.
    final storeId = _store?['id']?.toString();
    if (storeId == null || storeId.isEmpty) {
      setState(() {
        _reels = [];
        _loadingReels = false;
      });
      return;
    }
    setState(() => _loadingReels = true);
    try {
      final res = await ReelApi.listReels(perPage: 50, storeId: storeId);
      if (!mounted) return;
      setState(() {
        _reels = (res['reels'] as List<dynamic>?) ?? [];
        _loadingReels = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadingReels = false);
    }
  }

  Future<void> _refresh() async {
    HapticFeedback.mediumImpact();
    _staggerCtrl.reset();
    _staggerCtrl.forward();
    await _loadAllData();
  }

  @override
  void dispose() {
    _staggerCtrl.dispose();
    _tabCtrl.dispose();
    super.dispose();
  }

  Widget _animated(int index, Widget child) {
    final i = index.clamp(0, 5);
    return FadeTransition(
      opacity: _fadeAnims[i],
      child: SlideTransition(position: _slideAnims[i], child: child),
    );
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final w = size.width;
    final h = size.height;
    final user = authNotifier.user;

    final storeName = _store?['name']?.toString() ?? user?.name ?? AppLocalizations.of(context).tr('my_store');
    final storeCategory = _store?['category']?.toString() ?? '';
    // Prefer the locally-loaded list length over the cached `products_count`
    // from /stores/{id} — that cached value comes from the *initial* page
    // load and stays stale after add/delete until a full refresh. Using
    // `_products.length` makes the counter update the moment a product is
    // added or removed.
    final productsCount = _products.isNotEmpty
        ? _products.length
        : (_store?['products_count'] ?? 0);
    final followersCount = _store?['followers_count'] ?? 0;
    final reelsCount = _reels.length;

    return Directionality(
      textDirection: AppLocalizations.of(context).isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        backgroundColor: Colors.white,
        body: RefreshIndicator(
          onRefresh: _refresh,
          color: AppColors.teal,
          child: NestedScrollView(
            headerSliverBuilder: (context, innerBoxIsScrolled) {
              return [
                // Custom SliverAppBar with store name
                SliverAppBar(
                  backgroundColor: Colors.white,
                  surfaceTintColor: Colors.transparent,
                  pinned: true,
                  centerTitle: false,
                  title: Row(
                    children: [
                      Icon(Icons.lock_outline_rounded,
                          size: h * 0.018, color: AppColors.navy),
                      SizedBox(width: w * 0.015),
                      Flexible(
                        child: Text(
                          storeName,
                          style: TextStyle(
                            fontSize: h * 0.022,
                            fontWeight: FontWeight.w800,
                            color: AppColors.navy,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      SizedBox(width: w * 0.01),
                      Icon(Icons.keyboard_arrow_down_rounded,
                          size: h * 0.022, color: AppColors.navy),
                    ],
                  ),
                  actions: [
                    IconButton(
                      onPressed: () async {
                        final result = await context.push<bool>('/merchant/add-product');
                        if (result == true && mounted) {
                          _loadProducts();
                        }
                      },
                      icon: Icon(Icons.add_box_outlined,
                          color: AppColors.navy, size: h * 0.03),
                    ),
                    IconButton(
                      onPressed: () => context.push('/messages'),
                      icon: Icon(Icons.chat_bubble_outline_rounded,
                          color: AppColors.navy, size: h * 0.03),
                    ),
                    SizedBox(width: w * 0.01),
                  ],
                ),

                // Profile header section
                SliverToBoxAdapter(
                  child: _animated(
                    0,
                    _ProfileHeader(
                      storeName: storeName,
                      category: storeCategory,
                      productsCount: productsCount,
                      followersCount: followersCount,
                      reelsCount: reelsCount,
                      loading: _loadingStore,
                      w: w,
                      h: h,
                    ),
                  ),
                ),

                // Verification banner — surfaces draft / pending / rejected
                // states with CTAs that route into the KYC wizard. Renders
                // nothing once the store is approved, so the dashboard
                // stays clean for verified merchants.
                const SliverToBoxAdapter(
                  child: VerificationBanner(),
                ),

                // Edit profile + Share buttons
                SliverToBoxAdapter(
                  child: _animated(
                    1,
                    _ActionButtons(
                      w: w, h: h,
                      onProfileChanged: _refresh,
                    ),
                  ),
                ),

                // Story-style quick action circles
                SliverToBoxAdapter(
                  child: _animated(
                    2,
                    _QuickActionCircles(
                      w: w,
                      h: h,
                      onProductAdded: _loadProducts,
                      onReelAdded: _loadReels,
                    ),
                  ),
                ),

                // Tab bar
                SliverToBoxAdapter(
                  child: _animated(
                    3,
                    Container(
                      decoration: BoxDecoration(
                        border: Border(
                          bottom: BorderSide(
                            color: AppColors.navy.withValues(alpha: 0.08),
                            width: 0.5,
                          ),
                        ),
                      ),
                      child: TabBar(
                        controller: _tabCtrl,
                        labelColor: AppColors.navy,
                        unselectedLabelColor: AppColors.greyText,
                        indicatorColor: AppColors.navy,
                        indicatorWeight: 2,
                        labelStyle: TextStyle(
                          fontSize: h * 0.016,
                          fontWeight: FontWeight.w700,
                        ),
                        unselectedLabelStyle: TextStyle(
                          fontSize: h * 0.016,
                          fontWeight: FontWeight.w500,
                        ),
                        tabs: [
                          Tab(
                            icon: Icon(Icons.grid_on_rounded, size: h * 0.028),
                          ),
                          Tab(
                            icon: Icon(Icons.videocam_rounded,
                                size: h * 0.028),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ];
            },
            body: _animated(
              4,
              TabBarView(
                controller: _tabCtrl,
                children: [
                  // Products tab
                  _ProductsGrid(
                    products: _products,
                    loading: _loadingProducts,
                    w: w,
                    h: h,
                    onProductAdded: _loadProducts,
                  ),
                  // Reels tab
                  _ReelsGrid(
                    reels: _reels,
                    loading: _loadingReels,
                    storeId: _store?['id']?.toString() ?? '',
                    w: w,
                    h: h,
                    onReelAdded: _loadReels,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ────────────────────────────────────────────
// Profile Header (Instagram-style)
// ────────────────────────────────────────────
class _ProfileHeader extends StatelessWidget {
  final String storeName;
  final String category;
  final dynamic productsCount;
  final dynamic followersCount;
  final int reelsCount;
  final bool loading;
  final double w, h;

  const _ProfileHeader({
    required this.storeName,
    required this.category,
    required this.productsCount,
    required this.followersCount,
    required this.reelsCount,
    required this.loading,
    required this.w,
    required this.h,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: w * 0.05, vertical: h * 0.01),
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Avatar with gradient border
              Container(
                width: w * 0.22,
                height: w * 0.22,
                padding: const EdgeInsets.all(3),
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    colors: [AppColors.teal, AppColors.purple],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
                child: Container(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.navy,
                    border: Border.all(color: Colors.white, width: 3),
                  ),
                  child: Center(
                    child: Text(
                      storeName.isNotEmpty
                          ? storeName.characters.first
                          : '?',
                      style: TextStyle(
                        fontSize: w * 0.09,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ),

              SizedBox(width: w * 0.04),

              // Stats row
              Expanded(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _StatItem(
                      count: _formatCount(productsCount),
                      label: AppLocalizations.of(context).tr('products'),
                      loading: loading,
                      h: h,
                      onTap: () {},
                    ),
                    _StatItem(
                      count: _formatCount(followersCount),
                      label: AppLocalizations.of(context).tr('followers'),
                      loading: loading,
                      h: h,
                      onTap: () {},
                    ),
                    _StatItem(
                      count: _formatCount(reelsCount),
                      label: AppLocalizations.of(context).tr('reels'),
                      loading: loading,
                      h: h,
                      onTap: () {},
                    ),
                  ],
                ),
              ),
            ],
          ),

          SizedBox(height: h * 0.016),

          // Store name + category below avatar
          Align(
            alignment: Alignment.centerRight,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  storeName,
                  style: TextStyle(
                    fontSize: h * 0.02,
                    fontWeight: FontWeight.w700,
                    color: AppColors.navy,
                  ),
                ),
                if (category.isNotEmpty) ...[
                  SizedBox(height: h * 0.008),
                  Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: w * 0.035,
                      vertical: h * 0.006,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.teal.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      category,
                      style: TextStyle(
                        fontSize: h * 0.015,
                        fontWeight: FontWeight.w600,
                        color: AppColors.teal,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _formatCount(dynamic count) {
    final n = count is int ? count : int.tryParse(count.toString()) ?? 0;
    if (n >= 1000000) return '${(n / 1000000).toStringAsFixed(1)}M';
    if (n >= 1000) return '${(n / 1000).toStringAsFixed(1)}K';
    return '$n';
  }
}

// ────────────────────────────────────────────
// Stat Item
// ────────────────────────────────────────────
class _StatItem extends StatelessWidget {
  final String count;
  final String label;
  final bool loading;
  final double h;
  final VoidCallback onTap;

  const _StatItem({
    required this.count,
    required this.label,
    required this.loading,
    required this.h,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (loading)
            _ShimmerBox(width: 36, height: h * 0.024, borderRadius: 4)
          else
            Text(
              count,
              style: TextStyle(
                fontSize: h * 0.024,
                fontWeight: FontWeight.w800,
                color: AppColors.navy,
              ),
            ),
          SizedBox(height: h * 0.005),
          Text(
            label,
            style: TextStyle(
              fontSize: h * 0.016,
              fontWeight: FontWeight.w400,
              color: AppColors.greyText,
            ),
          ),
        ],
      ),
    );
  }
}

// ────────────────────────────────────────────
// Edit Profile + Share Buttons
// ────────────────────────────────────────────
class _ActionButtons extends StatelessWidget {
  final double w, h;
  final VoidCallback? onProfileChanged;
  const _ActionButtons({required this.w, required this.h, this.onProfileChanged});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: w * 0.05, vertical: h * 0.01),
      child: Row(
        children: [
          // Edit profile button
          Expanded(
            flex: 3,
            child: SizedBox(
              height: h * 0.055,
              child: FilledButton(
                // Await the push so we can refresh the dashboard the moment
                // the merchant returns from the edit screen — without this,
                // a category/name change would only show up after a manual
                // pull-to-refresh, which felt like a stale UI bug.
                onPressed: () async {
                  final changed = await context.push<bool>('/merchant/store-profile');
                  if (changed == true) onProfileChanged?.call();
                },
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.navy.withValues(alpha: 0.07),
                  foregroundColor: AppColors.navy,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  elevation: 0,
                  padding: EdgeInsets.zero,
                ),
                child: Text(
                  AppLocalizations.of(context).tr('edit_profile'),
                  style: TextStyle(
                    fontSize: h * 0.017,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),

          SizedBox(width: w * 0.025),

          // Share button
          Expanded(
            flex: 1,
            child: SizedBox(
              height: h * 0.055,
              child: FilledButton(
                onPressed: () {
                  HapticFeedback.lightImpact();
                  // Share store link
                },
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.navy.withValues(alpha: 0.07),
                  foregroundColor: AppColors.navy,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  elevation: 0,
                  padding: EdgeInsets.zero,
                ),
                child: Icon(Icons.person_add_alt_1_outlined, size: h * 0.024),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ────────────────────────────────────────────
// Quick Action Circles (Story Highlights style)
// ────────────────────────────────────────────
class _QuickActionCircles extends StatelessWidget {
  final double w, h;
  final VoidCallback? onProductAdded;
  final VoidCallback? onReelAdded;
  const _QuickActionCircles({required this.w, required this.h, this.onProductAdded, this.onReelAdded});

  @override
  Widget build(BuildContext context) {
    final actions = [
      (Icons.live_tv_rounded, 'بث مباشر', '/merchant/live/start', Colors.redAccent),
      (Icons.add_rounded, AppLocalizations.of(context).tr('add_product'), '/merchant/add-product', AppColors.teal),
      (Icons.videocam_rounded, AppLocalizations.of(context).tr('create_reel'), '/merchant/add-reel', AppColors.purple),
      (Icons.chat_bubble_outline_rounded, AppLocalizations.of(context).tr('messages'), '/messages', AppColors.orange),
      (Icons.receipt_long_rounded, AppLocalizations.of(context).tr('orders'), '/merchant/orders', AppColors.navy),
      (Icons.bar_chart_rounded, AppLocalizations.of(context).tr('reports'), '/merchant/analytics', const Color(0xFF1565C0)),
    ];

    return SizedBox(
      height: h * 0.14,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.symmetric(horizontal: w * 0.04, vertical: h * 0.012),
        itemCount: actions.length,
        itemBuilder: (context, i) {
          final a = actions[i];
          return Padding(
            padding: EdgeInsets.only(left: w * 0.04),
            child: GestureDetector(
              onTap: () async {
                HapticFeedback.lightImpact();
                final result = await context.push<bool>(a.$3);
                if (result == true) {
                  if (a.$3.contains('add-product')) onProductAdded?.call();
                  if (a.$3.contains('add-reel')) onReelAdded?.call();
                }
              },
              child: SizedBox(
                width: w * 0.18,
                child: Column(
                  children: [
                    Container(
                      width: w * 0.17,
                      height: w * 0.17,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: a.$4.withValues(alpha: 0.08),
                        border: Border.all(
                          color: a.$4.withValues(alpha: 0.15),
                          width: 1.5,
                        ),
                      ),
                      child: Icon(a.$1, color: a.$4, size: h * 0.032),
                    ),
                    SizedBox(height: h * 0.008),
                    Text(
                      a.$2,
                      style: TextStyle(
                        fontSize: h * 0.014,
                        fontWeight: FontWeight.w600,
                        color: AppColors.navy,
                      ),
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

// ────────────────────────────────────────────
// Products Grid (Instagram 3-column style)
// ────────────────────────────────────────────
class _ProductsGrid extends StatelessWidget {
  final List<dynamic> products;
  final bool loading;
  final double w, h;
  final VoidCallback? onProductAdded;

  const _ProductsGrid({
    required this.products,
    required this.loading,
    required this.w,
    required this.h,
    this.onProductAdded,
  });

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return _buildShimmerGrid();
    }

    if (products.isEmpty) {
      return _EmptyState(
        icon: Icons.shopping_bag_outlined,
        title: AppLocalizations.of(context).tr('no_products_yet'),
        subtitle: AppLocalizations.of(context).tr('add_first_product'),
        buttonLabel: AppLocalizations.of(context).tr('add_product'),
        buttonIcon: Icons.add_rounded,
        onTap: () async {
          final result = await context.push<bool>('/merchant/add-product');
          if (result == true) onProductAdded?.call();
        },
        color: AppColors.teal,
        w: w,
        h: h,
      );
    }

    return GridView.builder(
      padding: const EdgeInsets.all(1),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 1.5,
        mainAxisSpacing: 1.5,
        childAspectRatio: 1.0,
      ),
      itemCount: products.length,
      itemBuilder: (context, i) {
        final p = products[i] as Map<String, dynamic>;
        final name = p['name']?.toString() ?? '';
        final price = p['price'];
        final discountPrice = p['discount_price'];
        final imageUrl = p['image_url']?.toString();
        final productId = p['id']?.toString() ?? '';

        return GestureDetector(
          onTap: () {
            HapticFeedback.lightImpact();
            context.push('/product/$productId');
          },
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Product image or placeholder
              if (imageUrl != null && imageUrl.isNotEmpty)
                Image.network(
                  UploadApi.fullUrl(imageUrl),
                  fit: BoxFit.cover,
                  errorBuilder: (_, e, s) => _productPlaceholder(name),
                )
              else
                _productPlaceholder(name),

              // Floating delete button
              Positioned(
                top: 4,
                right: 4,
                child: GestureDetector(
                  onTap: () async {
                    final confirm = await showDialog<bool>(
                      context: context,
                      builder: (context) => AlertDialog(
                        backgroundColor: Colors.grey[900],
                        title: const Text('حذف المنتج', style: TextStyle(color: Colors.white)),
                        content: const Text('هل أنت متأكد من رغبتك في حذف هذا المنتج نهائياً؟', style: TextStyle(color: Colors.white70)),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(context, false),
                            child: const Text('إلغاء', style: TextStyle(color: Colors.white70)),
                          ),
                          TextButton(
                            onPressed: () => Navigator.pop(context, true),
                            child: const Text('حذف', style: TextStyle(color: Colors.redAccent)),
                          ),
                        ],
                      ),
                    );
                    if (confirm == true) {
                      try {
                        await ProductApi.deleteProduct(productId);
                        onProductAdded?.call();
                      } catch (_) {}
                    }
                  },
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.5),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.delete_forever_rounded,
                      color: Colors.redAccent,
                      size: 18,
                    ),
                  ),
                ),
              ),

              // Gradient overlay at bottom
              Positioned(
                bottom: 0,
                left: 0,
                right: 0,
                child: Container(
                  padding: EdgeInsets.all(w * 0.02),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.bottomCenter,
                      end: Alignment.topCenter,
                      colors: [
                        Colors.black.withValues(alpha: 0.7),
                        Colors.transparent,
                      ],
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        name,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: h * 0.015,
                          fontWeight: FontWeight.w600,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (price != null)
                        Padding(
                          padding: EdgeInsets.only(top: h * 0.003),
                          child: Row(
                            children: [
                              if (discountPrice != null) ...[
                                Text(
                                  '$discountPrice د.أ',
                                  style: TextStyle(
                                    color: AppColors.orange,
                                    fontSize: h * 0.013,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                SizedBox(width: w * 0.01),
                                Text(
                                  '$price',
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.5),
                                    fontSize: h * 0.012,
                                    decoration: TextDecoration.lineThrough,
                                  ),
                                ),
                              ] else
                                Text(
                                  '$price د.أ',
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.9),
                                    fontSize: h * 0.013,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _productPlaceholder(String name) {
    return Container(
      color: AppColors.navy.withValues(alpha: 0.04),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.shopping_bag_outlined,
              color: AppColors.navy.withValues(alpha: 0.15),
              size: h * 0.04,
            ),
            SizedBox(height: h * 0.006),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: w * 0.02),
              child: Text(
                name,
                style: TextStyle(
                  color: AppColors.navy.withValues(alpha: 0.35),
                  fontSize: h * 0.013,
                  fontWeight: FontWeight.w500,
                ),
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildShimmerGrid() {
    return GridView.builder(
      padding: const EdgeInsets.all(1),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 1.5,
        mainAxisSpacing: 1.5,
        childAspectRatio: 1.0,
      ),
      itemCount: 9,
      itemBuilder: (_, _) => const _ShimmerBox(
        width: double.infinity,
        height: double.infinity,
        borderRadius: 0,
      ),
    );
  }
}

// ────────────────────────────────────────────
// Reels Grid (Instagram 3-column style)
// ────────────────────────────────────────────
class _ReelsGrid extends StatelessWidget {
  final List<dynamic> reels;
  final bool loading;
  final String storeId;
  final double w, h;
  final VoidCallback? onReelAdded;

  const _ReelsGrid({
    required this.reels,
    required this.loading,
    required this.storeId,
    required this.w,
    required this.h,
    this.onReelAdded,
  });

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return _buildShimmerGrid();
    }

    if (reels.isEmpty) {
      return _EmptyState(
        icon: Icons.videocam_outlined,
        title: 'لا توجد ريلز بعد',
        subtitle: 'أنشئ أول ريل لعرض منتجاتك',
        buttonLabel: 'أنشئ ريل',
        buttonIcon: Icons.videocam_rounded,
        onTap: () async {
          final result = await context.push<bool>('/merchant/add-reel');
          if (result == true) onReelAdded?.call();
        },
        color: AppColors.purple,
        w: w,
        h: h,
      );
    }

    return GridView.builder(
      padding: const EdgeInsets.all(1),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 1.5,
        mainAxisSpacing: 1.5,
        childAspectRatio: 0.75,
      ),
      itemCount: reels.length,
      itemBuilder: (context, i) {
        final r = reels[i] as Map<String, dynamic>;
        final title = r['title']?.toString() ?? '';
        final likesCount = r['likes_count'] ?? 0;

        return GestureDetector(
          onTap: () {
            HapticFeedback.lightImpact();
            if (storeId.isNotEmpty) {
              context.push('/store/$storeId/reels');
            }
          },
          child: Container(
            color: AppColors.navy.withValues(alpha: 0.06),
            child: Stack(
              fit: StackFit.expand,
              children: [
                // Reel placeholder with play icon
                Center(
                  child: Container(
                    padding: EdgeInsets.all(w * 0.035),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: AppColors.purple.withValues(alpha: 0.12),
                    ),
                    child: Icon(
                      Icons.play_arrow_rounded,
                      color: AppColors.purple.withValues(alpha: 0.6),
                      size: h * 0.04,
                    ),
                  ),
                ),

                // Bottom overlay with title and likes
                Positioned(
                  bottom: 0,
                  left: 0,
                  right: 0,
                  child: Container(
                    padding: EdgeInsets.all(w * 0.02),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.bottomCenter,
                        end: Alignment.topCenter,
                        colors: [
                          Colors.black.withValues(alpha: 0.75),
                          Colors.transparent,
                        ],
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          title,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: h * 0.015,
                            fontWeight: FontWeight.w600,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        SizedBox(height: h * 0.004),
                        Row(
                          children: [
                            Icon(Icons.play_arrow_rounded,
                                color: Colors.white.withValues(alpha: 0.8),
                                size: h * 0.018),
                            SizedBox(width: w * 0.008),
                            Text(
                              '$likesCount',
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.8),
                                fontSize: h * 0.014,
                                fontWeight: FontWeight.w500,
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
        );
      },
    );
  }

  Widget _buildShimmerGrid() {
    return GridView.builder(
      padding: const EdgeInsets.all(1),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 1.5,
        mainAxisSpacing: 1.5,
        childAspectRatio: 0.75,
      ),
      itemCount: 6,
      itemBuilder: (_, _) => const _ShimmerBox(
        width: double.infinity,
        height: double.infinity,
        borderRadius: 0,
      ),
    );
  }
}

// ────────────────────────────────────────────
// Empty State
// ────────────────────────────────────────────
class _EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final String buttonLabel;
  final IconData buttonIcon;
  final VoidCallback onTap;
  final Color color;
  final double w, h;

  const _EmptyState({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.buttonLabel,
    required this.buttonIcon,
    required this.onTap,
    required this.color,
    required this.w,
    required this.h,
  });

  @override
  Widget build(BuildContext context) {
    // Wrap in SingleChildScrollView so the empty-state never overflows when
    // the parent tab is short (small phones, landscape, split-screen). The
    // content fits 99% of devices without scrolling — this is just a safety
    // net to kill the "RenderFlex overflowed by N pixels" warning.
    return SingleChildScrollView(
      padding: EdgeInsets.symmetric(horizontal: w * 0.1, vertical: h * 0.04),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: EdgeInsets.all(w * 0.06),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color.withValues(alpha: 0.06),
            ),
            child: Icon(
              icon,
              color: color.withValues(alpha: 0.4),
              size: h * 0.055,
            ),
          ),
          SizedBox(height: h * 0.025),
          Text(
            title,
            style: TextStyle(
              fontSize: h * 0.022,
              fontWeight: FontWeight.w700,
              color: AppColors.navy,
            ),
          ),
          SizedBox(height: h * 0.01),
          Text(
            subtitle,
            style: TextStyle(
              fontSize: h * 0.017,
              color: AppColors.greyText,
            ),
            textAlign: TextAlign.center,
          ),
          SizedBox(height: h * 0.03),
          SizedBox(
            height: h * 0.058,
            child: FilledButton.icon(
              onPressed: onTap,
              icon: Icon(buttonIcon, size: h * 0.024),
              label: Text(
                buttonLabel,
                style: TextStyle(
                  fontSize: h * 0.017,
                  fontWeight: FontWeight.w700,
                ),
              ),
              style: FilledButton.styleFrom(
                backgroundColor: color,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                padding: EdgeInsets.symmetric(horizontal: w * 0.08),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ────────────────────────────────────────────
// Shimmer Loading Box
// ────────────────────────────────────────────
class _ShimmerBox extends StatefulWidget {
  final double width;
  final double height;
  final double borderRadius;

  const _ShimmerBox({
    required this.width,
    required this.height,
    this.borderRadius = 8,
  });

  @override
  State<_ShimmerBox> createState() => _ShimmerBoxState();
}

class _ShimmerBoxState extends State<_ShimmerBox>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _anim;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    )..repeat();
    _anim = Tween<double>(begin: -1.0, end: 2.0).animate(
      CurvedAnimation(parent: _ctrl, curve: Curves.easeInOutSine),
    );
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, _) {
        return Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(widget.borderRadius),
            gradient: LinearGradient(
              begin: Alignment.centerRight,
              end: Alignment.centerLeft,
              colors: [
                AppColors.navy.withValues(alpha: 0.06),
                AppColors.navy.withValues(alpha: 0.14),
                AppColors.navy.withValues(alpha: 0.06),
              ],
              stops: [
                (_anim.value - 0.3).clamp(0.0, 1.0),
                _anim.value.clamp(0.0, 1.0),
                (_anim.value + 0.3).clamp(0.0, 1.0),
              ],
            ),
          ),
        );
      },
    );
  }
}
