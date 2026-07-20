import 'dart:ui';
import 'dart:math';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:shoofha/core/responsive/responsive.dart';
import 'package:shoofha/core/api/reel_api.dart';
import 'package:shoofha/core/api/upload_api.dart';
import 'package:shoofha/core/services/video_cache_service.dart';
import 'package:shoofha/core/theme/app_colors.dart';
import 'package:shoofha/features/feed/application/feed_state.dart';
import 'package:shoofha/features/cart/application/cart_controller.dart';
import 'package:shoofha/features/store/domain/store_models.dart';
import 'package:shoofha/features/main_shell/presentation/main_shell.dart';

class FeedReelCard extends ConsumerStatefulWidget {
  final FeedReel reel;
  final bool isLiked, isSaved, isFollowing;
  final double paddingTop;
  final double paddingBottom;
  final VoidCallback onLike, onSave, onShare, onFollow, onOpenStore;
  final String Function(int) formatLikes;
  final bool isPlayActive;

  /// Video lifecycle sink (SD2A). Types: video_started, video_position
  /// (positionMs+durationMs, ~1/s — quartile/completion logic lives in
  /// FeedInteractionLogger), video_first_frame (positionMs = init→frame ms).
  final void Function(String type, {int? positionMs, int? durationMs})?
      onVideoEvent;

  const FeedReelCard({
    super.key,
    required this.reel,
    required this.isLiked,
    required this.isSaved,
    required this.isFollowing,
    required this.paddingTop,
    required this.paddingBottom,
    required this.onLike,
    required this.onSave,
    required this.onShare,
    required this.onFollow,
    required this.onOpenStore,
    required this.formatLikes,
    this.isPlayActive = true,
    this.onVideoEvent,
  });

  @override
  ConsumerState<FeedReelCard> createState() => _FeedReelCardState();
}

class _FeedReelCardState extends ConsumerState<FeedReelCard>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Backgrounded app must never keep playing feed video.
    if (!_videoReady || _videoController == null) return;
    try {
      if (state == AppLifecycleState.paused ||
          state == AppLifecycleState.inactive ||
          state == AppLifecycleState.hidden) {
        _actualController.pause();
      } else if (state == AppLifecycleState.resumed && widget.isPlayActive) {
        _actualController.play();
      }
    } catch (_) {}
  }

  late final AnimationController _contentController;
  late final Animation<double> _contentOpacity;
  late final Animation<Offset> _contentSlide;

  late final AnimationController _actionsController;

  late final AnimationController _ctaPulseController;
  late final Animation<double> _ctaScale;

  late final AnimationController _likeBounceController;
  late final Animation<double> _likeBounce;
  late final AnimationController _saveBounceController;
  late final Animation<double> _saveBounce;

  // Double tap like heart
  late final AnimationController _heartController;
  late final Animation<double> _heartScale;
  late final Animation<double> _heartOpacity;
  bool _showHeart = false;

  // Particle effect on double tap
  late final AnimationController _particleController;

  // Video playback
  dynamic _videoController;
  VideoPlayerController get _actualController {
    if (_videoController is VideoPlayerController) {
      return _videoController;
    }
    return _videoController?.controller;
  }
  bool _videoReady = false;
  bool _paused = false;
  double _currentSeconds = 0.0;
  Timer? _flashDealTimer;
  int _flashSecondsRemaining = 0;

  DateTime _lastVideoEventEmit = DateTime.fromMillisecondsSinceEpoch(0);

  void _onVideoProgress() {
    if (!mounted) return;
    final controller = _actualController;
    if (controller.value.isInitialized) {
      final pos = controller.value.position.inMilliseconds / 1000.0;
      if ((pos - _currentSeconds).abs() > 0.1) {
        setState(() {
          _currentSeconds = pos;
        });
      }

      // Telemetry sink, throttled to ~1/s. Quartile dedup + completion
      // detection are the logger's job, not the widget's.
      final now = DateTime.now();
      if (widget.onVideoEvent != null &&
          now.difference(_lastVideoEventEmit).inMilliseconds >= 1000) {
        _lastVideoEventEmit = now;
        widget.onVideoEvent!('video_position',
            positionMs: controller.value.position.inMilliseconds,
            durationMs: controller.value.duration.inMilliseconds);
      }
    }
  }

  bool _shouldShowTag(ReelProductTag tag) {
    if (tag.timestampSeconds == null) return true;
    final start = tag.timestampSeconds!;
    final end = start + 3.0;
    return _currentSeconds >= start && _currentSeconds <= end;
  }

  void _openQuickBuy(ReelProductTag tag) async {
    final wasPlaying = _actualController.value.isPlaying;
    if (wasPlaying) {
      _actualController.pause();
      setState(() => _paused = true);
    }

    final isRtl = Directionality.of(context) == TextDirection.rtl;

    await showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) {
        final theme = Theme.of(context);
        final w = Responsive.width(context);

        return ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
            child: Container(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 16,
                bottom: MediaQuery.of(context).padding.bottom + 20,
              ),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.8),
                borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.15),
                  width: 1.5,
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 5,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.3),
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: Container(
                          width: w * 0.28,
                          height: w * 0.28,
                          color: Colors.white.withValues(alpha: 0.05),
                          child: tag.productImage != null && tag.productImage!.isNotEmpty
                              ? Image.network(
                                  UploadApi.fullUrl(tag.productImage!),
                                  fit: BoxFit.cover,
                                  errorBuilder: (c, e, s) => const Center(
                                    child: Icon(
                                      Icons.shopping_bag_outlined,
                                      size: 36,
                                      color: Colors.white60,
                                    ),
                                  ),
                                )
                              : const Center(
                                  child: Icon(
                                    Icons.shopping_bag_outlined,
                                    size: 36,
                                    color: Colors.white60,
                                  ),
                                ),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              tag.productName,
                              style: theme.textTheme.titleLarge?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                if (tag.productDiscountPrice != null) ...[
                                  Text(
                                    '${tag.productDiscountPrice} د.أ',
                                    style: theme.textTheme.headlineSmall?.copyWith(
                                      color: AppColors.teal,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Text(
                                    '${tag.productPrice} د.أ',
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      color: Colors.white60,
                                      decoration: TextDecoration.lineThrough,
                                    ),
                                  ),
                                ] else ...[
                                  Text(
                                    '${tag.productPrice} د.أ',
                                    style: theme.textTheme.headlineSmall?.copyWith(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 12),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.08),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                widget.reel.storeName,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: Colors.white70,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'تفاصيل المنتج المعروض في مقطع الفيديو.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: Colors.white70,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 24),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () {
                            final storeProduct = StoreProduct(
                              id: tag.productId,
                              storeId: widget.reel.storeId,
                              name: tag.productName,
                              description: 'تمت إضافته من وسم الفيديو التفاعلي',
                              price: tag.productDiscountPrice ?? tag.productPrice,
                              imageUrl: tag.productImage,
                              color: AppColors.teal,
                            );

                            ref.read(cartControllerProvider.notifier).addItem(storeProduct);
                            Navigator.pop(context);
                            
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                backgroundColor: const Color(0xFF1E1E2C),
                                behavior: SnackBarBehavior.floating,
                                duration: const Duration(seconds: 4),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                                content: Row(
                                  children: [
                                    const Icon(Icons.check_circle_outline, color: AppColors.teal),
                                    const SizedBox(width: 12),
                                    const Expanded(
                                      child: Text(
                                        'تمت إضافة المنتج إلى السلة بنجاح!',
                                        style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                                      ),
                                    ),
                                    TextButton(
                                      onPressed: () {
                                        ScaffoldMessenger.of(context).hideCurrentSnackBar();
                                        MainShellTabs.goCart();
                                      },
                                      child: const Text(
                                        'عرض السلة',
                                        style: TextStyle(color: AppColors.teal, fontWeight: FontWeight.bold),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            side: BorderSide(color: Colors.white.withValues(alpha: 0.3)),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                          child: Text(
                            isRtl ? 'أضف إلى السلة' : 'Add to Cart',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(16),
                            gradient: const LinearGradient(
                              colors: [
                                AppColors.teal,
                                Color(0xFF00BFA5),
                              ],
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: AppColors.teal.withValues(alpha: 0.4),
                                blurRadius: 12,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: ElevatedButton(
                            onPressed: () {
                              final storeProduct = StoreProduct(
                                id: tag.productId,
                                storeId: widget.reel.storeId,
                                name: tag.productName,
                                description: 'تمت إضافته من وسم الفيديو التفاعلي',
                                price: tag.productDiscountPrice ?? tag.productPrice,
                                imageUrl: tag.productImage,
                                color: AppColors.teal,
                              );

                              ref.read(cartControllerProvider.notifier).addItem(storeProduct);
                              Navigator.pop(context);
                              MainShellTabs.goCart();
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.transparent,
                              shadowColor: Colors.transparent,
                              padding: const EdgeInsets.symmetric(vertical: 16),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                            ),
                            child: Text(
                              isRtl ? 'شراء الآن' : 'Buy Now',
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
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
        );
      },
    );

    if (mounted && wasPlaying) {
      _actualController.play();
      setState(() => _paused = false);
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initVideo();

    _contentController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );
    _contentOpacity = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _contentController, curve: Curves.easeOut),
    );
    _contentSlide =
        Tween<Offset>(begin: const Offset(0, 0.08), end: Offset.zero).animate(
          CurvedAnimation(
            parent: _contentController,
            curve: Curves.easeOutCubic,
          ),
        );

    _actionsController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );

    _ctaPulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2000),
    );
    _ctaScale = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 1.0, end: 1.02), weight: 50),
      TweenSequenceItem(tween: Tween(begin: 1.02, end: 1.0), weight: 50),
    ]).animate(_ctaPulseController);

    _likeBounceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
    );
    _likeBounce = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 1.0, end: 1.4), weight: 35),
      TweenSequenceItem(tween: Tween(begin: 1.4, end: 0.85), weight: 30),
      TweenSequenceItem(tween: Tween(begin: 0.85, end: 1.0), weight: 35),
    ]).animate(_likeBounceController);

    _saveBounceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 250),
    );
    _saveBounce = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 1.0, end: 1.3), weight: 40),
      TweenSequenceItem(tween: Tween(begin: 1.3, end: 0.9), weight: 30),
      TweenSequenceItem(tween: Tween(begin: 0.9, end: 1.0), weight: 30),
    ]).animate(_saveBounceController);

    // Double tap heart
    _heartController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
    _heartScale = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 0.0, end: 1.2), weight: 25),
      TweenSequenceItem(tween: Tween(begin: 1.2, end: 0.95), weight: 15),
      TweenSequenceItem(tween: Tween(begin: 0.95, end: 1.0), weight: 10),
      TweenSequenceItem(tween: Tween(begin: 1.0, end: 1.0), weight: 30),
      TweenSequenceItem(tween: Tween(begin: 1.0, end: 0.0), weight: 20),
    ]).animate(_heartController);
    _heartOpacity = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 0.0, end: 1.0), weight: 20),
      TweenSequenceItem(tween: Tween(begin: 1.0, end: 1.0), weight: 55),
      TweenSequenceItem(tween: Tween(begin: 1.0, end: 0.0), weight: 25),
    ]).animate(_heartController);

    _particleController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );

    _startSequence();
    if (widget.reel.flashDeal != null) {
      _flashSecondsRemaining = widget.reel.flashDeal!.secondsRemaining.toInt();
      _startFlashDealTimer();
    }
  }

  Future<void> _initVideo() async {
    final url = widget.reel.videoUrl;
    if (url.isEmpty) return;

    final fullUrl = UploadApi.fullUrl(url);
    final firstFrameStopwatch = Stopwatch()..start();
    try {
      final player = await VideoCacheService.getControllerFor(fullUrl);
      final VideoPlayerController actualCtrl = (player is VideoPlayerController) ? player : player.controller;

      await actualCtrl.initialize();
      if (!mounted) {
        await actualCtrl.dispose();
        return;
      }
      firstFrameStopwatch.stop();
      actualCtrl.setLooping(true);
      actualCtrl.setVolume(0); // muted-by-default policy (see CACHE_AND_PREFETCH.md)
      if (widget.isPlayActive) {
        await actualCtrl.play();
        widget.onVideoEvent?.call('video_started');
        widget.onVideoEvent?.call('video_first_frame',
            positionMs: firstFrameStopwatch.elapsedMilliseconds);
      }
      if (mounted) {
        setState(() {
          _videoController = player;
          _videoReady = true;
        });
        actualCtrl.addListener(_onVideoProgress);
        // Record one view per session per reel. The endpoint is unauthenticated
        // and idempotent server-side guards aren't needed for the MVP — we just
        // want the views_count on the merchant's analytics to actually move.
        // Fire-and-forget; never block playback on a network call.
        _recordViewOnce();
      }
    } catch (_) {}
  }

  bool _viewRecorded = false;
  Future<void> _recordViewOnce() async {
    if (_viewRecorded) return;
    _viewRecorded = true;
    try {
      await ReelApi.recordView(widget.reel.id);
    } catch (_) {
      // Non-fatal — keep the flag true so we don't retry-flood on errors.
    }
  }

  // ─── Optimistic counters ───────────────────────────────────────
  // The server-side likes/saves counts only refresh on a full page reload.
  // Without these deltas, the user taps "like", the heart fills in, but
  // the number next to it stays stuck on the value we fetched at load
  // time — the count only changes after a refresh, which feels broken.
  // We track the original `isLiked`/`isSaved` (captured on first build)
  // and compare to the live state to derive the visible count.
  bool? _initialLiked;
  bool? _initialSaved;

  int get _displayLikes {
    _initialLiked ??= widget.isLiked;
    final base = widget.reel.likes;
    if (widget.isLiked == _initialLiked) return base;
    return widget.isLiked ? base + 1 : (base - 1).clamp(0, 1 << 31);
  }

  int get _displaySaves {
    _initialSaved ??= widget.isSaved;
    final base = widget.reel.saves;
    if (widget.isSaved == _initialSaved) return base;
    return widget.isSaved ? base + 1 : (base - 1).clamp(0, 1 << 31);
  }

  Future<void> _startSequence() async {
    await Future<void>.delayed(const Duration(milliseconds: 100));
    if (!mounted) return;
    _contentController.forward();
    await Future<void>.delayed(const Duration(milliseconds: 200));
    if (!mounted) return;
    _actionsController.forward();
    await Future<void>.delayed(const Duration(milliseconds: 800));
    if (!mounted) return;
    _ctaPulseController.repeat();
  }

  void _cleanupVideo() {
    if (_videoController != null) {
      try {
        _actualController.removeListener(_onVideoProgress);
        _actualController.pause();
      } catch (_) {}
      
      if (_videoController is VideoPlayerController) {
        (_videoController as VideoPlayerController).dispose();
      } else {
        try {
          _videoController?.dispose(); // ignore: discarded_futures
        } catch (_) {}
      }
      _videoController = null;
      _videoReady = false;
      _currentSeconds = 0.0;
    }
  }

  @override
  void didUpdateWidget(covariant FeedReelCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.reel.id != widget.reel.id) {
      _cleanupVideo();
      _initVideo();
    } else if (oldWidget.isPlayActive != widget.isPlayActive && _videoReady && _videoController != null) {
      try {
        if (widget.isPlayActive) {
          _actualController.play();
        } else {
          _actualController.pause();
        }
      } catch (_) {}
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _flashDealTimer?.cancel();
    _cleanupVideo();
    _contentController.dispose();
    _actionsController.dispose();
    _ctaPulseController.dispose();
    _likeBounceController.dispose();
    _saveBounceController.dispose();
    _heartController.dispose();
    _particleController.dispose();
    super.dispose();
  }

  void _onLikeTap() {
    _likeBounceController.forward(from: 0.0);
    widget.onLike();
  }

  void _onSaveTap() {
    _saveBounceController.forward(from: 0.0);
    widget.onSave();
  }

  void _onDoubleTap() {
    if (!widget.isLiked) widget.onLike();
    HapticFeedback.heavyImpact();
    _likeBounceController.forward(from: 0.0);
    setState(() => _showHeart = true);
    _heartController.forward(from: 0.0);
    _particleController.forward(from: 0.0);
    _heartController.addStatusListener((s) {
      if (s == AnimationStatus.completed && mounted) {
        setState(() => _showHeart = false);
      }
    });
  }

  Animation<double> _actionOpacity(int i) {
    final s = i * 0.25;
    final e = (s + 0.5).clamp(0.0, 1.0);
    return Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _actionsController,
        curve: Interval(s, e, curve: Curves.easeOut),
      ),
    );
  }

  Animation<Offset> _actionSlide(int i) {
    final s = i * 0.25;
    final e = (s + 0.5).clamp(0.0, 1.0);
    return Tween<Offset>(begin: const Offset(0.3, 0), end: Offset.zero).animate(
      CurvedAnimation(
        parent: _actionsController,
        curve: Interval(s, e, curve: Curves.easeOutCubic),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final h = Responsive.height(context);
    final w = Responsive.width(context);
    final theme = Theme.of(context);

    return GestureDetector(
      onDoubleTap: _onDoubleTap,
      onTap: () {
        if (_videoController != null && _videoReady) {
          HapticFeedback.lightImpact();
          setState(() {
            if (_actualController.value.isPlaying) {
              _actualController.pause();
              _paused = true;
            } else {
              _actualController.play();
              _paused = false;
            }
          });
        }
      },
      child: Container(
        width: w,
        height: h,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              widget.reel.color.withValues(alpha: 0.85),
              Colors.black.withValues(alpha: 0.96),
            ],
          ),
        ),
        child: Stack(
          children: [
            // Video layer
            if (_videoReady && _videoController != null)
              Positioned.fill(
                child: FittedBox(
                  fit: BoxFit.cover,
                  child: SizedBox(
                    width: _actualController.value.size.width,
                    height: _actualController.value.size.height,
                    child: VideoPlayer(_actualController),
                  ),
                ),
              ),

            // Gradient overlay for readability
            Positioned.fill(
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.black.withValues(alpha: 0.15),
                      Colors.transparent,
                      Colors.black.withValues(alpha: 0.45),
                    ],
                  ),
                ),
              ),
            ),

            // Hotspots layer
            if (_videoReady && _videoController != null && widget.reel.productTags.isNotEmpty)
              Positioned.fill(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final width = constraints.maxWidth;
                    final height = constraints.maxHeight;
                    final activeTags = widget.reel.productTags.where(_shouldShowTag).toList();
                    
                    return Stack(
                      children: activeTags.map((tag) {
                        final posX = tag.x * width;
                        final posY = tag.y * height;
                        
                        return Positioned(
                          left: posX - 14,
                          top: posY - 14,
                          child: _HotspotPulseButton(
                            tag: tag,
                            onTap: () => _openQuickBuy(tag),
                          ),
                        );
                      }).toList(),
                    );
                  },
                ),
              ),

            // Flash Deal overlay
            if (widget.reel.flashDeal != null && _flashSecondsRemaining > 0)
              Positioned(
                top: widget.paddingTop + 16,
                right: Directionality.of(context) == TextDirection.rtl ? null : 16,
                left: Directionality.of(context) == TextDirection.rtl ? 16 : null,
                child: _buildFlashDealOverlay(),
              ),

            // Pause icon overlay
            if (_paused && _videoReady)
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

            // المحتوى
            Positioned(
              left: w * 0.04,
              right: w * 0.04,
              bottom: widget.paddingBottom,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  // المحتوى الرئيسي
                  Expanded(
                    child: SlideTransition(
                      position: _contentSlide,
                      child: FadeTransition(
                        opacity: _contentOpacity,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: widget.onOpenStore,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              // هيدر المتجر
                              Row(
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Text(
                                        widget.reel.storeName,
                                        style: theme.textTheme.titleMedium
                                            ?.copyWith(
                                              color: Colors.white,
                                              fontWeight: FontWeight.w800,
                                            ),
                                      ),
                                      SizedBox(height: h * 0.003),
                                      Text(
                                        widget.reel.category,
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                              color: Colors.white.withValues(
                                                alpha: 0.7,
                                              ),
                                            ),
                                      ),
                                    ],
                                  ),
                                  SizedBox(width: w * 0.02),
                                  _FollowChip(
                                    isFollowing: widget.isFollowing,
                                    onTap: widget.onFollow,
                                  ),
                                  SizedBox(width: w * 0.02),
                                  Container(
                                    width: h * 0.045,
                                    height: h * 0.045,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: Colors.white.withValues(alpha: 0.12),
                                      border: Border.all(
                                        color: Colors.white.withValues(alpha: 0.25),
                                        width: 1.5,
                                      ),
                                    ),
                                    alignment: Alignment.center,
                                    child: Text(
                                      widget.reel.storeInitial,
                                      style: theme.textTheme.titleSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w800,
                                            color: Colors.white,
                                          ),
                                    ),
                                  ),
                                ],
                              ),

                              SizedBox(height: h * 0.018),
                              Text(
                                widget.reel.title,
                                style: theme.textTheme.bodyLarge?.copyWith(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                  height: 1.3,
                                ),
                                textAlign: TextAlign.right,
                              ),
                              SizedBox(height: h * 0.006),
                              Text(
                                widget.reel.subtitle,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: Colors.white.withValues(alpha: 0.8),
                                ),
                                textAlign: TextAlign.right,
                              ),
                              SizedBox(height: h * 0.012),

                              // المسافة والسعر
                              Row(
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  // Hide the distance chip until we actually
                                  // have a value — FeedReel.fromApi ships
                                  // `distanceKm: 0.0` by default because
                                  // reels don't carry store coordinates.
                                  // Showing "0.0 كم" was misleading.
                                  if (widget.reel.distanceKm > 0.0) ...[
                                    Container(
                                      padding: EdgeInsets.symmetric(
                                        horizontal: w * 0.025,
                                        vertical: h * 0.005,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.white.withValues(alpha: 0.1),
                                        borderRadius: BorderRadius.circular(
                                          h * 0.012,
                                        ),
                                        border: Border.all(
                                          color: Colors.white.withValues(alpha: 0.1),
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            '${widget.reel.distanceKm.toStringAsFixed(1)} كم',
                                            style: theme.textTheme.bodySmall
                                                ?.copyWith(
                                                  color: Colors.white.withValues(alpha:
                                                    0.9,
                                                  ),
                                                ),
                                          ),
                                          SizedBox(width: w * 0.008),
                                          Icon(
                                            Icons.location_on_outlined,
                                            size: h * 0.018,
                                            color: Colors.white.withValues(alpha: 0.8),
                                          ),
                                        ],
                                      ),
                                    ),
                                    SizedBox(width: w * 0.02),
                                  ],
                                  Flexible(
                                    child: Text(
                                      widget.reel.priceLabel,
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            color: Colors.white.withValues(alpha: 
                                              0.8,
                                            ),
                                          ),
                                      textAlign: TextAlign.right,
                                    ),
                                  ),
                                ],
                              ),

                              SizedBox(height: h * 0.018),

                              // CTA
                              AnimatedBuilder(
                                animation: _ctaPulseController,
                                builder: (_, child) => Transform.scale(
                                  scale: _ctaScale.value,
                                  child: child,
                                ),
                                child: GestureDetector(
                                  onTap: widget.onOpenStore,
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(h * 0.018),
                                    child: BackdropFilter(
                                      filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                                      child: Container(
                                        width: double.infinity,
                                        padding: EdgeInsets.symmetric(
                                          vertical: h * 0.015,
                                        ),
                                        decoration: BoxDecoration(
                                          color: Colors.white.withValues(alpha: 0.1),
                                          borderRadius: BorderRadius.circular(
                                            h * 0.018,
                                          ),
                                          border: Border.all(
                                            color: Colors.white.withValues(alpha: 0.3),
                                          ),
                                          boxShadow: [
                                            BoxShadow(
                                              color: AppColors.teal.withValues(alpha: 0.15),
                                              blurRadius: h * 0.02,
                                              offset: Offset(0, h * 0.006),
                                            ),
                                          ],
                                        ),
                                        child: Center(
                                          child: Text(
                                            widget.reel.cta,
                                            style: theme.textTheme.labelLarge
                                                ?.copyWith(
                                                  color: Colors.white,
                                                  fontWeight: FontWeight.w800,
                                                ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),

                  SizedBox(width: w * 0.035),

                  // الأزرار الجانبية
                  AnimatedBuilder(
                    animation: Listenable.merge([
                      _actionsController,
                      _likeBounceController,
                      _saveBounceController,
                    ]),
                    builder: (_, _) => Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _buildAction(
                          0,
                          widget.isLiked
                              ? Icons.favorite
                              : Icons.favorite_border,
                          widget.isLiked,
                          Colors.redAccent,
                          widget.formatLikes(_displayLikes),
                          _likeBounce.value,
                          _onLikeTap,
                        ),
                        SizedBox(height: h * 0.016),
                        _buildAction(
                          1,
                          widget.isSaved
                              ? Icons.bookmark
                              : Icons.bookmark_border,
                          widget.isSaved,
                          AppColors.teal,
                          widget.formatLikes(_displaySaves),
                          _saveBounce.value,
                          _onSaveTap,
                        ),
                        SizedBox(height: h * 0.016),
                        _buildAction(
                          2,
                          Icons.share_outlined,
                          false,
                          Colors.white,
                          'مشاركة',
                          1.0,
                          () {
                            HapticFeedback.selectionClick();
                            widget.onShare();
                          },
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // Double Tap Heart
            if (_showHeart)
              Center(
                child: AnimatedBuilder(
                  animation: _heartController,
                  builder: (_, _) => Opacity(
                    opacity: _heartOpacity.value,
                    child: Transform.scale(
                      scale: _heartScale.value,
                      child: Icon(
                        Icons.favorite,
                        color: Colors.white,
                        size: h * 0.12,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildAction(
    int i,
    IconData icon,
    bool active,
    Color activeColor,
    String label,
    double bounceScale,
    VoidCallback onTap,
  ) {
    final h = Responsive.height(context);
    return SlideTransition(
      position: _actionSlide(i),
      child: FadeTransition(
        opacity: _actionOpacity(i),
        child: Transform.scale(
          scale: bounceScale,
          child: Column(
            children: [
              GestureDetector(
                onTap: onTap,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
                    child: Container(
                      padding: EdgeInsets.all(h * 0.012),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white.withValues(alpha: 0.15),
                        border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
                      ),
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 200),
                        transitionBuilder: (c, a) =>
                            ScaleTransition(scale: a, child: c),
                        child: Icon(
                          icon,
                          key: ValueKey(icon.codePoint),
                          color: active ? activeColor : Colors.white,
                          size: h * 0.026,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              SizedBox(height: h * 0.004),
              Text(
                label,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Colors.white.withValues(alpha: 0.9),
                  fontSize: h * 0.013,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _startFlashDealTimer() {
    _flashDealTimer?.cancel();
    _flashDealTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      if (_flashSecondsRemaining > 0) {
        setState(() {
          _flashSecondsRemaining--;
        });
      } else {
        _flashDealTimer?.cancel();
      }
    });
  }

  String _formatDuration(int seconds) {
    if (seconds <= 0) return "00:00:00";
    final h = seconds ~/ 3600;
    final m = (seconds % 3600) ~/ 60;
    final s = seconds % 60;
    return "${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}";
  }

  Widget _buildFlashDealOverlay() {
    final deal = widget.reel.flashDeal!;
    final theme = Theme.of(context);
    final isRtl = Directionality.of(context) == TextDirection.rtl;
    
    final remainingStock = (deal.maxBuyers - deal.buyersCount).clamp(0, deal.maxBuyers);
    final stockProgress = deal.maxBuyers > 0 ? remainingStock / deal.maxBuyers : 0.0;
    
    return AnimatedBuilder(
      animation: _ctaPulseController,
      builder: (context, child) {
        // Value goes from 0.0 to 1.0. Let's map it to create a pulsing glow:
        final pulseVal = 0.3 + 0.5 * (sin(_ctaPulseController.value * 2 * pi) + 1.0) / 2.0;
        return GestureDetector(
          onTap: () {
            final tag = ReelProductTag(
              id: deal.id,
              productId: deal.productId,
              productName: deal.productName,
              productPrice: deal.originalPrice,
              productDiscountPrice: deal.flashPrice,
              x: 0.5,
              y: 0.5,
            );
            _openQuickBuy(tag);
          },
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.65),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: Colors.redAccent.withValues(alpha: pulseVal),
                    width: 1.5,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.redAccent.withValues(alpha: pulseVal * 0.4),
                      blurRadius: 8 + 6 * pulseVal,
                      spreadRadius: 1 + 2 * pulseVal,
                    ),
                  ],
                ),
                child: child,
              ),
            ),
          ),
        );
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.bolt_rounded,
                color: Colors.redAccent,
                size: 20,
              ),
              const SizedBox(width: 4),
              Text(
                isRtl ? 'عرض خاطف!' : 'Flash Deal!',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                  fontFamily: 'Cairo',
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            _formatDuration(_flashSecondsRemaining),
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w900,
              fontSize: 16,
              letterSpacing: 1.0,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            isRtl ? 'متبقي $remainingStock قطع فقط!' : 'Only $remainingStock left!',
            style: const TextStyle(
              color: Colors.white70,
              fontWeight: FontWeight.bold,
              fontSize: 9,
              fontFamily: 'Cairo',
            ),
          ),
          const SizedBox(height: 4),
          SizedBox(
            width: 100,
            height: 4,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(2),
              child: LinearProgressIndicator(
                value: stockProgress,
                backgroundColor: Colors.white24,
                valueColor: const AlwaysStoppedAnimation<Color>(Colors.redAccent),
              ),
            ),
          ),
        ],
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
    final h = Responsive.height(context);
    final w = Responsive.width(context);
    return GestureDetector(
      onTap: () {
        HapticFeedback.lightImpact();
        onTap();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: EdgeInsets.symmetric(
          horizontal: w * 0.03,
          vertical: h * 0.006,
        ),
        decoration: BoxDecoration(
          color: isFollowing
              ? Colors.white.withValues(alpha: 0.12)
              : AppColors.teal,
          borderRadius: BorderRadius.circular(h * 0.014),
          border: Border.all(
            color: isFollowing
                ? Colors.white.withValues(alpha: 0.2)
                : Colors.transparent,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
              child: Icon(
                isFollowing ? Icons.check_rounded : Icons.add_rounded,
                key: ValueKey(isFollowing),
                size: h * 0.016,
                color: Colors.white,
              ),
            ),
            SizedBox(width: w * 0.01),
            Text(
              isFollowing ? 'متابَع' : 'متابعة',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.w700,
                fontSize: h * 0.013,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HotspotPulseButton extends StatefulWidget {
  final ReelProductTag tag;
  final VoidCallback onTap;

  const _HotspotPulseButton({
    required this.tag,
    required this.onTap,
  });

  @override
  State<_HotspotPulseButton> createState() => _HotspotPulseButtonState();
}

class _HotspotPulseButtonState extends State<_HotspotPulseButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseController;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..repeat();
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isRtl = Directionality.of(context) == TextDirection.rtl;
    
    return GestureDetector(
      onTap: () {
        HapticFeedback.mediumImpact();
        widget.onTap();
      },
      child: Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          // Outer pulsing glow 1
          AnimatedBuilder(
            animation: _pulseController,
            builder: (context, child) {
              final progress = _pulseController.value;
              return Opacity(
                opacity: (1.0 - progress).clamp(0.0, 1.0),
                child: Transform.scale(
                  scale: 1.0 + (progress * 1.5),
                  child: Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: AppColors.teal.withValues(alpha: 0.6),
                        width: 3,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.teal.withValues(alpha: 0.3),
                          blurRadius: 10,
                          spreadRadius: 2,
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
          
          // Outer pulsing glow 2 (delayed offset)
          AnimatedBuilder(
            animation: _pulseController,
            builder: (context, child) {
              final progress = (_pulseController.value + 0.5) % 1.0;
              return Opacity(
                opacity: (1.0 - progress).clamp(0.0, 1.0),
                child: Transform.scale(
                  scale: 1.0 + (progress * 1.5),
                  child: Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.5),
                        width: 2,
                      ),
                    ),
                  ),
                ),
              );
            },
          ),

          // Central solid button
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.teal,
              border: Border.all(color: Colors.white, width: 2),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.3),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: const Icon(
              Icons.shopping_bag,
              color: Colors.white,
              size: 14,
            ),
          ),

          // Sliding/glassmorphic product card label
          Positioned(
            left: isRtl ? null : 36,
            right: isRtl ? 36 : null,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.25),
                      width: 1,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (widget.tag.productImage != null && widget.tag.productImage!.isNotEmpty) ...[
                        ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: Image.network(
                            UploadApi.fullUrl(widget.tag.productImage!),
                            width: 20,
                            height: 20,
                            fit: BoxFit.cover,
                            errorBuilder: (c, e, s) => const Icon(
                              Icons.image,
                              size: 14,
                              color: Colors.white70,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                      ],
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            widget.tag.productName,
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 10,
                            ),
                          ),
                          const SizedBox(height: 1),
                          Text(
                            widget.tag.productDiscountPrice != null
                                ? '${widget.tag.productDiscountPrice} د.أ'
                                : '${widget.tag.productPrice} د.أ',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: AppColors.teal,
                              fontWeight: FontWeight.w800,
                              fontSize: 9,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}


