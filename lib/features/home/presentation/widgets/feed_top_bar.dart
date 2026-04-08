// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:shoofha/core/responsive/responsive.dart';
import 'package:shoofha/core/theme/app_colors.dart';

class FeedTopBar extends StatefulWidget {
  final String currentMode;
  final int unreadCount;
  final VoidCallback onForYouTap, onFollowingTap, onMessagesTap;

  const FeedTopBar({
    super.key,
    required this.currentMode,
    required this.unreadCount,
    required this.onForYouTap,
    required this.onFollowingTap,
    required this.onMessagesTap,
  });

  @override
  State<FeedTopBar> createState() => _FeedTopBarState();
}

class _FeedTopBarState extends State<FeedTopBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _opacity;
  late final Animation<Offset> _slide;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );
    _opacity = Tween<double>(
      begin: 0.0,
      end: 1.0,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOut));
    _slide = Tween<Offset>(
      begin: const Offset(0, -0.5),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic));
    Future<void>.delayed(const Duration(milliseconds: 200), () {
      if (mounted) _controller.forward();
    });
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

    return SlideTransition(
      position: _slide,
      child: FadeTransition(
        opacity: _opacity,
        child: Row(
          children: [
            // الاسم مع shimmer خفيف
            ShaderMask(
              shaderCallback: (b) => const LinearGradient(
                colors: [Colors.white, AppColors.teal, Colors.white],
                stops: [0.0, 0.5, 1.0],
              ).createShader(b),
              blendMode: BlendMode.srcIn,
              child: Text(
                'Shoofha',
                style: theme.textTheme.titleLarge?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.5,
                ),
              ),
            ),
            const Spacer(),

            // التابات
            Container(
              padding: EdgeInsets.all(h * 0.005),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.4),
                borderRadius: BorderRadius.circular(h * 0.016),
                border: Border.all(color: Colors.white.withOpacity(0.06)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _TabChip(
                    label: 'المتابَعون',
                    selected: widget.currentMode == 'following',
                    onTap: () {
                      HapticFeedback.selectionClick();
                      widget.onFollowingTap();
                    },
                  ),
                  SizedBox(width: w * 0.006),
                  _TabChip(
                    label: 'استكشاف',
                    selected: widget.currentMode == 'forYou',
                    onTap: () {
                      HapticFeedback.selectionClick();
                      widget.onForYouTap();
                    },
                  ),
                ],
              ),
            ),

            SizedBox(width: w * 0.035),

            // الرسائل
            GestureDetector(
              onTap: widget.onMessagesTap,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    padding: EdgeInsets.all(h * 0.009),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.3),
                      borderRadius: BorderRadius.circular(h * 0.013),
                      border: Border.all(color: Colors.white.withOpacity(0.06)),
                    ),
                    child: Icon(
                      Icons.chat_bubble_outline,
                      color: Colors.white,
                      size: h * 0.024,
                    ),
                  ),
                  if (widget.unreadCount > 0)
                    Positioned(
                      top: -h * 0.005,
                      right: -w * 0.01,
                      child: Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: w * 0.015,
                          vertical: h * 0.003,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.orange,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: Colors.black.withValues(alpha: 0.3),
                            width: 1.5,
                          ),
                        ),
                        child: Text(
                          widget.unreadCount > 99
                              ? '99+'
                              : '${widget.unreadCount}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            fontSize: h * 0.012,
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

class _TabChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _TabChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });
  @override
  Widget build(BuildContext context) {
    final h = Responsive.height(context);
    final w = Responsive.width(context);
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: EdgeInsets.symmetric(
          horizontal: w * 0.045,
          vertical: h * 0.006,
        ),
        decoration: BoxDecoration(
          color: selected ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(h * 0.012),
        ),
        child: Text(
          label,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: selected ? Colors.black : Colors.white.withOpacity(0.8),
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ),
    );
  }
}
