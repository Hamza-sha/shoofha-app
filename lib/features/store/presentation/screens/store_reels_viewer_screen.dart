import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:cached_video_player_plus/cached_video_player_plus.dart';
import 'package:video_player/video_player.dart';
import 'package:shoofha/core/services/video_cache_service.dart';
import 'package:shoofha/core/api/reel_api.dart';
import 'package:shoofha/core/api/store_api.dart';
import 'package:shoofha/core/api/upload_api.dart';

import 'package:shoofha/core/theme/app_colors.dart';
import 'package:shoofha/core/auth/guest_guard.dart';
import 'package:shoofha/features/store/domain/store_models.dart';
import 'package:shoofha/core/localization/app_localizations.dart';
import 'package:shoofha/features/feed/application/feed_controller.dart';
import 'package:shoofha/features/social/application/reactions_controller.dart';
import 'package:shoofha/core/services/deep_link_service.dart';
import 'package:shoofha/core/widgets/micro_celebrations.dart';
import 'package:shoofha/core/widgets/premium_snackbar.dart';

class StoreReelsViewerScreen extends ConsumerStatefulWidget {
  final String storeId;
  final int initialIndex;

  const StoreReelsViewerScreen({
    super.key,
    required this.storeId,
    this.initialIndex = 0,
  });

  @override
  ConsumerState<StoreReelsViewerScreen> createState() =>
      _StoreReelsViewerScreenState();
}

class _StoreReelsViewerScreenState
    extends ConsumerState<StoreReelsViewerScreen>
    with TickerProviderStateMixin {
  StoreModel? store;
  List<StoreReel> reels = [];
  bool _loadingData = true;

  late final PageController _pageController;
  late int _index;

  bool _muted = true;

  // controllers cache (current + next)
  final Map<int, CachedVideoPlayerPlus> _controllers = {};

  // Heart pop animation fields
  late AnimationController _heartAnimController;
  late Animation<double> _heartScaleAnimation;
  late Animation<double> _heartFadeAnimation;
  bool _showHeartOverlay = false;

  @override
  void initState() {
    super.initState();
    _index = widget.initialIndex;
    _pageController = PageController(initialPage: _index);
    _loadData();

    _heartAnimController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 550),
    );

    _heartScaleAnimation = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween<double>(begin: 0.0, end: 1.3).chain(CurveTween(curve: Curves.easeOutBack)),
        weight: 35.0,
      ),
      TweenSequenceItem(
        tween: Tween<double>(begin: 1.3, end: 1.0).chain(CurveTween(curve: Curves.easeIn)),
        weight: 25.0,
      ),
      TweenSequenceItem(
        tween: ConstantTween<double>(1.0),
        weight: 25.0,
      ),
      TweenSequenceItem(
        tween: Tween<double>(begin: 1.0, end: 0.0).chain(CurveTween(curve: Curves.easeInBack)),
        weight: 15.0,
      ),
    ]).animate(_heartAnimController);

    _heartFadeAnimation = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween<double>(begin: 0.0, end: 1.0),
        weight: 20.0,
      ),
      TweenSequenceItem(
        tween: ConstantTween<double>(1.0),
        weight: 60.0,
      ),
      TweenSequenceItem(
        tween: Tween<double>(begin: 1.0, end: 0.0),
        weight: 20.0,
      ),
    ]).animate(_heartAnimController);

    _heartAnimController.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        if (mounted) {
          setState(() {
            _showHeartOverlay = false;
          });
        }
      }
    });
  }

  Future<void> _loadData() async {
    try {
      // Load store and reels from API
      final storeRes = await StoreApi.getStore(widget.storeId);
      final reelsRes = await ReelApi.listReels(page: 1, perPage: 50);
      final allReels = (reelsRes['reels'] as List<dynamic>?) ?? [];

      // Filter reels for this store
      final storeReels = allReels
          .where((r) => r['store_id']?.toString() == widget.storeId)
          .map((r) => StoreReel.fromApi(r as Map<String, dynamic>))
          .toList();

      if (!mounted) return;
      setState(() {
        store = StoreModel.fromApi(storeRes);
        reels = storeReels.isNotEmpty
            ? storeReels
            : kStoreReels.where((r) => r.storeId == widget.storeId).toList();
        _index = widget.initialIndex.clamp(0, (reels.length - 1).clamp(0, 999999));
        _loadingData = false;
      });

      // Prepare video controllers
      _prepareController(_index);
      _prepareController(_index + 1);
    } catch (_) {
      // Fallback to mock data
      if (!mounted) return;
      setState(() {
        store = kStores.firstWhere(
          (s) => s.id == widget.storeId,
          orElse: () => kStores.first,
        );
        reels = kStoreReels.where((r) => r.storeId == widget.storeId).toList();
        _index = widget.initialIndex.clamp(0, (reels.length - 1).clamp(0, 999999));
        _loadingData = false;
      });
      _prepareController(_index);
      _prepareController(_index + 1);
    }
  }

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose(); // ignore: discarded_futures
    }
    _pageController.dispose();
    _heartAnimController.dispose();
    super.dispose();
  }

  Future<void> _prepareController(int i) async {
    if (i < 0 || i >= reels.length) return;
    if (_controllers.containsKey(i)) return;

    final url = UploadApi.fullUrl(reels[i].videoUrl);
    final player = await VideoCacheService.getControllerFor(url);
    if (!mounted) return;
    _controllers[i] = player;

    try {
      await player.initialize();
      player.controller.setLooping(true);
      player.controller.setVolume(_muted ? 0 : 1);

      if (mounted && i == _index) {
        await player.controller.play();
      }
    } catch (_) {}

    if (mounted) setState(() {});
  }

  Future<void> _onPageChanged(int i) async {
    final prev = _index;
    _index = i;

    final prevController = _controllers[prev];
    if (prevController != null && prevController.isInitialized) {
      await prevController.controller.pause();
      await prevController.controller.seekTo(Duration.zero);
    }

    await _prepareController(i);
    await _prepareController(i + 1);

    final current = _controllers[i];
    if (current != null && current.isInitialized) {
      current.controller.setVolume(_muted ? 0 : 1);
      await current.controller.play();
    }

    // Free memory by disposing old controllers (keep only current, next, and previous)
    final keysToDispose = _controllers.keys.where((k) => k < i - 1 || k > i + 1).toList();
    for (final k in keysToDispose) {
      _controllers[k]?.dispose(); // ignore: discarded_futures
      _controllers.remove(k);
    }

    if (mounted) setState(() {});
  }

  void _toggleMute() {
    setState(() => _muted = !_muted);
    final c = _controllers[_index];
    if (c != null && c.isInitialized) {
      c.controller.setVolume(_muted ? 0 : 1);
    }
    HapticFeedback.lightImpact();
  }

  void _togglePlayPause() {
    final c = _controllers[_index];
    if (c == null || !c.isInitialized) return;

    HapticFeedback.lightImpact();
    setState(() {
      if (c.controller.value.isPlaying) {
        c.controller.pause();
      } else {
        c.controller.play();
      }
    });
  }

  String _formatCount(int value) {
    if (value >= 1000000) {
      final m = value / 1000000;
      return '${m.toStringAsFixed(m % 1 == 0 ? 0 : 1)}M';
    }
    if (value >= 1000) {
      final k = value / 1000;
      return '${k.toStringAsFixed(k % 1 == 0 ? 0 : 1)}K';
    }
    return value.toString();
  }

  bool _isLiked(StoreReel reel) =>
      ref.watch(reactionsControllerProvider).likedReelIds.contains(reel.id);

  bool _isSaved(StoreReel reel) =>
      ref.watch(reactionsControllerProvider).savedReelIds.contains(reel.id);

  bool _isFollowingStore() =>
      store != null && ref.watch(feedControllerProvider).followingStoreIds.contains(store!.id);

  Future<void> _toggleLike(StoreReel reel, BuildContext context) async {
    final allowed = await requireLogin(context);
    if (!allowed) return;
    if (!context.mounted) return;

    HapticFeedback.lightImpact();
    if (!_isLiked(reel)) {
      CelebrationController.onFirstLike(context);
    }
    ref.read(reactionsControllerProvider.notifier).toggleReelLike(reel.id);
  }

  void _onDoubleTap(StoreReel reel) async {
    HapticFeedback.mediumImpact();
    setState(() {
      _showHeartOverlay = true;
    });
    _heartAnimController.forward(from: 0.0);

    if (!_isLiked(reel)) {
      await _toggleLike(reel, context);
    }
  }

  Future<void> _toggleSave(StoreReel reel, BuildContext context) async {
    final allowed = await requireLogin(context);
    if (!allowed) return;
    if (!context.mounted) return;

    HapticFeedback.lightImpact();
    ref.read(reactionsControllerProvider.notifier).toggleReelSave(reel.id);
  }

  Future<void> _toggleFollow(BuildContext context) async {
    final allowed = await requireLogin(context);
    if (!allowed) return;
    if (!context.mounted) return;

    HapticFeedback.selectionClick();

    final current = ref.read(feedControllerProvider).followingStoreIds;
    final next = <String>{...current};

    final isFollowing = store != null && next.contains(store!.id);
    if (isFollowing) {
      next.remove(store!.id);
    } else if (store != null) {
      next.add(store!.id);
    }

    ref.read(feedControllerProvider.notifier).setFollowingStores(next);

    PremiumSnackBar.show(
      context,
      message: isFollowing ? 'تم إلغاء متابعة المتجر' : 'تمت متابعة المتجر',
      type: isFollowing ? SnackBarType.info : SnackBarType.success,
      duration: const Duration(milliseconds: 1500),
    );
  }

  void _share(StoreReel reel, BuildContext context) {
    HapticFeedback.selectionClick();
    DeepLinkService.shareReel(
      reelId: reel.id,
      storeName: store?.name ?? '',
      title: reel.title,
    );
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final h = size.height;
    final w = size.width;
    final theme = Theme.of(context);
    final paddingTop = MediaQuery.of(context).padding.top;

    if (_loadingData) {
      return const Scaffold(
        backgroundColor: Colors.black,
        body: Center(child: CircularProgressIndicator(color: Colors.white)),
      );
    }

    if (reels.isEmpty || store == null) {
      return Directionality(
        textDirection: AppLocalizations.of(context).isArabic ? TextDirection.rtl : TextDirection.ltr,
        child: Scaffold(
          backgroundColor: Colors.black,
          body: SafeArea(
            child: Center(
              child: Text(
                AppLocalizations.of(context).tr('no_reels_for_store'),
                style: theme.textTheme.titleMedium?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ),
      );
    }

    final currentStore = store!;

    return Directionality(
      textDirection: AppLocalizations.of(context).isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: SafeArea(
          child: Stack(
            children: [
              PageView.builder(
                controller: _pageController,
                scrollDirection: Axis.vertical,
                itemCount: reels.length,
                onPageChanged: _onPageChanged,
                itemBuilder: (context, i) {
                  final r = reels[i];
                  final c = _controllers[i];
                  final isReady = c != null && c.isInitialized;

                  final isLiked = _isLiked(r);
                  final isSaved = _isSaved(r);
                  final isFollowing = _isFollowingStore();

                  return GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _togglePlayPause,
                    onDoubleTap: () => _onDoubleTap(r),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        // ✅ الفيديو
                        if (isReady)
                          FittedBox(
                            fit: BoxFit.cover,
                            child: SizedBox(
                              width: c.controller.value.size.width,
                              height: c.controller.value.size.height,
                              child: VideoPlayer(c.controller),
                            ),
                          )
                        else
                          Container(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topRight,
                                end: Alignment.bottomLeft,
                                colors: [
                                  r.thumbColor.withValues(alpha: 0.95),
                                  Colors.black,
                                ],
                              ),
                            ),
                            child: const Center(
                              child: CircularProgressIndicator(
                                strokeWidth: 2.2,
                                color: Colors.white,
                              ),
                            ),
                          ),

                        // تدرج للقراءة
                        Container(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.black.withValues(alpha: 0.35),
                                Colors.transparent,
                                Colors.black.withValues(alpha: 0.70),
                              ],
                            ),
                          ),
                        ),

                        // ✅ نفس الهوم: معلومات + CTA + أزرار يمين
                        Padding(
                          padding: EdgeInsets.only(
                            left: w * 0.04,
                            right: w * 0.04,
                            bottom: h * 0.04,
                            top: paddingTop + h * 0.09,
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              // معلومات
                              Expanded(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.end,
                                      children: [
                                        Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.end,
                                          children: [
                                            Text(
                                              currentStore.name,
                                              style: theme.textTheme.titleMedium
                                                  ?.copyWith(
                                                    color: Colors.white,
                                                    fontWeight: FontWeight.bold,
                                                  ),
                                              textAlign: TextAlign.right,
                                            ),
                                            SizedBox(height: h * 0.004),
                                            Text(
                                              currentStore.category,
                                              style: theme.textTheme.bodySmall
                                                  ?.copyWith(
                                                    color: Colors.white
                                                        .withValues(alpha: 0.80),
                                                  ),
                                            ),
                                          ],
                                        ),
                                        SizedBox(width: w * 0.02),
                                        _FollowChip(
                                          isFollowing: isFollowing,
                                          onTap: () => _toggleFollow(context),
                                        ),
                                        SizedBox(width: w * 0.02),
                                        CircleAvatar(
                                          radius: h * 0.022,
                                          backgroundColor: Colors.white,
                                          child: Text(
                                            currentStore.name.isNotEmpty
                                                ? currentStore.name.characters.first
                                                : 'S',
                                            style: theme.textTheme.titleMedium
                                                ?.copyWith(
                                                  fontWeight: FontWeight.bold,
                                                  color: AppColors.navy,
                                                ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    SizedBox(height: h * 0.016),
                                    Text(
                                      r.title,
                                      style: theme.textTheme.bodyLarge
                                          ?.copyWith(
                                            color: Colors.white,
                                            fontWeight: FontWeight.w700,
                                          ),
                                      textAlign: TextAlign.right,
                                    ),

                                    if (r.subtitle.trim().isNotEmpty) ...[
                                      SizedBox(height: h * 0.008),
                                      Text(
                                        r.subtitle,
                                        style: theme.textTheme.bodyMedium
                                            ?.copyWith(
                                              color: Colors.white.withValues(alpha: 
                                                0.92,
                                              ),
                                              height: 1.25,
                                            ),
                                        textAlign: TextAlign.right,
                                      ),
                                    ],

                                    SizedBox(height: h * 0.016),

                                    // ✅ CTA يرجع للمتجر
                                    GestureDetector(
                                      onTap: () => context.pop(),
                                      child: Container(
                                        width: double.infinity,
                                        padding: EdgeInsets.symmetric(
                                          vertical: h * 0.015,
                                        ),
                                        decoration: BoxDecoration(
                                          gradient: const LinearGradient(
                                            begin: Alignment.centerRight,
                                            end: Alignment.centerLeft,
                                            colors: [
                                              AppColors.teal,
                                              AppColors.purple,
                                            ],
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            h * 0.02,
                                          ),
                                        ),
                                        child: Center(
                                          child: Text(
                                            'عرض المتجر',
                                            style: theme.textTheme.labelLarge
                                                ?.copyWith(
                                                  color: Colors.white,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),

                              SizedBox(width: w * 0.04),

                              // أزرار يمين
                              Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  _CircleIconButton(
                                    icon: isLiked
                                        ? Icons.favorite
                                        : Icons.favorite_border,
                                    isActive: isLiked,
                                    onTap: () => _toggleLike(r, context),
                                    label: _formatCount(r.likes),
                                    activeColor: Colors.redAccent,
                                  ),
                                  SizedBox(height: h * 0.018),
                                  _CircleIconButton(
                                    icon: isSaved
                                        ? Icons.bookmark
                                        : Icons.bookmark_border,
                                    isActive: isSaved,
                                    onTap: () => _toggleSave(r, context),
                                    label: _formatCount(r.saves),
                                    activeColor: AppColors.teal,
                                  ),
                                  SizedBox(height: h * 0.018),
                                  _CircleIconButton(
                                    icon: Icons.remove_red_eye_outlined,
                                    isActive: false,
                                    onTap: () async {},
                                    label: _formatCount(r.views),
                                    activeColor: Colors.white,
                                  ),
                                  SizedBox(height: h * 0.018),
                                  _CircleIconButton(
                                    icon: Icons.ios_share_rounded,
                                    isActive: false,
                                    onTap: () async {
                                      _share(r, context);
                                    },
                                    label: 'مشاركة',
                                    activeColor: Colors.white,
                                  ),
                                  SizedBox(height: h * 0.018),
                                  _CircleIconButton(
                                    icon: _muted
                                        ? Icons.volume_off_rounded
                                        : Icons.volume_up_rounded,
                                    isActive: !_muted,
                                    onTap: () async => _toggleMute(),
                                    label: _muted ? 'صامت' : 'صوت',
                                    activeColor: Colors.white,
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),

                        // play icon عند الإيقاف
                        if (isReady && !(c.controller.value.isPlaying))
                          Center(
                            child: Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.35),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.play_arrow_rounded,
                                color: Colors.white,
                                size: 44,
                              ),
                            ),
                          ),

                        // ✅ Bouncing Heart Overlay on Double Tap
                        if (_showHeartOverlay && _index == i)
                          Center(
                            child: AnimatedBuilder(
                              animation: _heartAnimController,
                              builder: (context, child) {
                                return FadeTransition(
                                  opacity: _heartFadeAnimation,
                                  child: ScaleTransition(
                                    scale: _heartScaleAnimation,
                                    child: Icon(
                                      Icons.favorite,
                                      color: Colors.white.withValues(alpha: 0.9),
                                      size: 110,
                                      shadows: const [
                                        Shadow(
                                          color: Colors.black38,
                                          blurRadius: 15.0,
                                          offset: Offset(0, 4),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                      ],
                    ),
                  );
                },
              ),

              // ✅ Top bar بسيط (بدون تبويبات)
              Positioned(
                top: 8,
                left: 8,
                right: 8,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    IconButton(
                      onPressed: () => context.pop(),
                      icon: const Icon(
                        Icons.close_rounded,
                        color: Colors.white,
                      ),
                    ),
                    Expanded(
                      child: Text(
                        'ريلز ${currentStore.name}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.92),
                          fontWeight: FontWeight.w900,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: _toggleMute,
                      icon: Icon(
                        _muted
                            ? Icons.volume_off_rounded
                            : Icons.volume_up_rounded,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FollowChip extends StatelessWidget {
  final bool isFollowing;
  final VoidCallback onTap;

  const _FollowChip({required this.isFollowing, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final h = size.height;
    final w = size.width;

    final bg = isFollowing
        ? Colors.white.withValues(alpha: 0.16)
        : AppColors.teal.withValues(alpha: 0.92);

    final border = isFollowing
        ? Colors.white.withValues(alpha: 0.28)
        : Colors.transparent;

    final label = isFollowing ? 'متابَع' : 'متابعة';

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(h * 0.018),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: EdgeInsets.symmetric(
          horizontal: w * 0.035,
          vertical: h * 0.0065,
        ),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(h * 0.018),
          border: Border.all(color: border),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.20),
              blurRadius: h * 0.012,
              offset: Offset(0, h * 0.004),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isFollowing ? Icons.check_rounded : Icons.add_rounded,
              size: h * 0.018,
              color: Colors.white,
            ),
            SizedBox(width: w * 0.012),
            Text(
              label,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CircleIconButton extends StatelessWidget {
  final IconData icon;
  final bool isActive;
  final Future<void> Function() onTap;
  final String label;
  final Color activeColor;

  const _CircleIconButton({
    required this.icon,
    required this.isActive,
    required this.onTap,
    required this.label,
    required this.activeColor,
  });

  @override
  Widget build(BuildContext context) {
    final h = MediaQuery.sizeOf(context).height;

    return Column(
      children: [
        InkResponse(
          onTap: () async => onTap(),
          radius: h * 0.04,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            padding: EdgeInsets.all(h * 0.012),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.black.withValues(alpha: 0.55),
            ),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 160),
              transitionBuilder: (child, anim) =>
                  ScaleTransition(scale: anim, child: child),
              child: Icon(
                icon,
                key: ValueKey(icon.codePoint),
                color: isActive ? activeColor : Colors.white,
                size: h * 0.026,
              ),
            ),
          ),
        ),
        SizedBox(height: h * 0.004),
        Text(
          label,
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: Colors.white),
        ),
      ],
    );
  }
}

