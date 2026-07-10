import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:shoofha/core/theme/app_colors.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});
  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with TickerProviderStateMixin {
  Timer? _navTimer;
  late final AnimationController _bgController;
  late final AnimationController _ringController;
  late final Animation<double> _ringScale, _ringOpacity;
  late final AnimationController _logoController;
  late final Animation<double> _logoScale, _logoOpacity;
  late final AnimationController _textController;
  late final Animation<double> _textOpacity;
  late final Animation<Offset> _textSlide;
  late final AnimationController _shimmerController;
  late final AnimationController _taglineController;
  late final Animation<double> _taglineOpacity;
  late final AnimationController _pulseController;
  late final Animation<double> _pulseScale, _pulseOpacity;

  @override
  void initState() {
    super.initState();
    _bgController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 6),
    )..repeat(reverse: true);
    _ringController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _ringScale = Tween<double>(begin: 0.4, end: 1.0).animate(
      CurvedAnimation(parent: _ringController, curve: Curves.easeOutCubic),
    );
    _ringOpacity = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _ringController,
        curve: const Interval(0.0, 0.5, curve: Curves.easeOut),
      ),
    );
    _logoController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _logoScale = Tween<double>(begin: 0.5, end: 1.0).animate(
      CurvedAnimation(parent: _logoController, curve: Curves.easeOutBack),
    );
    _logoOpacity = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _logoController,
        curve: const Interval(0.0, 0.5, curve: Curves.easeOut),
      ),
    );
    _textController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );
    _textOpacity = Tween<double>(
      begin: 0.0,
      end: 1.0,
    ).animate(CurvedAnimation(parent: _textController, curve: Curves.easeOut));
    _textSlide = Tween<Offset>(begin: const Offset(0, 0.25), end: Offset.zero)
        .animate(
          CurvedAnimation(parent: _textController, curve: Curves.easeOutCubic),
        );
    _shimmerController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    );
    _taglineController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _taglineOpacity = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _taglineController, curve: Curves.easeOut),
    );
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    );
    _pulseScale = Tween<double>(
      begin: 1.0,
      end: 1.4,
    ).animate(CurvedAnimation(parent: _pulseController, curve: Curves.easeOut));
    _pulseOpacity = Tween<double>(
      begin: 0.25,
      end: 0.0,
    ).animate(CurvedAnimation(parent: _pulseController, curve: Curves.easeOut));
    _startSequence();
  }

  Future<void> _startSequence() async {
    await Future<void>.delayed(const Duration(milliseconds: 200));
    if (!mounted) return;
    _ringController.forward();
    await Future<void>.delayed(const Duration(milliseconds: 200));
    if (!mounted) return;
    _logoController.forward();
    await Future<void>.delayed(const Duration(milliseconds: 500));
    if (!mounted) return;
    _textController.forward();
    await Future<void>.delayed(const Duration(milliseconds: 300));
    if (!mounted) return;
    _shimmerController.forward();
    await Future<void>.delayed(const Duration(milliseconds: 200));
    if (!mounted) return;
    _taglineController.forward();
    await Future<void>.delayed(const Duration(milliseconds: 300));
    if (!mounted) return;
    _pulseController.forward();
    _navTimer = Timer(const Duration(milliseconds: 1000), () {
      if (mounted) context.go('/app');
    });
  }

  @override
  void dispose() {
    _navTimer?.cancel();
    _bgController.dispose();
    _ringController.dispose();
    _logoController.dispose();
    _textController.dispose();
    _shimmerController.dispose();
    _taglineController.dispose();
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isLight = theme.brightness == Brightness.light;
    final size = MediaQuery.sizeOf(context);
    final w = size.width;
    final h = size.height;
    final logoSize = w * 0.28;
    final ringSize = logoSize * 1.4;
    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(
            child: AnimatedBuilder(
              animation: _bgController,
              builder: (_, _) => CustomPaint(
                painter: _SplashBg(
                  progress: _bgController.value,
                  brightness: theme.brightness,
                ),
              ),
            ),
          ),
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: ringSize * 1.4,
                  height: ringSize * 1.4,
                  child: AnimatedBuilder(
                    animation: Listenable.merge([
                      _ringController,
                      _logoController,
                      _pulseController,
                    ]),
                    builder: (_, _) => Stack(
                      alignment: Alignment.center,
                      children: [
                        if (_pulseController.isAnimating ||
                            _pulseController.isCompleted)
                          FadeTransition(
                            opacity: _pulseOpacity,
                            child: ScaleTransition(
                              scale: _pulseScale,
                              child: Container(
                                width: ringSize,
                                height: ringSize,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: AppColors.teal.withValues(alpha: 0.3),
                                    width: 1.5,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        FadeTransition(
                          opacity: _ringOpacity,
                          child: ScaleTransition(
                            scale: _ringScale,
                            child: Container(
                              width: ringSize,
                              height: ringSize,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: AppColors.teal.withValues(alpha: 
                                    isLight ? 0.12 : 0.08,
                                  ),
                                  width: h * 0.002,
                                ),
                              ),
                            ),
                          ),
                        ),
                        FadeTransition(
                          opacity: _logoOpacity,
                          child: ScaleTransition(
                            scale: _logoScale,
                            child: Container(
                              width: logoSize,
                              height: logoSize,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: isLight ? Colors.white : cs.surface,
                                boxShadow: [
                                  BoxShadow(
                                    color: AppColors.navy.withValues(alpha: 
                                      isLight ? 0.14 : 0.5,
                                    ),
                                    blurRadius: h * 0.05,
                                    offset: Offset(0, h * 0.015),
                                  ),
                                  BoxShadow(
                                    color: AppColors.teal.withValues(alpha: 
                                      isLight ? 0.1 : 0.15,
                                    ),
                                    blurRadius: h * 0.07,
                                    spreadRadius: h * 0.005,
                                  ),
                                ],
                              ),
                              child: Padding(
                                padding: EdgeInsets.all(w * 0.05),
                                child: Image.asset(
                                  'assets/logo/shoofha_icon.png',
                                  fit: BoxFit.contain,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                SizedBox(height: h * 0.035),
                SlideTransition(
                  position: _textSlide,
                  child: FadeTransition(
                    opacity: _textOpacity,
                    child: AnimatedBuilder(
                      animation: _shimmerController,
                      builder: (_, _) {
                        final sx = -1.0 + (_shimmerController.value * 3.0);
                        return ShaderMask(
                          shaderCallback: (b) => LinearGradient(
                            begin: Alignment(sx, 0),
                            end: Alignment(sx + 1, 0),
                            colors: [
                              isLight ? AppColors.navy : Colors.white,
                              AppColors.teal.withValues(alpha: 0.9),
                              isLight ? AppColors.navy : Colors.white,
                            ],
                            stops: const [0.0, 0.5, 1.0],
                          ).createShader(b),
                          blendMode: BlendMode.srcIn,
                          child: Text(
                            'Shoofha',
                            style: theme.textTheme.headlineMedium?.copyWith(
                              fontWeight: FontWeight.w900,
                              letterSpacing: w * 0.004,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                SizedBox(height: h * 0.01),
                FadeTransition(
                  opacity: _taglineOpacity,
                  child: Text(
                    'Shop. Discover. Connect.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: cs.onSurface.withValues(alpha: 0.4),
                      fontWeight: FontWeight.w500,
                      letterSpacing: w * 0.003,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SplashBg extends CustomPainter {
  final double progress;
  final Brightness brightness;
  _SplashBg({required this.progress, required this.brightness});
  @override
  void paint(Canvas canvas, Size size) {
    final isLight = brightness == Brightness.light;
    final w = size.width;
    final h = size.height;
    canvas.drawRect(
      Rect.fromLTWH(0, 0, w, h),
      Paint()..color = isLight ? Colors.white : const Color(0xFF050816),
    );
    final bx = w * (0.78 + sin(progress * pi) * 0.1);
    final by = h * (0.1 + sin(progress * pi * 0.8) * 0.05);
    canvas.drawCircle(
      Offset(bx, by),
      w * 0.5,
      Paint()
        ..shader =
            RadialGradient(
              colors: [
                AppColors.navy.withValues(alpha: isLight ? 0.06 : 0.12),
                AppColors.purple.withValues(alpha: isLight ? 0.02 : 0.04),
                Colors.transparent,
              ],
              stops: const [0.0, 0.5, 1.0],
            ).createShader(
              Rect.fromCircle(center: Offset(bx, by), radius: w * 0.5),
            ),
    );
    final b2x = w * (0.15 + cos(progress * pi * 0.6) * 0.08);
    final b2y = h * (0.7 + sin(progress * pi * 0.5) * 0.06);
    canvas.drawCircle(
      Offset(b2x, b2y),
      w * 0.4,
      Paint()
        ..shader =
            RadialGradient(
              colors: [
                AppColors.teal.withValues(alpha: isLight ? 0.05 : 0.08),
                Colors.transparent,
              ],
            ).createShader(
              Rect.fromCircle(center: Offset(b2x, b2y), radius: w * 0.4),
            ),
    );
    final dp = Paint()
      ..color = AppColors.teal.withValues(alpha: isLight ? 0.06 : 0.04);
    final rng = Random(42);
    for (int i = 0; i < 8; i++) {
      canvas.drawCircle(
        Offset(rng.nextDouble() * w, rng.nextDouble() * h),
        w * (0.003 + rng.nextDouble() * 0.007),
        dp,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _SplashBg o) =>
      o.progress != progress || o.brightness != brightness;
}
