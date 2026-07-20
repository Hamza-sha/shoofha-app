import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:shoofha/core/responsive/responsive.dart';
import 'package:shoofha/core/theme/app_colors.dart';
import 'package:shoofha/core/auth/guest_guard.dart';
import 'package:shoofha/features/social/application/reactions_controller.dart';
import 'package:shoofha/core/widgets/micro_celebrations.dart';

import 'package:shoofha/features/auth/application/auth_notifier.dart';
import 'package:shoofha/features/feed/application/discovery_feed_controller.dart';
import 'package:shoofha/features/feed/application/feed_controller.dart';
import 'package:shoofha/features/feed/application/feed_interaction_logger.dart';
import 'package:shoofha/features/feed/application/feed_state.dart';

import 'package:shoofha/core/services/deep_link_service.dart';
import 'package:shoofha/core/api/upload_api.dart';
import 'package:shoofha/core/services/video_cache_service.dart';

import 'package:shoofha/core/widgets/premium_snackbar.dart';
import 'package:shoofha/core/widgets/shimmer_loading.dart';
import '../widgets/feed_reel_card.dart';
import '../widgets/feed_top_bar.dart';
import 'package:shoofha/core/localization/app_localizations.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  late final PageController _forYouController;
  late final PageController _followingController;
  late final PageController _searchController;
  final Map<FeedMode, int> _activeIndices = {};

  final int _unreadCountMock = 0;

  @override
  void initState() {
    super.initState();
    _forYouController = PageController();
    _followingController = PageController();
    _searchController = PageController();

    // Wire saved interests to feed controller on launch
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final interests = authNotifier.interests;
      if (interests.isNotEmpty) {
        ref.read(feedControllerProvider.notifier).setInterests(interests);
      }
    });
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

  // SD2A telemetry plumbing: handlers below route through the central
  // FeedInteractionLogger — no widget builds raw events.
  String get _activeDiscoverySurface =>
      ref.read(feedControllerProvider).mode == FeedMode.following
          ? 'home_following'
          : 'home_for_you';

  FeedInteractionLogger get _logger => ref.read(feedInteractionLoggerProvider);

  Future<void> _submitNegativeFeedback(
      FeedReel reel, String eventType, BuildContext context) async {
    final surface = _activeDiscoverySurface;
    final st = ref.read(discoveryFeedProvider(surface));
    final notifier = ref.read(discoveryFeedProvider(surface).notifier);
    final item = notifier.itemById(reel.id);
    if (item == null) return;

    _logger.logNegativeFeedback(
      eventType,
      item: item,
      surface: surface,
      feedRequestId: st.feedRequestId,
      experimentId: st.experimentId,
    );
    notifier.removeItemLocally(reel.id);
    if (context.mounted) {
      PremiumSnackBar.show(
        context,
        message: eventType == 'not_interested'
            ? 'حسناً، سنعرض لك محتوى أقل من هذا النوع'
            : 'تم إخفاء المحتوى',
        type: SnackBarType.info,
        duration: const Duration(milliseconds: 1200),
      );
    }
  }

  Future<void> _toggleLike(FeedReel reel, BuildContext context) async {
    final allowed = await requireLogin(context);
    if (!allowed) return;
    if (!mounted || !context.mounted) return;
    HapticFeedback.lightImpact();
    if (!_isLiked(reel)) {
      CelebrationController.onFirstLike(context);
    }
    ref.read(reactionsControllerProvider.notifier).toggleLikeReel(reel.id);
  }

  Future<void> _toggleSave(FeedReel reel, BuildContext context) async {
    final allowed = await requireLogin(context);
    if (!allowed) return;
    if (!mounted || !context.mounted) return;
    HapticFeedback.lightImpact();
    if (!_isSaved(reel)) {
      CelebrationController.onSave(context);
    }
    ref.read(reactionsControllerProvider.notifier).toggleSaveReel(reel.id);
  }

  Future<void> _toggleFollow(FeedReel reel, BuildContext context) async {
    final allowed = await requireLogin(context);
    if (!allowed) return;
    if (!mounted || !context.mounted) return;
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
    _logger.logFollowChanged(reel.storeId,
        followed: !isFollowing, surface: _activeDiscoverySurface);

    if (!isFollowing) {
      CelebrationController.onFollow(context);
    }

    PremiumSnackBar.show(
      context,
      message: isFollowing ? 'تم إلغاء متابعة المتجر' : 'تمت متابعة المتجر ✅',
      type: isFollowing ? SnackBarType.info : SnackBarType.success,
      duration: const Duration(milliseconds: 900),
    );
  }

  void _openStore(FeedReel reel, BuildContext context) {
    final surface = _activeDiscoverySurface;
    final st = ref.read(discoveryFeedProvider(surface));
    final item = ref.read(discoveryFeedProvider(surface).notifier).itemById(reel.id);
    if (item != null) {
      _logger.logStoreOpened(
        item: item,
        surface: surface,
        feedRequestId: st.feedRequestId,
        experimentId: st.experimentId,
      );
    }
    context.pushNamed('store', pathParameters: {'id': reel.storeId});
  }

  void _openShareSheet(BuildContext context, FeedReel reel) {
    _logger.logShareClicked(
      itemId: reel.id,
      itemType: 'reel',
      storeId: reel.storeId,
      surface: _activeDiscoverySurface,
    );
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
                color: Colors.black.withValues(alpha: 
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
                    color: cs.onSurface.withValues(alpha: 0.18),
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
                  color: cs.onSurface.withValues(alpha: 0.7),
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
                        final url = DeepLinkService.reelUrl(reel.id);
                        Clipboard.setData(ClipboardData(text: url));
                        Navigator.of(context).pop();
                        PremiumSnackBar.show(
                          context,
                          message: 'تم نسخ الرابط ✅',
                          type: SnackBarType.success,
                          duration: const Duration(milliseconds: 900),
                        );
                      },
                    ),
                  ),
                  SizedBox(width: w * 0.03),
                  Expanded(
                    child: _ShareAction(
                      label: 'مشاركة',
                      icon: Icons.share_outlined,
                      onTap: () {
                        Navigator.of(context).pop();
                        DeepLinkService.shareReel(
                          reelId: reel.id,
                          storeName: reel.storeName,
                          title: reel.title,
                        );
                      },
                    ),
                  ),
                ],
              ),
              SizedBox(height: h * 0.015),
              // Negative-feedback controls (SD2A): feed the server eligibility
              // gate — hidden content never returns to this account's feed.
              Row(
                children: [
                  Expanded(
                    child: _ShareAction(
                      label: 'غير مهتم',
                      icon: Icons.thumb_down_off_alt_outlined,
                      onTap: () {
                        Navigator.of(context).pop();
                        _submitNegativeFeedback(reel, 'not_interested', context);
                      },
                    ),
                  ),
                  SizedBox(width: w * 0.03),
                  Expanded(
                    child: _ShareAction(
                      label: 'إخفاء المحتوى',
                      icon: Icons.visibility_off_outlined,
                      onTap: () {
                        Navigator.of(context).pop();
                        _submitNegativeFeedback(reel, 'content_hidden', context);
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

  @override
  Widget build(BuildContext context) {
    final h = Responsive.height(context);
    final w = Responsive.width(context);
    final paddingTop = MediaQuery.of(context).padding.top;
    final paddingBottom = h * 0.072 + MediaQuery.paddingOf(context).bottom;

    final feedState = ref.watch(feedControllerProvider);
    // SD2A: "For You" AND "Following" are served by the account-scoped
    // discovery feed (GET /feed, surfaces home_for_you / home_following —
    // the following surface is server-restricted to followed-store content).
    // Search stays on the literal /reels search endpoint: search is search.
    // Switching accounts rebuilds the discovery provider (it watches the
    // active account id) — no stale feed can flash.
    final discoverySurface = feedState.mode == FeedMode.following
        ? 'home_following'
        : 'home_for_you';
    final discovery = ref.watch(discoveryFeedProvider(discoverySurface));
    final useDiscovery =
        feedState.mode != FeedMode.search && discovery.accountId != null;
    final reels = useDiscovery ? discovery.reels : feedState.reels;
    final isFirstLoading =
        useDiscovery ? discovery.isLoading : feedState.isLoading;
    final controller = _controllerForMode(feedState.mode);

    return Directionality(
      textDirection: AppLocalizations.of(context).isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        extendBody: true,
        backgroundColor: Colors.black,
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
                    if (reels.isEmpty && isFirstLoading) {
                      // Reel-shaped shimmer matching the actual feed card
                      // layout (full-bleed video + bottom info row). Way
                      // less jarring than a tiny white spinner over the
                      // gradient — perceived perf goes up significantly.
                      return _ReelShimmer(h: h, w: w, paddingBottom: paddingBottom);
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
                      // Infinite scroll: when the user is within 3 reels of
                      // the end, ask the controller to load the next page.
                      // Guarded inside `loadMore()` against concurrent calls
                      // and end-of-feed, so firing this eagerly is safe.
                      onPageChanged: (index) {
                        setState(() {
                          _activeIndices[feedState.mode] = index;
                        });
                        // Pre-cache the next 3 videos for smooth scrolling
                        final nextIndices = [
                          if (index + 1 < reels.length) index + 1,
                          if (index + 2 < reels.length) index + 2,
                          if (index + 3 < reels.length) index + 3,
                        ];
                        final urlsToCache = nextIndices
                            .map((i) => UploadApi.fullUrl(reels[i].videoUrl))
                            .toList();
                        if (urlsToCache.isNotEmpty) {
                          VideoCacheService.preCacheVideos(urlsToCache);
                        }

                        if (useDiscovery) {
                          final notifier = ref.read(
                              discoveryFeedProvider(discoverySurface).notifier);
                          // Impression/visibility telemetry lives in the
                          // logger — the UI never builds events itself.
                          notifier.onActiveIndexChanged(index);
                          if (index >= reels.length - 3) {
                            notifier.loadMore(); // internally guarded
                          }
                          return;
                        }

                        if (!feedState.hasMore || feedState.isLoadingMore) {
                          return;
                        }
                        if (index >= reels.length - 3) {
                          ref
                              .read(feedControllerProvider.notifier)
                              .loadMore();
                        }
                      },
                      itemBuilder: (context, index) {
                        final reel = reels[index];
                        final isPlayActive = index == (_activeIndices[feedState.mode] ?? 0);
                        return FeedReelCard(
                          key: ValueKey(reel.id),
                          reel: reel,
                          isLiked: _isLiked(reel),
                          isSaved: _isSaved(reel),
                          isFollowing: _isFollowingStore(reel.storeId),
                          paddingTop: paddingTop,
                          paddingBottom: paddingBottom,
                          onLike: () => _toggleLike(reel, context),
                          onSave: () => _toggleSave(reel, context),
                          onShare: () => _openShareSheet(context, reel),
                          onFollow: () => _toggleFollow(reel, context),
                          onOpenStore: () => _openStore(reel, context),
                          formatLikes: _formatLikes,
                          isPlayActive: isPlayActive,
                          onVideoEvent: useDiscovery
                              ? (type, {positionMs, durationMs}) => ref
                                  .read(discoveryFeedProvider(discoverySurface)
                                      .notifier)
                                  .onVideoEvent(reel.id, type,
                                      positionMs: positionMs,
                                      durationMs: durationMs)
                              : null,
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
                onFollowingTap: () async {
                  final allowed = await requireLogin(context);
                  if (!allowed) return;
                  if (!mounted) return;
                  ref
                      .read(feedControllerProvider.notifier)
                      .setMode(FeedMode.following);
                },
                onMessagesTap: () async {
                  final allowed = await requireLogin(context);
                  if (!allowed) return;
                  if (!mounted || !context.mounted) return;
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
                      'تابع المتاجر وشاهد ريلز حسب اهتماماتك.',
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
          color: cs.surfaceContainerHighest.withValues(alpha: 
            theme.brightness == Brightness.light ? 0.55 : 0.16,
          ),
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(
            color: cs.outline.withValues(alpha: 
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
                color: cs.onSurface.withValues(alpha: 0.85),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Loading skeleton shaped like a reel feed card.
///
/// Matches the visible structure of `FeedReelCard`: full-bleed video area,
/// bottom-right action stack (like / save / share avatars), and bottom-left
/// title + subtitle + price + CTA block. Replaces a small white spinner
/// floating in the middle of the gradient — that pattern made cold-start
/// look broken on slower networks.
class _ReelShimmer extends StatelessWidget {
  final double h, w;
  final double paddingBottom;
  const _ReelShimmer({required this.h, required this.w, required this.paddingBottom});

  @override
  Widget build(BuildContext context) {
    // Soft dark wash on top of the shimmer keeps the placeholders visible
    // against the home screen's dark gradient. ShimmerBox itself uses the
    // theme's brightness to pick its own colors, so we just add a uniform
    // overlay rather than fighting its API.
    return Stack(
      children: [
        Positioned.fill(
          child: ColoredBox(color: Colors.black.withValues(alpha: 0.55)),
        ),
        // Right-side action column (like / save / share / follow)
        Positioned(
          right: w * 0.04,
          bottom: paddingBottom + h * 0.08,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: List.generate(
              4,
              (i) => Padding(
                padding: EdgeInsets.only(bottom: h * 0.020),
                child: ClipOval(
                  child: ShimmerBox(width: 48, height: 48, borderRadius: 24),
                ),
              ),
            ),
          ),
        ),
        // Left-side title + subtitle + CTA
        Positioned(
          left: w * 0.04,
          right: w * 0.22,
          bottom: paddingBottom,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ShimmerBox(width: w * 0.4, height: 18),
              const SizedBox(height: 10),
              ShimmerBox(width: w * 0.6, height: 14),
              const SizedBox(height: 18),
              ShimmerBox(width: w * 0.45, height: 42, borderRadius: 12),
            ],
          ),
        ),
      ],
    );
  }
}
