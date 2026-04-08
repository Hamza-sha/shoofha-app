// ignore_for_file: deprecated_member_use

import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:shoofha/core/theme/app_colors.dart';
import 'package:shoofha/features/store/domain/store_models.dart';
import 'package:shoofha/core/auth/guest_guard.dart';
import 'package:shoofha/features/main_shell/presentation/main_shell.dart';
import 'package:shoofha/features/feed/application/feed_controller.dart';
import 'package:shoofha/features/social/application/reactions_controller.dart';

class StoreProfileScreen extends ConsumerStatefulWidget {
  final String storeId;
  const StoreProfileScreen({super.key, required this.storeId});
  @override
  ConsumerState<StoreProfileScreen> createState() => _StoreProfileScreenState();
}

class _StoreProfileScreenState extends ConsumerState<StoreProfileScreen>
    with TickerProviderStateMixin {
  late StoreModel store;
  late List<StoreProduct> storeProducts;
  late List<StoreReel> storeReels;
  int _tab = 0;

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
    store = kStores.firstWhere(
      (s) => s.id == widget.storeId,
      orElse: () => kStores.first,
    );
    storeProducts = kStoreProducts.where((p) => p.storeId == store.id).toList();
    storeReels = kStoreReels.where((r) => r.storeId == store.id).toList();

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
    _bodyOpacity = Tween<double>(
      begin: 0.0,
      end: 1.0,
    ).animate(CurvedAnimation(parent: _bodyController, curve: Curves.easeOut));
    _bodySlide = Tween<Offset>(begin: const Offset(0, 0.04), end: Offset.zero)
        .animate(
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

    _startEntrance();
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
    final r = GoRouter.of(context);
    if (r.canPop()) {
      r.pop();
    } else {
      MainShellTabs.goHome();
      context.go('/app');
    }
  }

  Future<void> _toggleFav() async {
    final ok = await requireLogin(context);
    if (!ok || !mounted) return;
    HapticFeedback.lightImpact();
    _favBounceController.forward(from: 0.0);
    ref
        .read(reactionsControllerProvider.notifier)
        .toggleFavoriteStore(store.id);
    final isFav = ref
        .read(reactionsControllerProvider)
        .favoriteStoreIds
        .contains(store.id);
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(isFav ? 'تمت الإضافة للمفضلة ❤️' : 'تمت الإزالة'),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  Future<void> _toggleFollow(bool isFollowing) async {
    final ok = await requireLogin(context);
    if (!ok || !mounted) return;
    HapticFeedback.lightImpact();
    final next = {...ref.read(feedControllerProvider).followingStoreIds};
    isFollowing ? next.remove(store.id) : next.add(store.id);
    ref.read(feedControllerProvider.notifier).setFollowingStores(next);
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(isFollowing ? 'تم إلغاء المتابعة' : 'تمت المتابعة ✅'),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(milliseconds: 900),
        ),
      );
  }

  Future<void> _contactStore() async {
    final ok = await requireLogin(context);
    if (!ok || !mounted) return;
    context.pushNamed('chat', pathParameters: {'id': store.id});
  }

  void _openProduct(StoreProduct p) =>
      context.pushNamed('product', pathParameters: {'id': p.id});
  void _openReels(int i) {
    if (storeReels.isEmpty) return;
    context.pushNamed(
      'store-reels',
      pathParameters: {'id': store.id},
      queryParameters: {'i': '$i'},
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isLight = theme.brightness == Brightness.light;
    final size = MediaQuery.sizeOf(context);
    final w = size.width;
    final h = size.height;
    final px = w * 0.05;

    final isFollowing = ref.watch(
      feedControllerProvider.select(
        (s) => s.followingStoreIds.contains(store.id),
      ),
    );
    final isFavorite = ref.watch(
      reactionsControllerProvider.select(
        (s) => s.favoriteStoreIds.contains(store.id),
      ),
    );

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: cs.surface,
        body: Stack(
          children: [
            // خلفية ديناميكية
            Positioned.fill(
              child: AnimatedBuilder(
                animation: _bgController,
                builder: (_, __) => CustomPaint(
                  painter: _StoreBgPainter(
                    progress: _bgController.value,
                    brightness: theme.brightness,
                    storeColor: store.color,
                  ),
                ),
              ),
            ),

            SafeArea(
              child: Column(
                children: [
                  // ====== الهيدر ======
                  FadeTransition(
                    opacity: _headerOpacity,
                    child: Container(
                      width: double.infinity,
                      padding: EdgeInsets.fromLTRB(
                        px,
                        h * 0.015,
                        px,
                        h * 0.025,
                      ),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            store.color.withOpacity(0.9),
                            AppColors.navy,
                          ],
                          begin: Alignment.topRight,
                          end: Alignment.bottomLeft,
                        ),
                      ),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              _IconBtn(
                                icon: Icons.arrow_back_ios_new_rounded,
                                onTap: _safeBack,
                              ),
                              const Spacer(),
                              _IconBtn(
                                icon: Icons.ios_share_rounded,
                                onTap: () {
                                  ScaffoldMessenger.of(context)
                                    ..clearSnackBars()
                                    ..showSnackBar(
                                      const SnackBar(
                                        content: Text(
                                          'قريباً: مشاركة المتجر 🔗',
                                        ),
                                      ),
                                    );
                                },
                              ),
                            ],
                          ),
                          SizedBox(height: h * 0.02),
                          Row(
                            children: [
                              Container(
                                width: h * 0.07,
                                height: h * 0.07,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: Colors.white.withOpacity(0.12),
                                  border: Border.all(
                                    color: Colors.white.withOpacity(0.3),
                                    width: 1.5,
                                  ),
                                ),
                                alignment: Alignment.center,
                                child: Text(
                                  store.name.isNotEmpty ? store.name[0] : '?',
                                  style: theme.textTheme.headlineSmall
                                      ?.copyWith(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w800,
                                      ),
                                ),
                              ),
                              SizedBox(width: w * 0.035),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      store.name,
                                      style: theme.textTheme.titleMedium
                                          ?.copyWith(
                                            color: Colors.white,
                                            fontWeight: FontWeight.w800,
                                          ),
                                    ),
                                    SizedBox(height: h * 0.003),
                                    Text(
                                      store.category,
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            color: Colors.white.withOpacity(
                                              0.75,
                                            ),
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                              AnimatedBuilder(
                                animation: _favBounceController,
                                builder: (_, child) => Transform.scale(
                                  scale: _favBounce.value,
                                  child: child,
                                ),
                                child: GestureDetector(
                                  onTap: _toggleFav,
                                  child: Container(
                                    padding: EdgeInsets.all(h * 0.01),
                                    decoration: BoxDecoration(
                                      color: Colors.black.withOpacity(0.25),
                                      shape: BoxShape.circle,
                                    ),
                                    child: AnimatedSwitcher(
                                      duration: const Duration(
                                        milliseconds: 200,
                                      ),
                                      transitionBuilder: (c, a) =>
                                          ScaleTransition(scale: a, child: c),
                                      child: Icon(
                                        isFavorite
                                            ? Icons.favorite
                                            : Icons.favorite_border_rounded,
                                        key: ValueKey(isFavorite),
                                        color: isFavorite
                                            ? Colors.redAccent
                                            : Colors.white,
                                        size: h * 0.026,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),

                  // ====== المحتوى ======
                  Expanded(
                    child: SlideTransition(
                      position: _bodySlide,
                      child: FadeTransition(
                        opacity: _bodyOpacity,
                        child: ListView(
                          padding: EdgeInsets.fromLTRB(
                            px,
                            h * 0.02,
                            px,
                            h * 0.03,
                          ),
                          children: [
                            Row(
                              children: [
                                _Stat(
                                  icon: Icons.star_rounded,
                                  label: store.rating.toStringAsFixed(1),
                                  sub: 'التقييم',
                                  color: Colors.amber,
                                ),
                                SizedBox(width: w * 0.025),
                                _Stat(
                                  icon: Icons.location_on_outlined,
                                  label:
                                      '${store.distanceKm.toStringAsFixed(1)} كم',
                                  sub: 'المسافة',
                                  color: AppColors.teal,
                                ),
                                SizedBox(width: w * 0.025),
                                _Stat(
                                  icon: Icons.access_time_rounded,
                                  label: 'مفتوح',
                                  sub: 'الآن',
                                  color: AppColors.orange,
                                ),
                              ],
                            ),
                            SizedBox(height: h * 0.02),
                            Row(
                              children: [
                                Expanded(
                                  child: _ActionBtn(
                                    label: isFollowing ? 'متابَع ✓' : 'متابعة',
                                    filled: true,
                                    color: isFollowing
                                        ? AppColors.teal
                                        : AppColors.navy,
                                    onTap: () => _toggleFollow(isFollowing),
                                  ),
                                ),
                                SizedBox(width: w * 0.025),
                                Expanded(
                                  child: _ActionBtn(
                                    label: 'تواصل',
                                    filled: false,
                                    icon: Icons.chat_bubble_outline_rounded,
                                    onTap: _contactStore,
                                  ),
                                ),
                              ],
                            ),
                            SizedBox(height: h * 0.025),
                            Text(
                              'عن المتجر',
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            SizedBox(height: h * 0.008),
                            Text(
                              'متجر ${store.category} يقدم عروض وخدمات مميزة. يمكنك إضافة وصف حقيقي من لوحة التاجر لاحقاً.',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                height: 1.5,
                                color: cs.onSurface.withOpacity(0.65),
                              ),
                            ),
                            SizedBox(height: h * 0.012),
                            Wrap(
                              spacing: w * 0.02,
                              runSpacing: h * 0.008,
                              children:
                                  [
                                        'جلسات مريحة',
                                        'مناسب للعمل',
                                        'Wi-Fi',
                                        'إنترنت سريع',
                                      ]
                                      .map(
                                        (t) => Container(
                                          padding: EdgeInsets.symmetric(
                                            horizontal: w * 0.03,
                                            vertical: h * 0.006,
                                          ),
                                          decoration: BoxDecoration(
                                            color: AppColors.teal.withOpacity(
                                              isLight ? 0.06 : 0.1,
                                            ),
                                            borderRadius: BorderRadius.circular(
                                              h * 0.012,
                                            ),
                                            border: Border.all(
                                              color: AppColors.teal.withOpacity(
                                                0.1,
                                              ),
                                            ),
                                          ),
                                          child: Text(
                                            t,
                                            style: theme.textTheme.bodySmall
                                                ?.copyWith(
                                                  color: AppColors.teal,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                          ),
                                        ),
                                      )
                                      .toList(),
                            ),
                            SizedBox(height: h * 0.025),
                            _Tabs(
                              current: _tab,
                              onChanged: (i) => setState(() => _tab = i),
                            ),
                            SizedBox(height: h * 0.015),
                            AnimatedSwitcher(
                              duration: const Duration(milliseconds: 250),
                              switchInCurve: Curves.easeOut,
                              child: _tab == 0
                                  ? _ReelsGrid(
                                      key: const ValueKey(0),
                                      reels: storeReels,
                                      onOpen: _openReels,
                                    )
                                  : _tab == 1
                                  ? _Products(
                                      key: const ValueKey(1),
                                      products: storeProducts,
                                      onTap: _openProduct,
                                    )
                                  : _Reviews(key: const ValueKey(2)),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ================================================================

class _IconBtn extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  const _IconBtn({required this.icon, required this.onTap});
  @override
  Widget build(BuildContext context) {
    final h = MediaQuery.sizeOf(context).height;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.all(h * 0.01),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.12),
          borderRadius: BorderRadius.circular(h * 0.012),
        ),
        child: Icon(icon, color: Colors.white, size: h * 0.022),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  final IconData icon;
  final String label, sub;
  final Color color;
  const _Stat({
    required this.icon,
    required this.label,
    required this.sub,
    required this.color,
  });
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isLight = theme.brightness == Brightness.light;
    final h = MediaQuery.sizeOf(context).height;
    final w = MediaQuery.sizeOf(context).width;
    return Expanded(
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: w * 0.02,
          vertical: h * 0.012,
        ),
        decoration: BoxDecoration(
          color: isLight
              ? theme.cardColor
              : cs.surfaceContainerHighest.withOpacity(0.1),
          borderRadius: BorderRadius.circular(h * 0.016),
          border: Border.all(color: cs.outline.withOpacity(0.06)),
        ),
        child: Row(
          children: [
            Container(
              padding: EdgeInsets.all(h * 0.006),
              decoration: BoxDecoration(
                color: color.withOpacity(0.1),
                borderRadius: BorderRadius.circular(h * 0.008),
              ),
              child: Icon(icon, size: h * 0.018, color: color),
            ),
            SizedBox(width: w * 0.015),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    sub,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: cs.onSurface.withOpacity(0.45),
                      fontSize: h * 0.012,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ActionBtn extends StatefulWidget {
  final String label;
  final bool filled;
  final Color? color;
  final IconData? icon;
  final VoidCallback onTap;
  const _ActionBtn({
    required this.label,
    required this.filled,
    this.color,
    this.icon,
    required this.onTap,
  });
  @override
  State<_ActionBtn> createState() => _ActionBtnState();
}

class _ActionBtnState extends State<_ActionBtn> {
  double _scale = 1.0;
  @override
  Widget build(BuildContext context) {
    final h = MediaQuery.sizeOf(context).height;
    final w = MediaQuery.sizeOf(context).width;
    final theme = Theme.of(context);
    return GestureDetector(
      onTapDown: (_) => setState(() => _scale = 0.96),
      onTapUp: (_) => setState(() => _scale = 1.0),
      onTapCancel: () => setState(() => _scale = 1.0),
      onTap: () {
        HapticFeedback.lightImpact();
        widget.onTap();
      },
      child: AnimatedScale(
        scale: _scale,
        duration: const Duration(milliseconds: 100),
        child: Container(
          height: h * 0.052,
          decoration: BoxDecoration(
            color: widget.filled
                ? (widget.color ?? AppColors.navy)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(h * 0.016),
            border: widget.filled
                ? null
                : Border.all(color: AppColors.navy.withOpacity(0.3)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (widget.icon != null) ...[
                Icon(
                  widget.icon,
                  size: h * 0.02,
                  color: widget.filled ? Colors.white : AppColors.navy,
                ),
                SizedBox(width: w * 0.015),
              ],
              Text(
                widget.label,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: widget.filled ? Colors.white : AppColors.navy,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Tabs extends StatelessWidget {
  final int current;
  final ValueChanged<int> onChanged;
  const _Tabs({required this.current, required this.onChanged});
  @override
  Widget build(BuildContext context) {
    final h = MediaQuery.sizeOf(context).height;
    final cs = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final isLight = theme.brightness == Brightness.light;
    final tabs = ['ريلز', 'المنتجات', 'التقييمات'];
    return Container(
      padding: EdgeInsets.all(h * 0.004),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest.withOpacity(isLight ? 0.35 : 0.08),
        borderRadius: BorderRadius.circular(h * 0.016),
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
                padding: EdgeInsets.symmetric(vertical: h * 0.009),
                decoration: BoxDecoration(
                  color: sel ? AppColors.teal : Colors.transparent,
                  borderRadius: BorderRadius.circular(h * 0.013),
                ),
                child: Center(
                  child: Text(
                    tabs[i],
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: sel ? Colors.white : cs.onSurface.withOpacity(0.6),
                      fontWeight: sel ? FontWeight.w700 : FontWeight.w500,
                    ),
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

class _ReelsGrid extends StatelessWidget {
  final List<StoreReel> reels;
  final ValueChanged<int> onOpen;
  const _ReelsGrid({super.key, required this.reels, required this.onOpen});
  @override
  Widget build(BuildContext context) {
    final h = MediaQuery.sizeOf(context).height;
    final w = MediaQuery.sizeOf(context).width;
    if (reels.isEmpty)
      return _Empty(
        icon: Icons.videocam_off_outlined,
        text: 'لا يوجد ريلز حالياً',
      );
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: reels.length,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: w >= 900 ? 4 : 3,
        crossAxisSpacing: w * 0.015,
        mainAxisSpacing: w * 0.015,
        childAspectRatio: 0.85,
      ),
      itemBuilder: (_, i) {
        final r = reels[i];
        return GestureDetector(
          onTap: () => onOpen(i),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(h * 0.016),
            child: Stack(
              fit: StackFit.expand,
              children: [
                Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topRight,
                      end: Alignment.bottomLeft,
                      colors: [
                        r.thumbColor.withOpacity(0.9),
                        r.thumbColor.withOpacity(0.5),
                      ],
                    ),
                  ),
                ),
                Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.transparent,
                        Colors.black.withOpacity(0.5),
                      ],
                    ),
                  ),
                ),
                Positioned(
                  top: h * 0.008,
                  right: w * 0.015,
                  child: Icon(
                    Icons.play_circle_fill_rounded,
                    color: Colors.white.withOpacity(0.7),
                    size: h * 0.02,
                  ),
                ),
                Positioned(
                  bottom: h * 0.008,
                  left: w * 0.015,
                  right: w * 0.015,
                  child: Text(
                    r.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      height: 1.2,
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
}

class _Products extends StatelessWidget {
  final List<StoreProduct> products;
  final ValueChanged<StoreProduct> onTap;
  const _Products({super.key, required this.products, required this.onTap});
  @override
  Widget build(BuildContext context) {
    final h = MediaQuery.sizeOf(context).height;
    final w = MediaQuery.sizeOf(context).width;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    if (products.isEmpty)
      return _Empty(
        icon: Icons.inventory_2_outlined,
        text: 'لا يوجد منتجات حالياً',
      );
    return Column(
      children: products
          .map(
            (p) => Padding(
              padding: EdgeInsets.only(bottom: h * 0.01),
              child: InkWell(
                borderRadius: BorderRadius.circular(h * 0.016),
                onTap: () => onTap(p),
                child: Container(
                  padding: EdgeInsets.all(w * 0.035),
                  decoration: BoxDecoration(
                    color: theme.cardColor,
                    borderRadius: BorderRadius.circular(h * 0.016),
                    border: Border.all(color: cs.outline.withOpacity(0.06)),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: h * 0.055,
                        height: h * 0.055,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(
                            colors: [
                              p.color.withOpacity(0.85),
                              p.color.withOpacity(0.5),
                            ],
                          ),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          p.name.isNotEmpty ? p.name[0] : '?',
                          style: theme.textTheme.bodyLarge?.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      SizedBox(width: w * 0.03),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              p.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            SizedBox(height: h * 0.003),
                            Text(
                              p.description,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: cs.onSurface.withOpacity(0.5),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        '${p.price.toStringAsFixed(2)} د.أ',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: AppColors.teal,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          )
          .toList(),
    );
  }
}

class _Reviews extends StatelessWidget {
  const _Reviews({super.key});
  @override
  Widget build(BuildContext context) {
    final h = MediaQuery.sizeOf(context).height;
    final w = MediaQuery.sizeOf(context).width;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final reviews = [
      (
        'أحمد خالد',
        4.8,
        'مكان رائع والقهوة ممتازة، الجو هادئ ومناسب للشغل.',
        'قبل أسبوع',
      ),
      (
        'سارة محمد',
        4.5,
        'الخدمة لطيفة جداً، بس في بعض الأوقات بيكون مزدحم.',
        'قبل 3 أيام',
      ),
    ];
    return Column(
      children: reviews
          .map(
            (r) => Padding(
              padding: EdgeInsets.only(bottom: h * 0.01),
              child: Container(
                padding: EdgeInsets.all(w * 0.035),
                decoration: BoxDecoration(
                  color: theme.cardColor,
                  borderRadius: BorderRadius.circular(h * 0.016),
                  border: Border.all(color: cs.outline.withOpacity(0.06)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        CircleAvatar(
                          radius: h * 0.018,
                          backgroundColor: AppColors.teal.withOpacity(0.1),
                          child: Text(
                            r.$1[0],
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: AppColors.teal,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        SizedBox(width: w * 0.02),
                        Expanded(
                          child: Text(
                            r.$1,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        Icon(
                          Icons.star_rounded,
                          color: Colors.amber,
                          size: h * 0.018,
                        ),
                        SizedBox(width: w * 0.005),
                        Text(
                          r.$2.toStringAsFixed(1),
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: h * 0.008),
                    Text(
                      r.$3,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: cs.onSurface.withOpacity(0.65),
                        height: 1.4,
                      ),
                    ),
                    SizedBox(height: h * 0.005),
                    Text(
                      r.$4,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: cs.onSurface.withOpacity(0.35),
                        fontSize: h * 0.012,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          )
          .toList(),
    );
  }
}

class _Empty extends StatelessWidget {
  final IconData icon;
  final String text;
  const _Empty({required this.icon, required this.text});
  @override
  Widget build(BuildContext context) {
    final h = MediaQuery.sizeOf(context).height;
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.symmetric(vertical: h * 0.05),
      child: Column(
        children: [
          Icon(icon, size: h * 0.05, color: cs.onSurface.withOpacity(0.2)),
          SizedBox(height: h * 0.012),
          Text(
            text,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: cs.onSurface.withOpacity(0.4),
            ),
          ),
        ],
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
    final isLight = brightness == Brightness.light;
    final w = size.width;
    final h = size.height;
    canvas.drawRect(
      Rect.fromLTWH(0, 0, w, h),
      Paint()..color = isLight ? Colors.white : const Color(0xFF050816),
    );
    final bx = w * (0.8 + sin(progress * pi) * 0.06);
    final by = h * (0.03 + sin(progress * pi * 0.6) * 0.02);
    canvas.drawCircle(
      Offset(bx, by),
      w * 0.35,
      Paint()
        ..shader =
            RadialGradient(
              colors: [
                storeColor.withOpacity(isLight ? 0.04 : 0.07),
                Colors.transparent,
              ],
            ).createShader(
              Rect.fromCircle(center: Offset(bx, by), radius: w * 0.35),
            ),
    );
    final b2x = w * (0.15 + cos(progress * pi * 0.5) * 0.04);
    final b2y = h * (0.55 + sin(progress * pi * 0.3) * 0.03);
    canvas.drawCircle(
      Offset(b2x, b2y),
      w * 0.3,
      Paint()
        ..shader =
            RadialGradient(
              colors: [
                AppColors.teal.withOpacity(isLight ? 0.03 : 0.04),
                Colors.transparent,
              ],
            ).createShader(
              Rect.fromCircle(center: Offset(b2x, b2y), radius: w * 0.3),
            ),
    );
    final dp = Paint()..color = storeColor.withOpacity(isLight ? 0.03 : 0.02);
    final rng = Random(42);
    for (int i = 0; i < 4; i++)
      canvas.drawCircle(
        Offset(rng.nextDouble() * w, rng.nextDouble() * h * 0.3),
        w * (0.003 + rng.nextDouble() * 0.005),
        dp,
      );
  }

  @override
  bool shouldRepaint(covariant _StoreBgPainter o) =>
      o.progress != progress || o.brightness != brightness;
}
