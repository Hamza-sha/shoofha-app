import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:shoofha/core/theme/app_colors.dart';
import 'package:shoofha/core/localization/app_localizations.dart';
import 'package:shoofha/features/auth/application/auth_notifier.dart';

class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});
  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen>
    with TickerProviderStateMixin {
  late final AnimationController _bgController;
  late final AnimationController _logoController;
  late final Animation<double> _logoScale, _logoOpacity;
  late final AnimationController _contentController;
  late final AnimationController _buttonsController;

  @override
  void initState() {
    super.initState();
    _bgController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 8),
    )..repeat(reverse: true);
    _logoController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
    _logoScale = Tween<double>(begin: 0.6, end: 1.0).animate(
      CurvedAnimation(parent: _logoController, curve: Curves.easeOutBack),
    );
    _logoOpacity = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _logoController,
        curve: const Interval(0.0, 0.6, curve: Curves.easeOut),
      ),
    );
    _contentController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _buttonsController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );
    _start();
  }

  Future<void> _start() async {
    await Future<void>.delayed(const Duration(milliseconds: 150));
    if (!mounted) return;
    _logoController.forward();
    await Future<void>.delayed(const Duration(milliseconds: 500));
    if (!mounted) return;
    _contentController.forward();
    await Future<void>.delayed(const Duration(milliseconds: 400));
    if (!mounted) return;
    _buttonsController.forward();
  }

  @override
  void dispose() {
    _bgController.dispose();
    _logoController.dispose();
    _contentController.dispose();
    _buttonsController.dispose();
    super.dispose();
  }

  Animation<double> _so(AnimationController c, int i, int t) {
    final s = (i / t) * 0.5;
    final e = (s + 0.5).clamp(0.0, 1.0);
    return Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: c,
        curve: Interval(s, e, curve: Curves.easeOut),
      ),
    );
  }

  Animation<Offset> _ss(AnimationController c, int i, int t) {
    final s = (i / t) * 0.5;
    final e = (s + 0.5).clamp(0.0, 1.0);
    return Tween<Offset>(
      begin: const Offset(0, 0.06),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: c,
        curve: Interval(s, e, curve: Curves.easeOutCubic),
      ),
    );
  }

  Widget _stag(AnimationController c, int i, int t, {required Widget child}) =>
      AnimatedBuilder(
        animation: c,
        builder: (_, _) => SlideTransition(
          position: _ss(c, i, t),
          child: FadeTransition(opacity: _so(c, i, t), child: child),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isLight = theme.brightness == Brightness.light;
    final size = MediaQuery.sizeOf(context);
    final w = size.width;
    final h = size.height;
    final features = [
      (Icons.storefront_outlined, AppLocalizations.of(context).tr('welcome_feature_1')),
      (Icons.play_circle_outline_rounded, AppLocalizations.of(context).tr('welcome_feature_2')),
      (Icons.favorite_border_rounded, AppLocalizations.of(context).tr('welcome_feature_3')),
      (Icons.notifications_none_rounded, AppLocalizations.of(context).tr('welcome_feature_4')),
    ];
    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(
            child: AnimatedBuilder(
              animation: _bgController,
              builder: (_, _) => CustomPaint(
                painter: _WBg(
                  progress: _bgController.value,
                  brightness: theme.brightness,
                ),
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: w * 0.07),
              child: Column(
                children: [
                  SizedBox(height: h * 0.06),
                  FadeTransition(
                    opacity: _logoOpacity,
                    child: ScaleTransition(
                      scale: _logoScale,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: h * 0.1,
                            height: h * 0.1,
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
                                  color: AppColors.teal.withValues(alpha: 0.1),
                                  blurRadius: h * 0.07,
                                  spreadRadius: h * 0.005,
                                ),
                              ],
                            ),
                            child: Padding(
                              padding: EdgeInsets.all(h * 0.02),
                              child: Image.asset(
                                'assets/logo/shoofha_icon.png',
                                fit: BoxFit.contain,
                              ),
                            ),
                          ),
                          SizedBox(height: h * 0.015),
                          Text(
                            'Shoofha',
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w900,
                              letterSpacing: 1,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  SizedBox(height: h * 0.04),
                  _stag(
                    _contentController,
                    0,
                    5,
                    child: Text(
                      AppLocalizations.of(context).tr('welcome_title'),
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w900,
                        letterSpacing: -0.5,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                  SizedBox(height: h * 0.008),
                  _stag(
                    _contentController,
                    0,
                    5,
                    child: Text(
                      AppLocalizations.of(context).tr('welcome_subtitle'),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: cs.onSurface.withValues(alpha: 0.5),
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                  SizedBox(height: h * 0.035),
                  ...List.generate(
                    features.length,
                    (i) => _stag(
                      _contentController,
                      i + 1,
                      5,
                      child: Padding(
                        padding: EdgeInsets.only(bottom: h * 0.016),
                        child: Row(
                          children: [
                            Container(
                              width: h * 0.048,
                              height: h * 0.048,
                              decoration: BoxDecoration(
                                color: AppColors.teal.withValues(alpha: 
                                  isLight ? 0.08 : 0.12,
                                ),
                                borderRadius: BorderRadius.circular(h * 0.014),
                              ),
                              child: Icon(
                                features[i].$1,
                                size: h * 0.024,
                                color: AppColors.teal,
                              ),
                            ),
                            SizedBox(width: w * 0.035),
                            Expanded(
                              child: Text(
                                features[i].$2,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: cs.onSurface.withValues(alpha: 0.7),
                                  fontWeight: FontWeight.w500,
                                  height: 1.4,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const Spacer(),
                  _stag(
                    _buttonsController,
                    0,
                    3,
                    child: _PBtn(
                      label: AppLocalizations.of(context).tr('login'),
                      onTap: () => context.push('/login'),
                    ),
                  ),
                  SizedBox(height: h * 0.012),
                  _stag(
                    _buttonsController,
                    1,
                    3,
                    child: _OBtn(
                      label: AppLocalizations.of(context).tr('signup_title'),
                      onTap: () => context.push('/signup'),
                    ),
                  ),
                  SizedBox(height: h * 0.01),
                  _stag(
                    _buttonsController,
                    2,
                    3,
                    child: Center(
                      child: TextButton(
                        onPressed: () async {
                          await authNotifier.continueAsGuest();
                          if (context.mounted) context.go('/app');
                        },
                        child: Text(
                          AppLocalizations.of(context).tr('welcome_guest'),
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: AppColors.teal,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ),
                  SizedBox(height: h * 0.01),
                  _stag(
                    _buttonsController,
                    2,
                    3,
                    child: Center(
                      child: GestureDetector(
                        onLongPress: () => context.go('/admin-login'),
                        child: Text(
                          'v1.0.0',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: cs.onSurface.withValues(alpha: 0.15),
                            fontSize: h * 0.012,
                          ),
                        ),
                      ),
                    ),
                  ),
                  SizedBox(height: h * 0.02),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PBtn extends StatefulWidget {
  final String label;
  final VoidCallback onTap;
  const _PBtn({required this.label, required this.onTap});
  @override
  State<_PBtn> createState() => _PBtnState();
}

class _PBtnState extends State<_PBtn> with SingleTickerProviderStateMixin {
  double _s = 1.0;
  late final AnimationController _sh;
  @override
  void initState() {
    super.initState();
    _sh = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2000),
    )..repeat();
  }

  @override
  void dispose() {
    _sh.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final h = MediaQuery.sizeOf(context).height;
    return GestureDetector(
      onTapDown: (_) => setState(() => _s = 0.96),
      onTapUp: (_) => setState(() => _s = 1.0),
      onTapCancel: () => setState(() => _s = 1.0),
      onTap: () {
        HapticFeedback.lightImpact();
        widget.onTap();
      },
      child: AnimatedScale(
        scale: _s,
        duration: const Duration(milliseconds: 100),
        child: Container(
          width: double.infinity,
          height: h * 0.065,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(h * 0.018),
            gradient: const LinearGradient(
              colors: [AppColors.navy, AppColors.purple],
              begin: Alignment.centerRight,
              end: Alignment.centerLeft,
            ),
            boxShadow: [
              BoxShadow(
                color: AppColors.navy.withValues(alpha: 0.3),
                blurRadius: h * 0.025,
                offset: Offset(0, h * 0.01),
              ),
            ],
          ),
          child: AnimatedBuilder(
            animation: _sh,
            builder: (_, _) {
              final sx = -1.0 + (_sh.value * 3.0);
              return ShaderMask(
                shaderCallback: (b) => LinearGradient(
                  begin: Alignment(sx, 0),
                  end: Alignment(sx + 1, 0),
                  colors: [
                    Colors.white,
                    Colors.white.withValues(alpha: 0.6),
                    Colors.white,
                  ],
                  stops: const [0.0, 0.5, 1.0],
                ).createShader(b),
                blendMode: BlendMode.srcIn,
                child: Center(
                  child: Text(
                    widget.label,
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _OBtn extends StatefulWidget {
  final String label;
  final VoidCallback onTap;
  const _OBtn({required this.label, required this.onTap});
  @override
  State<_OBtn> createState() => _OBtnState();
}

class _OBtnState extends State<_OBtn> {
  double _s = 1.0;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final h = MediaQuery.sizeOf(context).height;
    return GestureDetector(
      onTapDown: (_) => setState(() => _s = 0.96),
      onTapUp: (_) => setState(() => _s = 1.0),
      onTapCancel: () => setState(() => _s = 1.0),
      onTap: () {
        HapticFeedback.lightImpact();
        widget.onTap();
      },
      child: AnimatedScale(
        scale: _s,
        duration: const Duration(milliseconds: 100),
        child: Container(
          width: double.infinity,
          height: h * 0.065,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(h * 0.018),
            border: Border.all(color: cs.outline.withValues(alpha: 0.2)),
          ),
          child: Center(
            child: Text(
              widget.label,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _WBg extends CustomPainter {
  final double progress;
  final Brightness brightness;
  _WBg({required this.progress, required this.brightness});
  @override
  void paint(Canvas canvas, Size size) {
    final isLight = brightness == Brightness.light;
    final w = size.width;
    final h = size.height;
    canvas.drawRect(
      Rect.fromLTWH(0, 0, w, h),
      Paint()..color = isLight ? Colors.white : const Color(0xFF050816),
    );
    final bx = w * (0.82 + sin(progress * pi) * 0.09);
    final by = h * (0.08 + sin(progress * pi * 0.7) * 0.04);
    canvas.drawCircle(
      Offset(bx, by),
      w * 0.45,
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
              Rect.fromCircle(center: Offset(bx, by), radius: w * 0.45),
            ),
    );
    final b2x = w * (0.12 + cos(progress * pi * 0.6) * 0.07);
    final b2y = h * (0.65 + sin(progress * pi * 0.4) * 0.05);
    canvas.drawCircle(
      Offset(b2x, b2y),
      w * 0.35,
      Paint()
        ..shader =
            RadialGradient(
              colors: [
                AppColors.teal.withValues(alpha: isLight ? 0.05 : 0.08),
                Colors.transparent,
              ],
            ).createShader(
              Rect.fromCircle(center: Offset(b2x, b2y), radius: w * 0.35),
            ),
    );
    final dp = Paint()
      ..color = AppColors.teal.withValues(alpha: isLight ? 0.05 : 0.04);
    final rng = Random(42);
    for (int i = 0; i < 7; i++) {
      canvas.drawCircle(
        Offset(rng.nextDouble() * w, rng.nextDouble() * h),
        w * (0.003 + rng.nextDouble() * 0.007),
        dp,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _WBg o) =>
      o.progress != progress || o.brightness != brightness;
}
