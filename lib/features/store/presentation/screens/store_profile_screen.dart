import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shoofha/core/api/upload_api.dart';
import 'package:shoofha/core/theme/app_colors.dart';
import 'package:shoofha/core/theme/design_system.dart';
import 'package:shoofha/core/widgets/premium_snackbar.dart';
import 'package:shoofha/core/widgets/shimmer_loading.dart';
import 'package:shoofha/core/api/store_api.dart';
import 'package:shoofha/core/api/product_api.dart';
import 'package:shoofha/core/api/reel_api.dart';
import 'package:shoofha/core/api/review_api.dart';
import 'package:shoofha/features/store/domain/store_models.dart';
import 'package:shoofha/core/auth/guest_guard.dart';
import 'package:shoofha/features/feed/application/feed_controller.dart';
import 'package:shoofha/features/social/application/reactions_controller.dart';
import 'package:shoofha/core/services/deep_link_service.dart';
import 'package:shoofha/core/localization/app_localizations.dart';
import 'package:shoofha/core/utils/currency_formatter.dart';

class StoreReview {
  final String id;
  final String userName;
  final double rating;
  final String comment;
  final String? videoUrl;

  StoreReview({
    required this.id,
    required this.userName,
    required this.rating,
    required this.comment,
    this.videoUrl,
  });

  factory StoreReview.fromJson(Map<String, dynamic> json) {
    return StoreReview(
      id: (json['id'] ?? '').toString(),
      userName: (json['user_name'] ?? json['user']?['name'] ?? 'مستخدم شوفها').toString(),
      rating: (json['rating'] as num?)?.toDouble() ?? 5.0,
      comment: (json['comment'] ?? '').toString(),
      videoUrl: json['video_url']?.toString(),
    );
  }
}

class StoreProfileScreen extends ConsumerStatefulWidget {
  final String storeId;
  const StoreProfileScreen({super.key, required this.storeId});
  @override
  ConsumerState<StoreProfileScreen> createState() => _StoreProfileScreenState();
}

class _StoreProfileScreenState extends ConsumerState<StoreProfileScreen>
    with TickerProviderStateMixin {
  StoreModel? store;
  List<StoreProduct> storeProducts = [];
  List<StoreReel> storeReels = [];
  List<StoreReview> storeReviews = [];
  int _tab = 0; // 0 = Boutique, 1 = Products, 2 = Reviews

  bool _isLoading = true;
  String? _error;

  late final AnimationController _bgController;
  late final AnimationController _headerController;
  late final Animation<double> _headerOpacity;
  late final AnimationController _bodyController;
  late final Animation<double> _bodyOpacity;
  late final Animation<Offset> _bodySlide;
  late final AnimationController _favBounceController;
  late final Animation<double> _favBounce;

  @override
  void initState() {
    super.initState();

    _bgController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 8),
    )..repeat(reverse: true);

    _headerController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _headerOpacity = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _headerController, curve: Curves.easeOut),
    );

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

    _favBounceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );
    _favBounce = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 1.0, end: 1.35), weight: 35),
      TweenSequenceItem(tween: Tween(begin: 1.35, end: 0.9), weight: 30),
      TweenSequenceItem(tween: Tween(begin: 0.9, end: 1.0), weight: 35),
    ]).animate(_favBounceController);

    _fetchStoreData();
  }

  Future<void> _fetchStoreData() async {
    try {
      setState(() {
        _isLoading = true;
        _error = null;
      });

      final storeResponse = await StoreApi.getStore(widget.storeId);
      final fetchedStore = StoreModel.fromApi(storeResponse);

      final productsResponse = await ProductApi.listProducts(storeId: widget.storeId);
      final productsList = (productsResponse['products'] as List<dynamic>?) ?? [];
      final fetchedProducts = productsList
          .map((p) => StoreProduct.fromApi(p as Map<String, dynamic>))
          .toList();

      final reelsResponse = await ReelApi.listReels(category: fetchedStore.category);
      final reelsList = (reelsResponse['reels'] as List<dynamic>?) ?? [];
      final fetchedReels = reelsList
          .map((r) => StoreReel.fromApi(r as Map<String, dynamic>))
          .toList();

      // Fetch reviews via ReviewApi
      List<StoreReview> fetchedReviews = [];
      try {
        final reviewsList = await ReviewApi.getStoreReviews(widget.storeId);
        fetchedReviews = reviewsList
            .map((r) => StoreReview.fromJson(r as Map<String, dynamic>))
            .toList();
      } catch (_) {
        // Safe empty reviews list on fail
      }

      if (!mounted) return;
      setState(() {
        store = fetchedStore;
        storeProducts = fetchedProducts;
        storeReels = fetchedReels;
        storeReviews = fetchedReviews;
        _isLoading = false;
      });

      _startEntrance();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _error = e.toString();
      });
    }
  }

  Future<void> _startEntrance() async {
    await Future<void>.delayed(const Duration(milliseconds: 100));
    if (!mounted) return;
    _headerController.forward();
    await Future<void>.delayed(const Duration(milliseconds: 250));
    if (!mounted) return;
    _bodyController.forward();
  }

  @override
  void dispose() {
    _bgController.dispose();
    _headerController.dispose();
    _bodyController.dispose();
    _favBounceController.dispose();
    super.dispose();
  }

  void _safeBack() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/app');
    }
  }

  void _contactStore() async {
    final ok = await requireLogin(context);
    if (!ok) return;
    final currentStore = store;
    if (currentStore == null) return;
    context.push('/chat/${currentStore.id}?name=${Uri.encodeComponent(currentStore.name)}');
  }

  void _toggleFollow(bool currentlyFollowing) async {
    final ok = await requireLogin(context);
    if (!ok) return;
    final s = store;
    if (s == null) return;

    final controller = ref.read(feedControllerProvider.notifier);
    final current = ref.read(feedControllerProvider).followingStoreIds;
    final next = List<String>.from(current);
    if (currentlyFollowing) {
      next.remove(s.id);
      controller.setFollowingStores(next);
      PremiumSnackBar.show(context, message: 'تم إلغاء متابعة ${s.name} ❌', type: SnackBarType.info);
    } else {
      next.add(s.id);
      controller.setFollowingStores(next);
      PremiumSnackBar.show(context, message: 'أنت تتابع ${s.name} الآن 🎉', type: SnackBarType.success);
    }
    HapticFeedback.mediumImpact();
  }

  void _toggleFavorite(bool currentlyFavorite) async {
    final ok = await requireLogin(context);
    if (!ok) return;
    final s = store;
    if (s == null) return;

    ref.read(reactionsControllerProvider.notifier).toggleFavoriteStore(s.id);
    _favBounceController.forward(from: 0.0);
    HapticFeedback.mediumImpact();
  }

  void _openProduct(StoreProduct p) {
    context.push('/product/${p.id}');
  }

  void _openReels(List<StoreReel> reels, int initialIndex) {
    final s = store;
    if (s == null) return;
    context.push('/store/${s.id}/reels?i=$initialIndex');
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(
        backgroundColor: DesignSystem.backgroundDeepVelvet,
        body: Center(
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                ShimmerBox(width: 80, height: 80, borderRadius: 999),
                SizedBox(height: 16),
                ShimmerBox(width: 140, height: 20),
                SizedBox(height: 24),
                ShimmerBox(width: double.infinity, height: 60),
              ],
            ),
          ),
        ),
      );
    }

    if (_error != null || store == null) {
      return Scaffold(
        backgroundColor: DesignSystem.backgroundDeepVelvet,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white),
            onPressed: _safeBack,
          ),
        ),
        body: PremiumStatusView(
          icon: Icons.error_outline_rounded,
          iconColor: Colors.redAccent,
          title: 'فشل تحميل المتجر',
          desc: 'عذراً، حدث خطأ أثناء جلب بيانات البوتيك.',
          actionLabel: 'إعادة المحاولة',
          onAction: _fetchStoreData,
        ),
      );
    }

    final theme = Theme.of(context);
    final loc = AppLocalizations.of(context);

    final currentStore = store!;
    final isFollowing = ref.watch(feedControllerProvider.select((s) => s.followingStoreIds.contains(currentStore.id)));
    final isFavorite = ref.watch(reactionsControllerProvider.select((s) => s.favoriteStoreIds.contains(currentStore.id)));

    return Directionality(
      textDirection: loc.isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        backgroundColor: DesignSystem.backgroundDeepVelvet,
        body: Stack(
          children: [
            // 1. Dynamic background
            Positioned.fill(
              child: AnimatedBuilder(
                animation: _bgController,
                builder: (_, _) => CustomPaint(
                  painter: _StoreBgPainter(
                    progress: _bgController.value,
                    brightness: theme.brightness,
                    storeColor: currentStore.color,
                  ),
                ),
              ),
            ),

            SafeArea(
              child: Column(
                children: [
                  // 2. Custom header bar
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white, size: 20),
                          onPressed: _safeBack,
                        ),
                        Row(
                          children: [
                            ScaleTransition(
                              scale: _favBounce,
                              child: IconButton(
                                icon: Icon(
                                  isFavorite ? Icons.star_rounded : Icons.star_border_rounded,
                                  color: isFavorite ? Colors.amber : Colors.white,
                                  size: 24,
                                ),
                                onPressed: () => _toggleFavorite(isFavorite),
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.ios_share_rounded, color: Colors.white, size: 20),
                              onPressed: () {
                                DeepLinkService.shareStore(
                                  storeId: currentStore.id,
                                  storeName: currentStore.name,
                                  category: currentStore.category,
                                );
                              },
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  // 3. Store Identity Header Card
                  FadeTransition(
                    opacity: _headerOpacity,
                    child: GlassContainer(
                      padding: const EdgeInsets.all(16),
                      borderRadius: BorderRadius.circular(24),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              Hero(
                                tag: 'store-hero-${widget.storeId}',
                                child: Container(
                                  width: 60,
                                  height: 60,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    gradient: LinearGradient(
                                      colors: [currentStore.color, AppColors.purple],
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                    ),
                                    border: Border.all(color: Colors.white24, width: 2),
                                    boxShadow: [
                                      BoxShadow(color: currentStore.color.withValues(alpha: 0.25), blurRadius: 10),
                                    ],
                                  ),
                                  alignment: Alignment.center,
                                  child: Text(
                                    currentStore.name.isNotEmpty ? currentStore.name[0].toUpperCase() : '?',
                                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 22),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Text(
                                          currentStore.name,
                                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16, fontFamily: 'Cairo'),
                                        ),
                                        if (currentStore.isVerified) ...[
                                          const SizedBox(width: 6),
                                          const Icon(Icons.verified_rounded, color: Colors.blueAccent, size: 16),
                                        ],
                                      ],
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      'بوتيك الموضة • ${loc.tr(currentStore.category)}',
                                      style: const TextStyle(color: Colors.white38, fontSize: 11, fontFamily: 'Cairo'),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceAround,
                            children: [
                              _buildMetric(currentStore.rating.toStringAsFixed(1), '★ تقييم البوتيك'),
                              _buildMetric(currentStore.distanceKm > 0 ? '${currentStore.distanceKm.toStringAsFixed(1)} كم' : 'قريب', '📍 المسافة'),
                              _buildMetric(isFollowing ? 'متابع ✓' : 'متابعة', '👤 الحالة', highlight: !isFollowing),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),

                  // 4. Cupertino Glass Tab Switcher
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    child: _Tabs(
                      current: _tab,
                      onChanged: (i) => setState(() => _tab = i),
                    ),
                  ),

                  // 5. Tab Content Frame
                  Expanded(
                    child: SlideTransition(
                      position: _bodySlide,
                      child: FadeTransition(
                        opacity: _bodyOpacity,
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 200),
                          child: _buildTabContent(),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // 6. Floating Action Bottom Dock (Padding-safe)
            Positioned(
              bottom: 24,
              left: 24,
              right: 24,
              child: Row(
                children: [
                  Expanded(
                    child: PremiumButton(
                      label: isFollowing ? 'متابع البوتيك ✓' : 'متابعة البوتيك',
                      onTap: () => _toggleFollow(isFollowing),
                    ),
                  ),
                  const SizedBox(width: 14),
                  FloatingActionButton(
                    onPressed: _contactStore,
                    backgroundColor: AppColors.purple,
                    child: const Icon(Icons.chat_bubble_outline_rounded, color: Colors.white),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMetric(String value, String label, {bool highlight = false}) {
    return Column(
      children: [
        Text(
          value,
          style: TextStyle(
            color: highlight ? AppColors.teal : Colors.white,
            fontWeight: FontWeight.bold,
            fontSize: 14,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: const TextStyle(color: Colors.white38, fontSize: 10, fontFamily: 'Cairo'),
        ),
      ],
    );
  }

  Widget _buildTabContent() {
    switch (_tab) {
      case 0:
        return _buildBoutiqueTab();
      case 1:
        return _buildProductsTab();
      case 2:
        return _buildReviewsTab();
      default:
        return const SizedBox.shrink();
    }
  }

  // Curated Luxury Boutique view
  Widget _buildBoutiqueTab() {
    return ListView(
      // Padding bottom 120.0 prevents floating dock overlap on small screens
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
      children: [
        // Shop Stories Row
        if (storeReels.isNotEmpty) ...[
          const Text('فيديو البوتيك وعروض الموضة:', style: TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.bold, fontFamily: 'Cairo')),
          const SizedBox(height: 10),
          SizedBox(
            height: 94,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              itemCount: storeReels.length,
              itemBuilder: (context, index) {
                final reel = storeReels[index];
                return GestureDetector(
                  onTap: () => _openReels(storeReels, index),
                  child: Container(
                    margin: const EdgeInsets.only(left: 14),
                    child: Column(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(3),
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LinearGradient(
                              colors: [AppColors.teal, AppColors.purple],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                          ),
                          child: CircleAvatar(
                            radius: 28,
                            backgroundColor: reel.thumbColor,
                            child: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 28),
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Text('عروض حية', style: TextStyle(color: Colors.white60, fontSize: 9.5, fontFamily: 'Cairo')),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 18),
        ],

        // About & Details
        const Text('قصة البوتيك:', style: TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.bold, fontFamily: 'Cairo')),
        const SizedBox(height: 6),
        Text(
          store!.description ?? 'متجر أنيق يقدم أفضل العروض المواكبة لخطوط الموضة والأناقة العالمية.',
          style: const TextStyle(color: Colors.white38, fontSize: 11.5, height: 1.5, fontFamily: 'Cairo'),
        ),
        const SizedBox(height: 20),

        // Amenities
        if (store!.tags.isNotEmpty) ...[
          const Text('مزايا البوتيك:', style: TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.bold, fontFamily: 'Cairo')),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: store!.tags.map((tag) {
              return Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.02),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.white10),
                ),
                child: Text(
                  tag,
                  style: const TextStyle(color: Colors.white60, fontSize: 10, fontFamily: 'Cairo'),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 20),
        ],

        // Secure Branch Location Card
        const Text('عنوان الفرع:', style: TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.bold, fontFamily: 'Cairo')),
        const SizedBox(height: 8),
        GlassContainer(
          padding: const EdgeInsets.all(14),
          borderRadius: BorderRadius.circular(16),
          child: Row(
            children: [
              const Icon(Icons.location_on_rounded, color: AppColors.teal, size: 24),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('موقع المتجر الجغرافي', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12, fontFamily: 'Cairo')),
                    const SizedBox(height: 2),
                    Text(
                      store!.latitude != null && store!.longitude != null
                          ? 'إحداثيات الفرع: ${store!.latitude!.toStringAsFixed(4)}, ${store!.longitude!.toStringAsFixed(4)}'
                          : 'العنوان مسجل لدى شوفها',
                      style: const TextStyle(color: Colors.white38, fontSize: 10, fontFamily: 'Cairo'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // Premium Products Grid View
  Widget _buildProductsTab() {
    if (storeProducts.isEmpty) {
      return const PremiumStatusView(
        icon: Icons.grid_off_rounded,
        iconColor: Colors.white38,
        title: 'لا منتجات بعد',
        desc: 'لم يقم هذا البوتيك برفع أي منتجات للتسوق حالياً.',
      );
    }

    return GridView.builder(
      // Padding bottom 120.0 prevents floating dock overlap on small screens
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        childAspectRatio: 0.78,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
      ),
      itemCount: storeProducts.length,
      itemBuilder: (context, index) {
        final prod = storeProducts[index];
        final hasDiscount = prod.discountPrice != null && prod.discountPrice! > 0 && prod.discountPrice! < prod.price;
        final hasImg = prod.imageUrl != null && prod.imageUrl!.isNotEmpty;

        return GestureDetector(
          onTap: () => _openProduct(prod),
          child: Container(
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.01),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Real Product Image with cached network
                Expanded(
                  child: ClipRRect(
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(17)),
                    child: hasImg
                        ? Image.network(
                            UploadApi.fullUrl(prod.imageUrl!),
                            fit: BoxFit.cover,
                            width: double.infinity,
                            errorBuilder: (context, error, stackTrace) => _productImagePlaceholder(prod),
                          )
                        : _productImagePlaceholder(prod),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        prod.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 11, fontFamily: 'Cairo'),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Text(
                            CurrencyFormatter.format(hasDiscount ? prod.discountPrice! : prod.price),
                            style: const TextStyle(color: AppColors.teal, fontWeight: FontWeight.bold, fontSize: 11),
                          ),
                          if (hasDiscount) ...[
                            const SizedBox(width: 6),
                            Text(
                              CurrencyFormatter.format(prod.price),
                              style: const TextStyle(color: Colors.white30, decoration: TextDecoration.lineThrough, fontSize: 9.5),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _productImagePlaceholder(StoreProduct prod) {
    return Container(
      width: double.infinity,
      height: double.infinity,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [prod.color.withValues(alpha: 0.4), prod.color.withValues(alpha: 0.1)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Center(
        child: Icon(Icons.shopping_bag_outlined, color: prod.color, size: 28),
      ),
    );
  }

  // Active reviews tab loaded via ReviewApi
  Widget _buildReviewsTab() {
    if (storeReviews.isEmpty) {
      return const PremiumStatusView(
        icon: Icons.star_border_rounded,
        iconColor: Colors.white38,
        title: 'لا تقييمات بعد',
        desc: 'لا توجد تقييمات مسجلة لهذا البوتيك حالياً.',
      );
    }

    return ListView.builder(
      // Padding bottom 120.0 prevents floating dock overlap on small screens
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
      itemCount: storeReviews.length,
      itemBuilder: (context, index) {
        final rev = storeReviews[index];
        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.02),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white10),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(rev.userName, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12, fontFamily: 'Cairo')),
                  Row(
                    children: List.generate(5, (i) => Icon(Icons.star_rounded, color: i < rev.rating ? Colors.amber : Colors.white10, size: 14)),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(rev.comment, style: const TextStyle(color: Colors.white38, fontSize: 11, fontFamily: 'Cairo', height: 1.5)),
            ],
          ),
        );
      },
    );
  }
}

class _Tabs extends StatelessWidget {
  final int current;
  final ValueChanged<int> onChanged;
  const _Tabs({required this.current, required this.onChanged});
  @override
  Widget build(BuildContext context) {
    final tabs = ['البوتيك', 'المنتجات', 'التقييمات'];
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: List.generate(tabs.length, (i) {
          final sel = current == i;
          return Expanded(
            child: GestureDetector(
              onTap: () {
                HapticFeedback.selectionClick();
                onChanged(i);
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: BoxDecoration(
                  color: sel ? Colors.white.withValues(alpha: 0.05) : Colors.transparent,
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(color: sel ? Colors.white10 : Colors.transparent),
                ),
                alignment: Alignment.center,
                child: Text(
                  tabs[i],
                  style: TextStyle(
                    color: sel ? Colors.white : Colors.white38,
                    fontWeight: sel ? FontWeight.bold : FontWeight.normal,
                    fontSize: 12,
                    fontFamily: 'Cairo',
                  ),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }
}

class _StoreBgPainter extends CustomPainter {
  final double progress;
  final Brightness brightness;
  final Color storeColor;
  _StoreBgPainter({
    required this.progress,
    required this.brightness,
    required this.storeColor,
  });
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    canvas.drawRect(
      Rect.fromLTWH(0, 0, w, h),
      Paint()..color = DesignSystem.backgroundDeepVelvet,
    );
    final bx = w * (0.8 + sin(progress * pi) * 0.06);
    final by = h * (0.03 + sin(progress * pi * 0.6) * 0.02);
    canvas.drawCircle(
      Offset(bx, by),
      w * 0.35,
      Paint()
        ..shader = RadialGradient(
          colors: [
            storeColor.withValues(alpha: 0.06),
            Colors.transparent,
          ],
        ).createShader(
          Rect.fromCircle(center: Offset(bx, by), radius: w * 0.35),
        ),
    );
  }

  @override
  bool shouldRepaint(covariant _StoreBgPainter o) =>
      o.progress != progress || o.brightness != brightness;
}
