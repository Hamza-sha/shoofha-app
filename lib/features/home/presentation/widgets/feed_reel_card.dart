// ignore_for_file: deprecated_member_use

import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:shoofha/core/responsive/responsive.dart';
import 'package:shoofha/core/theme/app_colors.dart';
import 'package:shoofha/features/feed/application/feed_state.dart';

class FeedReelCard extends StatefulWidget {
  final FeedReel reel;
  final bool isLiked, isSaved, isFollowing;
  final double paddingTop;
  final VoidCallback onLike, onSave, onShare, onFollow, onOpenStore;
  final String Function(int) formatLikes;

  const FeedReelCard({
    super.key,
    required this.reel,
    required this.isLiked,
    required this.isSaved,
    required this.isFollowing,
    required this.paddingTop,
    required this.onLike,
    required this.onSave,
    required this.onShare,
    required this.onFollow,
    required this.onOpenStore,
    required this.formatLikes,
  });

  @override
  State<FeedReelCard> createState() => _FeedReelCardState();
}

class _FeedReelCardState extends State<FeedReelCard>
    with TickerProviderStateMixin {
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

  @override
  void initState() {
    super.initState();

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

  @override
  void dispose() {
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
      if (s == AnimationStatus.completed && mounted)
        setState(() => _showHeart = false);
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
            // Subtle animated gradient overlay
            Positioned.fill(
              child: AnimatedBuilder(
                animation: _ctaPulseController,
                builder: (_, __) => Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topRight,
                      end: Alignment.bottomLeft,
                      colors: [
                        Colors.transparent,
                        Colors.black.withOpacity(
                          0.1 + _ctaPulseController.value * 0.05,
                        ),
                        Colors.black.withOpacity(0.4),
                      ],
                    ),
                  ),
                ),
              ),
            ),

            // المحتوى
            Positioned(
              left: w * 0.04,
              right: w * 0.04,
              bottom: h * 0.02,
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
                                      color: Colors.white.withOpacity(0.12),
                                      border: Border.all(
                                        color: Colors.white.withOpacity(0.25),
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
                                  Container(
                                    padding: EdgeInsets.symmetric(
                                      horizontal: w * 0.025,
                                      vertical: h * 0.005,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withOpacity(0.1),
                                      borderRadius: BorderRadius.circular(
                                        h * 0.012,
                                      ),
                                      border: Border.all(
                                        color: Colors.white.withOpacity(0.1),
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          '${widget.reel.distanceKm.toStringAsFixed(1)} كم',
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                                color: Colors.white.withOpacity(
                                                  0.9,
                                                ),
                                              ),
                                        ),
                                        SizedBox(width: w * 0.008),
                                        Icon(
                                          Icons.location_on_outlined,
                                          size: h * 0.018,
                                          color: Colors.white.withOpacity(0.8),
                                        ),
                                      ],
                                    ),
                                  ),
                                  SizedBox(width: w * 0.02),
                                  Flexible(
                                    child: Text(
                                      widget.reel.priceLabel,
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            color: Colors.white.withOpacity(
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
                                        h * 0.018,
                                      ),
                                      boxShadow: [
                                        BoxShadow(
                                          color: AppColors.teal.withOpacity(
                                            0.3,
                                          ),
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
                    builder: (_, __) => Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _buildAction(
                          0,
                          widget.isLiked
                              ? Icons.favorite
                              : Icons.favorite_border,
                          widget.isLiked,
                          Colors.redAccent,
                          widget.formatLikes(widget.reel.likes),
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
                          widget.formatLikes(widget.reel.saves),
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
                  builder: (_, __) => Opacity(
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
                child: Container(
                  padding: EdgeInsets.all(h * 0.012),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.black.withValues(alpha: 0.4),
                    border: Border.all(color: Colors.white.withOpacity(0.08)),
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
              SizedBox(height: h * 0.004),
              Text(
                label,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Colors.white.withOpacity(0.9),
                  fontSize: h * 0.013,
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
