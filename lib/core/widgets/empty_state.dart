import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:shoofha/core/theme/app_colors.dart';

/// ويدجت حالة فارغة قابلة لإعادة الاستخدام مع أنيميشن وشخصية
class ShoofhaEmptyState extends StatefulWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Color? iconColor;
  final bool animate;

  const ShoofhaEmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.actionLabel,
    this.onAction,
    this.iconColor,
    this.animate = true,
  });

  // ---- سلة التسوق ----
  factory ShoofhaEmptyState.cart({
    Key? key,
    VoidCallback? onAction,
    bool animate = true,
  }) {
    return ShoofhaEmptyState(
      key: key,
      icon: Icons.shopping_cart_outlined,
      title: 'سلتك فاضية',
      subtitle: 'أضف منتجات من المتاجر اللي بتحبها',
      actionLabel: 'تصفح المتاجر',
      onAction: onAction,
      iconColor: AppColors.orange,
      animate: animate,
    );
  }

  // ---- الرسائل ----
  factory ShoofhaEmptyState.messages({
    Key? key,
    VoidCallback? onAction,
    bool animate = true,
  }) {
    return ShoofhaEmptyState(
      key: key,
      icon: Icons.chat_bubble_outline,
      title: 'ما في رسائل بعد',
      subtitle: 'ابدأ محادثة مع متجر أو صديق',
      actionLabel: 'ابدأ محادثة',
      onAction: onAction,
      iconColor: AppColors.teal,
      animate: animate,
    );
  }

  // ---- المفضلات ----
  factory ShoofhaEmptyState.favorites({
    Key? key,
    bool animate = true,
  }) {
    return ShoofhaEmptyState(
      key: key,
      icon: Icons.favorite_border,
      title: 'ما في مفضلات بعد',
      subtitle: 'احفظ المنتجات والمتاجر اللي بتعجبك',
      iconColor: AppColors.purple,
      animate: animate,
    );
  }

  // ---- البحث ----
  factory ShoofhaEmptyState.search({
    Key? key,
    bool animate = true,
  }) {
    return ShoofhaEmptyState(
      key: key,
      icon: Icons.search,
      title: 'ابحث عن شي يعجبك',
      subtitle: 'جرب كنب، عطور، ملابس...',
      iconColor: AppColors.teal,
      animate: animate,
    );
  }

  // ---- لا نتائج ----
  factory ShoofhaEmptyState.noResults({
    Key? key,
    required String query,
    bool animate = true,
  }) {
    return ShoofhaEmptyState(
      key: key,
      icon: Icons.search_off,
      title: 'ما لقينا نتائج لـ "$query"',
      subtitle: 'جرب كلمة ثانية',
      iconColor: AppColors.orange,
      animate: animate,
    );
  }

  // ---- الطلبات ----
  factory ShoofhaEmptyState.orders({
    Key? key,
    VoidCallback? onAction,
    bool animate = true,
  }) {
    return ShoofhaEmptyState(
      key: key,
      icon: Icons.receipt_long_outlined,
      title: 'ما في طلبات بعد',
      subtitle: 'طلباتك رح تظهر هون',
      actionLabel: 'تصفح المتاجر',
      onAction: onAction,
      iconColor: AppColors.navy,
      animate: animate,
    );
  }

  // ---- الإشعارات ----
  factory ShoofhaEmptyState.notifications({
    Key? key,
    bool animate = true,
  }) {
    return ShoofhaEmptyState(
      key: key,
      icon: Icons.notifications_none,
      title: 'ما في إشعارات',
      subtitle: 'الإشعارات الجديدة رح تظهر هون',
      iconColor: AppColors.purple,
      animate: animate,
    );
  }

  @override
  State<ShoofhaEmptyState> createState() => _ShoofhaEmptyStateState();
}

class _ShoofhaEmptyStateState extends State<ShoofhaEmptyState>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  // Entrance animations
  late final Animation<double> _iconScale;
  late final Animation<double> _iconFade;
  late final Animation<double> _titleSlide;
  late final Animation<double> _titleFade;
  late final Animation<double> _subtitleSlide;
  late final Animation<double> _subtitleFade;
  late final Animation<double> _buttonScale;
  late final Animation<double> _buttonFade;

  @override
  void initState() {
    super.initState();

    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );

    // Staggered entrance intervals
    _iconScale = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.0, 0.45, curve: Curves.elasticOut),
    );
    _iconFade = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.0, 0.25, curve: Curves.easeOut),
    );

    _titleSlide = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.25, 0.55, curve: Curves.easeOutCubic),
    );
    _titleFade = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.25, 0.50, curve: Curves.easeOut),
    );

    _subtitleSlide = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.40, 0.70, curve: Curves.easeOutCubic),
    );
    _subtitleFade = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.40, 0.65, curve: Curves.easeOut),
    );

    _buttonScale = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.55, 0.85, curve: Curves.elasticOut),
    );
    _buttonFade = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.55, 0.75, curve: Curves.easeOut),
    );

    if (widget.animate) {
      _controller.forward();
    } else {
      _controller.value = 1.0;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Color get _effectiveIconColor => widget.iconColor ?? AppColors.teal;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        return Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 40),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // ---- Icon with floating animation ----
                FadeTransition(
                  opacity: _iconFade,
                  child: ScaleTransition(
                    scale: _iconScale,
                    child: _FloatingWidget(
                      enabled: widget.animate,
                      child: _buildIconCircle(),
                    ),
                  ),
                ),
                const SizedBox(height: 24),

                // ---- Title ----
                FadeTransition(
                  opacity: _titleFade,
                  child: SlideTransition(
                    position: Tween<Offset>(
                      begin: const Offset(0, 0.3),
                      end: Offset.zero,
                    ).animate(_titleSlide),
                    child: Text(
                      widget.title,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
                const SizedBox(height: 8),

                // ---- Subtitle ----
                FadeTransition(
                  opacity: _subtitleFade,
                  child: SlideTransition(
                    position: Tween<Offset>(
                      begin: const Offset(0, 0.3),
                      end: Offset.zero,
                    ).animate(_subtitleSlide),
                    child: Text(
                      widget.subtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurface.withValues(alpha: 0.4),
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),

                // ---- Action Button ----
                if (widget.actionLabel != null) ...[
                  const SizedBox(height: 24),
                  FadeTransition(
                    opacity: _buttonFade,
                    child: ScaleTransition(
                      scale: _buttonScale,
                      child: _BounceTapButton(
                        label: widget.actionLabel!,
                        color: _effectiveIconColor,
                        onTap: widget.onAction,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildIconCircle() {
    final color = _effectiveIconColor;
    return Container(
      width: 96,
      height: 96,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: [
            color.withValues(alpha: 0.1),
            color.withValues(alpha: 0.05),
          ],
        ),
        border: Border.all(
          color: color.withValues(alpha: 0.2),
          width: 1.5,
        ),
      ),
      child: Icon(
        widget.icon,
        size: 40,
        color: color,
      ),
    );
  }
}

/// أنيميشن طفو خفيف 3 بكسل فوق وتحت
class _FloatingWidget extends StatefulWidget {
  final bool enabled;
  final Widget child;

  const _FloatingWidget({
    required this.enabled,
    required this.child,
  });

  @override
  State<_FloatingWidget> createState() => _FloatingWidgetState();
}

class _FloatingWidgetState extends State<_FloatingWidget>
    with SingleTickerProviderStateMixin {
  late final AnimationController _floatController;
  late final Animation<double> _floatAnimation;

  @override
  void initState() {
    super.initState();
    _floatController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    );
    _floatAnimation = Tween<double>(begin: 0, end: 1).animate(
      CurvedAnimation(parent: _floatController, curve: Curves.easeInOut),
    );

    if (widget.enabled) {
      _floatController.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _floatController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;

    return AnimatedBuilder(
      animation: _floatAnimation,
      builder: (context, child) {
        final offset = math.sin(_floatAnimation.value * math.pi) * 3.0;
        return Transform.translate(
          offset: Offset(0, -offset),
          child: child,
        );
      },
      child: widget.child,
    );
  }
}

/// زر مع أنيميشن ارتداد عند الضغط
class _BounceTapButton extends StatefulWidget {
  final String label;
  final Color color;
  final VoidCallback? onTap;

  const _BounceTapButton({
    required this.label,
    required this.color,
    this.onTap,
  });

  @override
  State<_BounceTapButton> createState() => _BounceTapButtonState();
}

class _BounceTapButtonState extends State<_BounceTapButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _bounceController;
  late final Animation<double> _scaleAnim;

  @override
  void initState() {
    super.initState();
    _bounceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 150),
      reverseDuration: const Duration(milliseconds: 150),
    );
    _scaleAnim = Tween<double>(begin: 1.0, end: 0.92).animate(
      CurvedAnimation(parent: _bounceController, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _bounceController.dispose();
    super.dispose();
  }

  void _handleTapDown(TapDownDetails _) => _bounceController.forward();

  void _handleTapUp(TapUpDetails _) {
    _bounceController.reverse();
    widget.onTap?.call();
  }

  void _handleTapCancel() => _bounceController.reverse();

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: _handleTapDown,
      onTapUp: _handleTapUp,
      onTapCancel: _handleTapCancel,
      child: ScaleTransition(
        scale: _scaleAnim,
        child: FilledButton(
          onPressed: widget.onTap,
          style: FilledButton.styleFrom(
            backgroundColor: widget.color,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 14),
          ),
          child: Text(
            widget.label,
            style: const TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: 14,
            ),
          ),
        ),
      ),
    );
  }
}
