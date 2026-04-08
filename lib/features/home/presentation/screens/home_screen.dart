import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:shoofha/core/responsive/responsive.dart';
import 'package:shoofha/core/theme/app_colors.dart';
import 'package:shoofha/core/auth/guest_guard.dart';
import 'package:shoofha/features/social/application/reactions_controller.dart';

import 'package:shoofha/features/feed/application/feed_controller.dart';
import 'package:shoofha/features/feed/application/feed_state.dart';

import '../widgets/feed_reel_card.dart';
import '../widgets/feed_top_bar.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  late final PageController _forYouController;
  late final PageController _followingController;
  late final PageController _searchController;

  final int _unreadCountMock = 3;

  @override
  void initState() {
    super.initState();
    _forYouController = PageController();
    _followingController = PageController();
    _searchController = PageController();
  }

  @override
  void dispose() {
    _forYouController.dispose();
    _followingController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  PageController _controllerForMode(FeedMode mode) {
    return switch (mode) {
      FeedMode.forYou => _forYouController,
      FeedMode.following => _followingController,
      FeedMode.search => _searchController,
    };
  }

  String _formatLikes(int value) {
    if (value >= 1000) {
      final double k = value / 1000;
      return '${k.toStringAsFixed(k % 1 == 0 ? 0 : 1)}K';
    }
    return value.toString();
  }

  bool _isLiked(FeedReel reel) =>
      ref.watch(reactionsControllerProvider).likedReelIds.contains(reel.id);

  bool _isSaved(FeedReel reel) =>
      ref.watch(reactionsControllerProvider).savedReelIds.contains(reel.id);

  bool _isFollowingStore(String storeId) =>
      ref.watch(feedControllerProvider).followingStoreIds.contains(storeId);

  Future<void> _toggleLike(FeedReel reel, BuildContext context) async {
    final allowed = await requireLogin(context);
    if (!allowed) return;
    if (!mounted) return;
    HapticFeedback.lightImpact();
    ref.read(reactionsControllerProvider.notifier).toggleLikeReel(reel.id);
  }

  Future<void> _toggleSave(FeedReel reel, BuildContext context) async {
    final allowed = await requireLogin(context);
    if (!allowed) return;
    if (!mounted) return;
    HapticFeedback.lightImpact();
    ref.read(reactionsControllerProvider.notifier).toggleSaveReel(reel.id);
  }

  Future<void> _toggleFollow(FeedReel reel, BuildContext context) async {
    final allowed = await requireLogin(context);
    if (!allowed) return;
    if (!mounted) return;
    HapticFeedback.selectionClick();

    final current = ref.read(feedControllerProvider).followingStoreIds;
    final next = {...current};
    final isFollowing = next.contains(reel.storeId);
    if (isFollowing) {
      next.remove(reel.storeId);
    } else {
      next.add(reel.storeId);
    }
    ref.read(feedControllerProvider.notifier).setFollowingStores(next);

    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          isFollowing ? 'تم إلغاء متابعة المتجر' : 'تمت متابعة المتجر ✅',
        ),
        duration: const Duration(milliseconds: 900),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _openStore(FeedReel reel, BuildContext context) {
    context.pushNamed('store', pathParameters: {'id': reel.storeId});
  }

  void _openShareSheet(BuildContext context, FeedReel reel) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final h = Responsive.height(context);
    final w = Responsive.width(context);

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) {
        final radius = h * 0.03;
        return Container(
          padding: EdgeInsets.fromLTRB(
            w * 0.06,
            h * 0.015,
            w * 0.06,
            h * 0.02 + MediaQuery.of(context).viewPadding.bottom,
          ),
          decoration: BoxDecoration(
            color: cs.surface,
            borderRadius: BorderRadius.vertical(top: Radius.circular(radius)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(
                  theme.brightness == Brightness.light ? 0.08 : 0.5,
                ),
                blurRadius: h * 0.03,
                offset: Offset(0, -h * 0.01),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: w * 0.12,
                  height: h * 0.006,
                  decoration: BoxDecoration(
                    color: cs.onSurface.withOpacity(0.18),
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              SizedBox(height: h * 0.02),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'مشاركة',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              Text(
                'شارك عرض "${reel.storeName}" مع أصحابك.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: cs.onSurface.withOpacity(0.7),
                ),
              ),
              SizedBox(height: h * 0.02),
              Row(
                children: [
                  Expanded(
                    child: _ShareAction(
                      label: 'نسخ الرابط',
                      icon: Icons.link,
                      onTap: () {
                        Navigator.of(context).pop();
                        ScaffoldMessenger.of(context).clearSnackBars();
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('تم نسخ الرابط'),
                            duration: Duration(milliseconds: 900),
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
                      },
                    ),
                  ),
                  SizedBox(width: w * 0.03),
                  Expanded(
                    child: _ShareAction(
                      label: 'واتساب',
                      icon: Icons.chat_bubble_outline,
                      onTap: () {
                        Navigator.of(context).pop();
                        _showComingSoon(context);
                      },
                    ),
                  ),
                ],
              ),
              SizedBox(height: h * 0.015),
              Row(
                children: [
                  Expanded(
                    child: _ShareAction(
                      label: 'انستغرام',
                      icon: Icons.camera_alt_outlined,
                      onTap: () {
                        Navigator.of(context).pop();
                        _showComingSoon(context);
                      },
                    ),
                  ),
                  SizedBox(width: w * 0.03),
                  Expanded(
                    child: _ShareAction(
                      label: 'المزيد',
                      icon: Icons.more_horiz,
                      onTap: () {
                        Navigator.of(context).pop();
                        _showComingSoon(context);
                      },
                    ),
                  ),
                ],
              ),
              SizedBox(height: h * 0.01),
            ],
          ),
        );
      },
    );
  }

  void _showComingSoon(BuildContext context) {
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('قريباً'),
        duration: Duration(milliseconds: 900),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final h = Responsive.height(context);
    final w = Responsive.width(context);
    final paddingTop = MediaQuery.of(context).padding.top;

    final feedState = ref.watch(feedControllerProvider);
    final reels = feedState.reels;
    final controller = _controllerForMode(feedState.mode);

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        body: Stack(
          children: [
            // الخلفية
            Positioned.fill(
              child: Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [AppColors.purple, Colors.black],
                  ),
                ),
              ),
            ),

            // الفيد
            Positioned.fill(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                transitionBuilder: (child, anim) =>
                    FadeTransition(opacity: anim, child: child),
                child: Builder(
                  key: ValueKey(feedState.mode),
                  builder: (_) {
                    if (reels.isEmpty && feedState.isLoading) {
                      return Center(
                        child: SizedBox(
                          height: h * 0.05,
                          width: h * 0.05,
                          child: const CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: Colors.white,
                          ),
                        ),
                      );
                    }

                    if (reels.isEmpty && feedState.mode == FeedMode.following) {
                      return _EmptyFollowingState(paddingTop: paddingTop);
                    }

                    if (reels.isEmpty) {
                      return _EmptyExploreState(paddingTop: paddingTop);
                    }

                    return PageView.builder(
                      key: PageStorageKey<String>(
                        'feed_${controller.hashCode}',
                      ),
                      controller: controller,
                      scrollDirection: Axis.vertical,
                      itemCount: reels.length,
                      itemBuilder: (context, index) {
                        final reel = reels[index];
                        return FeedReelCard(
                          key: ValueKey(reel.id),
                          reel: reel,
                          isLiked: _isLiked(reel),
                          isSaved: _isSaved(reel),
                          isFollowing: _isFollowingStore(reel.storeId),
                          paddingTop: paddingTop,
                          onLike: () => _toggleLike(reel, context),
                          onSave: () => _toggleSave(reel, context),
                          onShare: () => _openShareSheet(context, reel),
                          onFollow: () => _toggleFollow(reel, context),
                          onOpenStore: () => _openStore(reel, context),
                          formatLikes: _formatLikes,
                        );
                      },
                    );
                  },
                ),
              ),
            ),

            // الهيدر العلوي
            Positioned(
              top: paddingTop + h * 0.015,
              left: w * 0.04,
              right: w * 0.04,
              child: FeedTopBar(
                currentMode: feedState.mode == FeedMode.following
                    ? 'following'
                    : 'forYou',
                unreadCount: _unreadCountMock,
                onForYouTap: () {
                  ref
                      .read(feedControllerProvider.notifier)
                      .setMode(FeedMode.forYou);
                },
                onFollowingTap: () {
                  ref
                      .read(feedControllerProvider.notifier)
                      .setMode(FeedMode.following);
                },
                onMessagesTap: () async {
                  final allowed = await requireLogin(context);
                  if (!allowed) return;
                  if (!mounted) return;
                  context.pushNamed('messages');
                },
              ),
            ),

            // مؤشر التحميل
            if (feedState.isLoading && reels.isNotEmpty)
              Positioned(
                top: paddingTop + h * 0.07,
                right: w * 0.045,
                child: Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: w * 0.028,
                    vertical: h * 0.008,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(h * 0.018),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.14),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        height: h * 0.018,
                        width: h * 0.018,
                        child: const CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      ),
                      SizedBox(width: w * 0.02),
                      Text(
                        'تحديث…',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Colors.white.withValues(alpha: 0.9),
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ---- Empty States مع أنيميشن ----

class _EmptyFollowingState extends StatefulWidget {
  final double paddingTop;
  const _EmptyFollowingState({required this.paddingTop});

  @override
  State<_EmptyFollowingState> createState() => _EmptyFollowingStateState();
}

class _EmptyFollowingStateState extends State<_EmptyFollowingState>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _iconScale;
  late final Animation<double> _textOpacity;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );
    _iconScale = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.0, 0.6, curve: Curves.easeOutBack),
      ),
    );
    _textOpacity = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.3, 1.0, curve: Curves.easeOut),
      ),
    );
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final h = Responsive.height(context);
    final w = Responsive.width(context);
    final theme = Theme.of(context);

    return Container(
      alignment: Alignment.center,
      padding: EdgeInsets.only(
        top: widget.paddingTop + h * 0.12,
        left: w * 0.10,
        right: w * 0.10,
      ),
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ScaleTransition(
                scale: _iconScale,
                child: Icon(
                  Icons.storefront_outlined,
                  color: Colors.white.withValues(alpha: 0.85),
                  size: h * 0.08,
                ),
              ),
              SizedBox(height: h * 0.018),
              FadeTransition(
                opacity: _textOpacity,
                child: Column(
                  children: [
                    Text(
                      'لسّه ما بتتابع أي متجر',
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    SizedBox(height: h * 0.008),
                    Text(
                      'تابع متاجر بتعجبك من استكشاف، وبترجع بتلاقي كل جديد هون.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: Colors.white.withValues(alpha: 0.78),
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _EmptyExploreState extends StatefulWidget {
  final double paddingTop;
  const _EmptyExploreState({required this.paddingTop});

  @override
  State<_EmptyExploreState> createState() => _EmptyExploreStateState();
}

class _EmptyExploreStateState extends State<_EmptyExploreState>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _iconScale;
  late final Animation<double> _textOpacity;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );
    _iconScale = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.0, 0.6, curve: Curves.easeOutBack),
      ),
    );
    _textOpacity = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.3, 1.0, curve: Curves.easeOut),
      ),
    );
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final h = Responsive.height(context);
    final w = Responsive.width(context);
    final theme = Theme.of(context);

    return Container(
      alignment: Alignment.center,
      padding: EdgeInsets.only(
        top: widget.paddingTop + h * 0.12,
        left: w * 0.10,
        right: w * 0.10,
      ),
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ScaleTransition(
                scale: _iconScale,
                child: Icon(
                  Icons.auto_awesome_outlined,
                  color: Colors.white.withValues(alpha: 0.85),
                  size: h * 0.08,
                ),
              ),
              SizedBox(height: h * 0.018),
              FadeTransition(
                opacity: _textOpacity,
                child: Column(
                  children: [
                    Text(
                      'ما في ريلز حالياً',
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    SizedBox(height: h * 0.008),
                    Text(
                      'قريباً رح تبلّش تشوف عروض حسب اهتماماتك.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: Colors.white.withValues(alpha: 0.78),
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _ShareAction extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback onTap;

  const _ShareAction({
    required this.label,
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final h = Responsive.height(context);
    final w = Responsive.width(context);
    final radius = h * 0.02;

    return InkWell(
      borderRadius: BorderRadius.circular(radius),
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: w * 0.04,
          vertical: h * 0.014,
        ),
        decoration: BoxDecoration(
          color: cs.surfaceContainerHighest.withOpacity(
            theme.brightness == Brightness.light ? 0.55 : 0.16,
          ),
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(
            color: cs.outline.withOpacity(
              theme.brightness == Brightness.light ? 0.18 : 0.28,
            ),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: cs.secondary, size: w * 0.06),
            SizedBox(width: w * 0.02),
            Text(
              label,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w800,
                color: cs.onSurface.withOpacity(0.85),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
