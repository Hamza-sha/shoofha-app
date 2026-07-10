import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

class AuthHeader extends StatefulWidget {
  final bool showBack;
  final VoidCallback? onBack;

  const AuthHeader({super.key, this.showBack = false, this.onBack});

  @override
  State<AuthHeader> createState() => _AuthHeaderState();
}

class _AuthHeaderState extends State<AuthHeader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _logoOpacity;
  late final Animation<double> _logoScale;
  late final Animation<double> _backOpacity;

  @override
  void initState() {
    super.initState();

    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );

    _logoOpacity = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.0, 0.7, curve: Curves.easeOut),
      ),
    );

    _logoScale = Tween<double>(begin: 0.85, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.0, 0.7, curve: Curves.easeOutBack),
      ),
    );

    _backOpacity = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.3, 0.8, curve: Curves.easeOut),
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
    final size = MediaQuery.of(context).size;
    final cs = Theme.of(context).colorScheme;
    final primaryColor = cs.primary;

    final topInset = MediaQuery.paddingOf(context).top;
    final headerHeight = size.height * 0.22;

    final backSize = size.height * 0.045;
    final backRadius = backSize * 0.45;

    return SizedBox(
      height: headerHeight,
      child: Stack(
        children: [
          // الخلفية المنحنية العلوية
          Align(
            alignment: Alignment.topLeft,
            child: Container(
              width: size.width * 0.9,
              height: size.height * 0.28,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.only(
                  bottomRight: Radius.circular(size.width * 0.6),
                ),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    primaryColor.withValues(alpha: 0.2),
                    primaryColor.withValues(alpha: 0.05),
                  ],
                ),
              ),
            ),
          ),

          // زر الرجوع مع أنيميشن
          if (widget.showBack)
            PositionedDirectional(
              start: size.width * 0.04,
              top: topInset + size.height * 0.01,
              child: FadeTransition(
                opacity: _backOpacity,
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(backRadius),
                    onTap:
                        widget.onBack ??
                        () {
                          final router = GoRouter.of(context);
                          if (router.canPop()) {
                            router.pop();
                          } else {
                            router.go('/welcome');
                          }
                        },
                    child: Container(
                      width: backSize,
                      height: backSize,
                      decoration: BoxDecoration(
                        color: cs.surface.withValues(alpha: 
                          Theme.of(context).brightness == Brightness.light
                              ? 0.65
                              : 0.18,
                        ),
                        borderRadius: BorderRadius.circular(backRadius),
                        border: Border.all(
                          color: cs.outline.withValues(alpha: 
                            Theme.of(context).brightness == Brightness.light
                                ? 0.25
                                : 0.18,
                          ),
                        ),
                      ),
                      child: Icon(
                        Directionality.of(context) == TextDirection.rtl
                            ? Icons.arrow_forward_ios_rounded
                            : Icons.arrow_back_ios_new_rounded,
                        size: backSize * 0.45,
                        color: cs.onSurface.withValues(alpha: 0.9),
                      ),
                    ),
                  ),
                ),
              ),
            ),

          // اللوغو مع scale + fade
          Align(
            alignment: Alignment.topCenter,
            child: Padding(
              padding: EdgeInsets.only(top: size.height * 0.05),
              child: FadeTransition(
                opacity: _logoOpacity,
                child: ScaleTransition(
                  scale: _logoScale,
                  child: Image.asset(
                    'assets/logo/shoofha_logo.png',
                    height: size.height * 0.06,
                    fit: BoxFit.contain,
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
