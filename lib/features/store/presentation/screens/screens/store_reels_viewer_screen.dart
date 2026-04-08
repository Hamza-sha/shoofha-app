// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:video_player/video_player.dart';

import 'package:shoofha/core/theme/app_colors.dart';
import 'package:shoofha/core/auth/guest_guard.dart';
import 'package:shoofha/features/store/domain/store_models.dart';
import 'package:shoofha/features/feed/application/feed_controller.dart';
import 'package:shoofha/features/social/application/reactions_controller.dart';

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
    extends ConsumerState<StoreReelsViewerScreen> {
  late final StoreModel store;
  late final List<StoreReel> reels;

  late final PageController _pageController;
  late int _index;

  bool _muted = true;

  // ✅ controllers cache (current + next)
  final Map<int, VideoPlayerController> _controllers = {};

  @override
  void initState() {
    super.initState();

    store = kStores.firstWhere(
      (s) => s.id == widget.storeId,
      orElse: () => kStores.first,
    );

    reels = kStoreReels.where((r) => r.storeId == store.id).toList();

    _index = widget.initialIndex.clamp(0, (reels.length - 1).clamp(0, 999999));

    _pageController = PageController(initialPage: _index);

    // حضّر الحالي + التالي
    _prepareController(_index);
    _prepareController(_index + 1);
  }

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _prepareController(int i) async {
    if (i < 0 || i >= reels.length) return;
    if (_controllers.containsKey(i)) return;

    final url = reels[i].videoUrl;
    final controller = VideoPlayerController.networkUrl(Uri.parse(url));
    _controllers[i] = controller;

    try {
      await controller.initialize();
      controller.setLooping(true);
      controller.setVolume(_muted ? 0 : 1);

      if (mounted && i == _index) {
        await controller.play();
      }
    } catch (_) {}

    if (mounted) setState(() {});
  }

  Future<void> _onPageChanged(int i) async {
    final prev = _index;
    _index = i;

    final prevController = _controllers[prev];
    if (prevController != null && prevController.value.isInitialized) {
      await prevController.pause();
      await prevController.seekTo(Duration.zero);
    }

    await _prepareController(i);
    await _prepareController(i + 1);

    final current = _controllers[i];
    if (current != null && current.value.isInitialized) {
      current.setVolume(_muted ? 0 : 1);
      await current.play();
    }

    if (mounted) setState(() {});
  }

  void _toggleMute() {
    setState(() => _muted = !_muted);
    final c = _controllers[_index];
    if (c != null && c.value.isInitialized) {
      c.setVolume(_muted ? 0 : 1);
    }
    HapticFeedback.lightImpact();
  }

  void _togglePlayPause() {
    final c = _controllers[_index];
    if (c == null || !c.value.isInitialized) return;

    HapticFeedback.lightImpact();
    setState(() {
      if (c.value.isPlaying) {
        c.pause();
      } else {
        c.play();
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
      ref.watch(feedControllerProvider).followingStoreIds.contains(store.id);

  Future<void> _toggleLike(StoreReel reel, BuildContext context) async {
    final allowed = await requireLogin(context);
    if (!allowed) return;
    if (!mounted) return;

    HapticFeedback.lightImpact();
    ref.read(reactionsControllerProvider.notifier).toggleReelLike(reel.id);
  }

  Future<void> _toggleSave(StoreReel reel, BuildContext context) async {
    final allowed = await requireLogin(context);
    if (!allowed) return;
    if (!mounted) return;

    HapticFeedback.lightImpact();
    ref.read(reactionsControllerProvider.notifier).toggleReelSave(reel.id);
  }

  Future<void> _toggleFollow(BuildContext context) async {
    final allowed = await requireLogin(context);
    if (!allowed) return;
    if (!mounted) return;

    HapticFeedback.selectionClick();

    final current = ref.read(feedControllerProvider).followingStoreIds;
    final next = {...current};

    final isFollowing = next.contains(store.id);
    if (isFollowing) {
      next.remove(store.id);
    } else {
      next.add(store.id);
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

  void _share(BuildContext context) {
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
    final size = MediaQuery.sizeOf(context);
    final h = size.height;
    final w = size.width;
    final theme = Theme.of(context);
    final paddingTop = MediaQuery.of(context).padding.top;

    if (reels.isEmpty) {
      return Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: Colors.black,
          body: SafeArea(
            child: Center(
              child: Text(
                'لا يوجد ريلز لهذا المتجر حالياً',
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

    return Directionality(
      textDirection: TextDirection.rtl,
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
                  final isReady = c != null && c.value.isInitialized;

                  final isLiked = _isLiked(r);
                  final isSaved = _isSaved(r);
                  final isFollowing = _isFollowingStore();

                  return GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _togglePlayPause,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        // ✅ الفيديو
                        if (isReady)
                          FittedBox(
                            fit: BoxFit.cover,
                            child: SizedBox(
                              width: c.value.size.width,
                              height: c.value.size.height,
                              child: VideoPlayer(c),
                            ),
                          )
                        else
                          Container(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topRight,
                                end: Alignment.bottomLeft,
                                colors: [
                                  r.thumbColor.withOpacity(0.95),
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
                                Colors.black.withOpacity(0.35),
                                Colors.transparent,
                                Colors.black.withOpacity(0.70),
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
                                              store.name,
                                              style: theme.textTheme.titleMedium
                                                  ?.copyWith(
                                                    color: Colors.white,
                                                    fontWeight: FontWeight.bold,
                                                  ),
                                              textAlign: TextAlign.right,
                                            ),
                                            SizedBox(height: h * 0.004),
                                            Text(
                                              store.category,
                                              style: theme.textTheme.bodySmall
                                                  ?.copyWith(
                                                    color: Colors.white
                                                        .withOpacity(0.80),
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
                                            store.name.isNotEmpty
                                                ? store.name.characters.first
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
                                              color: Colors.white.withOpacity(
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
                                      HapticFeedback.selectionClick();
                                      _share(context);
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
                        if (isReady && !(c.value.isPlaying))
                          Center(
                            child: Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: Colors.black.withOpacity(0.35),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.play_arrow_rounded,
                                color: Colors.white,
                                size: 44,
                              ),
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
                        'ريلز ${store.name}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white.withOpacity(0.92),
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
