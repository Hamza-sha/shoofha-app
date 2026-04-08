// ignore_for_file: deprecated_member_use

import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import 'package:shoofha/app/theme/app_theme.dart';
import 'package:shoofha/features/auth/application/auth_notifier.dart';

class OtpScreen extends StatefulWidget {
  const OtpScreen({super.key});
  @override
  State<OtpScreen> createState() => _OtpScreenState();
}

class _OtpScreenState extends State<OtpScreen> with TickerProviderStateMixin {
  static const _len = 4;
  static const _cooldown = 30;

  final List<TextEditingController> _ctrls = List.generate(
    _len,
    (_) => TextEditingController(),
  );
  final List<FocusNode> _focuses = List.generate(_len, (_) => FocusNode());

  Timer? _timer;
  int _seconds = _cooldown;
  bool _loading = false;
  String? _error;

  bool get _complete => _ctrls.every((c) => c.text.trim().length == 1);
  bool get _canResend => _seconds == 0 && !_loading;

  // ---- Animations ----
  late final AnimationController _bgController;
  late final AnimationController _logoController;
  late final Animation<double> _logoScale, _logoOpacity;
  late final AnimationController _formController;
  late final AnimationController _shakeController;
  late final AnimationController _successController;
  late final Animation<double> _successScale;
  late final List<AnimationController> _bounceControllers;
  late final List<Animation<double>> _bounceScales;

  // Stagger boxes
  late final AnimationController _boxesController;

  @override
  void initState() {
    super.initState();
    for (final c in _ctrls) c.addListener(_onChanged);
    _startTimer();

    _bgController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 8),
    )..repeat(reverse: true);

    _logoController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
    _logoScale = Tween<double>(begin: 0.7, end: 1.0).animate(
      CurvedAnimation(parent: _logoController, curve: Curves.easeOutBack),
    );
    _logoOpacity = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _logoController,
        curve: const Interval(0.0, 0.6, curve: Curves.easeOut),
      ),
    );

    _formController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
    _shakeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );

    _successController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
    );
    _successScale = Tween<double>(begin: 1.0, end: 1.06).animate(
      CurvedAnimation(parent: _successController, curve: Curves.easeOutBack),
    );

    _boxesController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );

    _bounceControllers = List.generate(
      _len,
      (_) => AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 220),
      ),
    );
    _bounceScales = List.generate(
      _len,
      (i) => TweenSequence<double>([
        TweenSequenceItem(tween: Tween(begin: 1.0, end: 1.18), weight: 40),
        TweenSequenceItem(tween: Tween(begin: 1.18, end: 0.92), weight: 30),
        TweenSequenceItem(tween: Tween(begin: 0.92, end: 1.0), weight: 30),
      ]).animate(_bounceControllers[i]),
    );

    _startEntrance();
  }

  Future<void> _startEntrance() async {
    await Future<void>.delayed(const Duration(milliseconds: 200));
    if (!mounted) return;
    _logoController.forward();
    await Future<void>.delayed(const Duration(milliseconds: 400));
    if (!mounted) return;
    _formController.forward();
    await Future<void>.delayed(const Duration(milliseconds: 200));
    if (!mounted) return;
    _boxesController.forward();
  }

  void _onChanged() {
    if (_error != null && mounted)
      setState(() => _error = null);
    else if (mounted)
      setState(() {});
  }

  void _startTimer() {
    _timer?.cancel();
    setState(() => _seconds = _cooldown);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      if (_seconds <= 1) {
        t.cancel();
        setState(() => _seconds = 0);
      } else
        setState(() => _seconds -= 1);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    for (final c in _ctrls) {
      c.removeListener(_onChanged);
      c.dispose();
    }
    for (final f in _focuses) f.dispose();
    _bgController.dispose();
    _logoController.dispose();
    _formController.dispose();
    _shakeController.dispose();
    _successController.dispose();
    _boxesController.dispose();
    for (final c in _bounceControllers) c.dispose();
    super.dispose();
  }

  void _onDigit(int i, String v) {
    if (v.trim().isEmpty) return;
    _ctrls[i].text = v.characters.last;
    _ctrls[i].selection = TextSelection.fromPosition(TextPosition(offset: 1));
    _bounceControllers[i].forward(from: 0.0);
    HapticFeedback.selectionClick();
    if (i < _len - 1)
      _focuses[i + 1].requestFocus();
    else
      FocusScope.of(context).unfocus();
  }

  void _onBack(int i) {
    if (_ctrls[i].text.isNotEmpty) {
      _ctrls[i].clear();
      return;
    }
    if (i > 0) {
      _focuses[i - 1].requestFocus();
      _ctrls[i - 1].clear();
    }
  }

  Future<void> _onResend() async {
    if (!_canResend) return;
    HapticFeedback.lightImpact();
    for (final c in _ctrls) c.clear();
    _focuses.first.requestFocus();
    _startTimer();
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('تم إرسال رمز جديد'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _onVerify() async {
    if (_loading) return;
    if (!_complete) {
      setState(() => _error = 'أدخل الرمز كامل');
      _shakeController.forward(from: 0.0);
      HapticFeedback.mediumImpact();
      return;
    }

    setState(() => _loading = true);
    try {
      _successController.forward();
      HapticFeedback.heavyImpact();
      await Future<void>.delayed(const Duration(milliseconds: 500));
      authNotifier.verifyOtpSuccess();
      if (mounted) context.go('/choose-interests');
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'رمز غير صحيح');
      _shakeController.forward(from: 0.0);
      HapticFeedback.mediumImpact();
    } finally {
      if (mounted) {
        _successController.reverse();
        setState(() => _loading = false);
      }
    }
  }

  Animation<double> _so(int i, int t) {
    final s = (i / t) * 0.5;
    final e = (s + 0.5).clamp(0.0, 1.0);
    return Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _formController,
        curve: Interval(s, e, curve: Curves.easeOut),
      ),
    );
  }

  Animation<Offset> _ss(int i, int t) {
    final s = (i / t) * 0.5;
    final e = (s + 0.5).clamp(0.0, 1.0);
    return Tween<Offset>(
      begin: const Offset(0, 0.06),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _formController,
        curve: Interval(s, e, curve: Curves.easeOutCubic),
      ),
    );
  }

  Widget _stag(int i, int t, {required Widget child}) => AnimatedBuilder(
    animation: _formController,
    builder: (_, __) => SlideTransition(
      position: _ss(i, t),
      child: FadeTransition(opacity: _so(i, t), child: child),
    ),
  );

  Animation<double> _boxScale(int i) {
    final s = i * 0.2;
    final e = (s + 0.5).clamp(0.0, 1.0);
    return Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _boxesController,
        curve: Interval(s, e, curve: Curves.easeOutBack),
      ),
    );
  }

  Animation<double> _boxOpacity(int i) {
    final s = i * 0.2;
    final e = (s + 0.4).clamp(0.0, 1.0);
    return Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _boxesController,
        curve: Interval(s, e, curve: Curves.easeOut),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isLight = theme.brightness == Brightness.light;
    final size = MediaQuery.sizeOf(context);
    final w = size.width;
    final h = size.height;
    final boxSize = w * 0.16;
    const total = 5;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        body: Stack(
          children: [
            // خلفية
            Positioned.fill(
              child: AnimatedBuilder(
                animation: _bgController,
                builder: (_, __) => CustomPaint(
                  painter: _BgPainter(
                    progress: _bgController.value,
                    brightness: theme.brightness,
                  ),
                ),
              ),
            ),

            SafeArea(
              child: SingleChildScrollView(
                padding: EdgeInsets.symmetric(horizontal: w * 0.07),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(height: h * 0.06),

                    // اللوجو
                    Center(
                      child: FadeTransition(
                        opacity: _logoOpacity,
                        child: ScaleTransition(
                          scale: _logoScale,
                          child: Container(
                            width: h * 0.09,
                            height: h * 0.09,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: isLight ? Colors.white : cs.surface,
                              boxShadow: [
                                BoxShadow(
                                  color: AppColors.navy.withOpacity(
                                    isLight ? 0.12 : 0.4,
                                  ),
                                  blurRadius: h * 0.04,
                                  offset: Offset(0, h * 0.015),
                                ),
                                BoxShadow(
                                  color: AppColors.teal.withOpacity(0.1),
                                  blurRadius: h * 0.06,
                                  spreadRadius: h * 0.005,
                                ),
                              ],
                            ),
                            child: Padding(
                              padding: EdgeInsets.all(h * 0.018),
                              child: Image.asset(
                                'assets/logo/shoofha_icon.png',
                                fit: BoxFit.contain,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),

                    SizedBox(height: h * 0.04),
                    _stag(
                      0,
                      total,
                      child: Text(
                        'التحقق من الرمز',
                        style: theme.textTheme.headlineMedium?.copyWith(
                          fontWeight: FontWeight.w900,
                          letterSpacing: -0.5,
                        ),
                      ),
                    ),
                    SizedBox(height: h * 0.006),
                    _stag(
                      0,
                      total,
                      child: Text(
                        'أدخل الرمز المكون من 4 أرقام اللي وصلك',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: cs.onSurface.withOpacity(0.5),
                        ),
                      ),
                    ),
                    SizedBox(height: h * 0.045),

                    // الصناديق
                    _stag(
                      1,
                      total,
                      child: AnimatedBuilder(
                        animation: Listenable.merge([
                          _boxesController,
                          _shakeController,
                          _successController,
                          ..._bounceControllers,
                        ]),
                        builder: (_, __) {
                          final sv = _shakeController.value;
                          final shakeOffset = sin(sv * pi * 5) * 8 * (1 - sv);
                          final isSuccess = _successController.value > 0;

                          return Transform.translate(
                            offset: Offset(shakeOffset, 0),
                            child: ScaleTransition(
                              scale: _successScale,
                              child: Center(
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: List.generate(_len, (i) {
                                    final hasErr = _error != null;
                                    Color borderCol;
                                    if (isSuccess)
                                      borderCol = AppColors.teal;
                                    else if (hasErr)
                                      borderCol = cs.error.withOpacity(0.7);
                                    else
                                      borderCol = cs.outline.withOpacity(0.12);

                                    return Padding(
                                      padding: EdgeInsets.symmetric(
                                        horizontal: w * 0.015,
                                      ),
                                      child: FadeTransition(
                                        opacity: _boxOpacity(i),
                                        child: ScaleTransition(
                                          scale: _boxScale(i),
                                          child: Transform.scale(
                                            scale: _bounceScales[i].value,
                                            child: _OtpBox(
                                              size: boxSize,
                                              ctrl: _ctrls[i],
                                              focus: _focuses[i],
                                              borderColor: borderCol,
                                              isSuccess: isSuccess,
                                              onChanged: (v) => _onDigit(i, v),
                                              onBack: () => _onBack(i),
                                            ),
                                          ),
                                        ),
                                      ),
                                    );
                                  }),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),

                    if (_error != null) ...[
                      SizedBox(height: h * 0.015),
                      Center(
                        child: Text(
                          _error!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: cs.error,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],

                    SizedBox(height: h * 0.04),

                    // الزر
                    _stag(
                      3,
                      total,
                      child: _SubmitBtn(
                        loading: _loading,
                        enabled: _complete,
                        label: 'تحقق',
                        onTap: _onVerify,
                      ),
                    ),
                    SizedBox(height: h * 0.02),

                    // إعادة الإرسال
                    _stag(
                      4,
                      total,
                      child: Center(
                        child: TextButton(
                          onPressed: _canResend ? _onResend : null,
                          child: Text(
                            _canResend
                                ? 'إعادة إرسال الرمز'
                                : 'إعادة الإرسال خلال 00:${_seconds.toString().padLeft(2, '0')}',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: _canResend
                                  ? AppColors.teal
                                  : cs.onSurface.withOpacity(0.35),
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ),

                    SizedBox(height: h * 0.05),
                  ],
                ),
              ),
            ),

            // زر الرجوع
            Positioned(
              top: MediaQuery.paddingOf(context).top + h * 0.01,
              right: w * 0.04,
              child: FadeTransition(
                opacity: _logoOpacity,
                child: GestureDetector(
                  onTap: () {
                    final r = GoRouter.of(context);
                    r.canPop() ? r.pop() : r.go('/welcome');
                  },
                  child: Container(
                    padding: EdgeInsets.all(h * 0.01),
                    decoration: BoxDecoration(
                      color: cs.surface.withOpacity(isLight ? 0.7 : 0.2),
                      borderRadius: BorderRadius.circular(h * 0.012),
                      border: Border.all(color: cs.outline.withOpacity(0.1)),
                    ),
                    child: Icon(
                      Icons.arrow_back_ios_new_rounded,
                      size: h * 0.022,
                      color: cs.onSurface.withOpacity(0.7),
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
}

class _OtpBox extends StatelessWidget {
  final double size;
  final TextEditingController ctrl;
  final FocusNode focus;
  final Color borderColor;
  final bool isSuccess;
  final ValueChanged<String> onChanged;
  final VoidCallback onBack;
  const _OtpBox({
    required this.size,
    required this.ctrl,
    required this.focus,
    required this.borderColor,
    required this.isSuccess,
    required this.onChanged,
    required this.onBack,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isLight = theme.brightness == Brightness.light;
    final h = MediaQuery.sizeOf(context).height;
    final radius = h * 0.02;
    final fill = isSuccess
        ? AppColors.teal.withOpacity(isLight ? 0.06 : 0.1)
        : (isLight
              ? cs.surfaceContainerHighest.withOpacity(0.35)
              : cs.surfaceContainerHighest.withOpacity(0.12));

    return SizedBox(
      width: size,
      height: size,
      child: Focus(
        onKeyEvent: (_, e) {
          if (e.logicalKey.keyLabel == 'Backspace') {
            onBack();
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(radius),
            color: fill,
            border: Border.all(
              color: borderColor,
              width: focus.hasFocus ? 2 : 1.5,
            ),
            boxShadow: isSuccess
                ? [
                    BoxShadow(
                      color: AppColors.teal.withOpacity(0.15),
                      blurRadius: size * 0.2,
                      spreadRadius: 1,
                    ),
                  ]
                : null,
          ),
          child: TextField(
            controller: ctrl,
            focusNode: focus,
            keyboardType: TextInputType.number,
            textAlign: TextAlign.center,
            maxLength: 1,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w900,
              color: isSuccess ? AppColors.teal : cs.onSurface,
            ),
            decoration: InputDecoration(
              counterText: '',
              border: InputBorder.none,
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(radius),
                borderSide: BorderSide(
                  color: isSuccess ? AppColors.teal : AppColors.teal,
                  width: 2,
                ),
              ),
            ),
            onChanged: onChanged,
          ),
        ),
      ),
    );
  }
}

class _SubmitBtn extends StatefulWidget {
  final bool loading, enabled;
  final String label;
  final VoidCallback onTap;
  const _SubmitBtn({
    required this.loading,
    required this.enabled,
    required this.label,
    required this.onTap,
  });
  @override
  State<_SubmitBtn> createState() => _SubmitBtnState();
}

class _SubmitBtnState extends State<_SubmitBtn>
    with SingleTickerProviderStateMixin {
  double _scale = 1.0;
  late final AnimationController _shimmer;
  @override
  void initState() {
    super.initState();
    _shimmer = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2000),
    )..repeat();
  }

  @override
  void dispose() {
    _shimmer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final h = MediaQuery.sizeOf(context).height;
    final ok = widget.enabled && !widget.loading;
    return GestureDetector(
      onTapDown: ok ? (_) => setState(() => _scale = 0.96) : null,
      onTapUp: ok ? (_) => setState(() => _scale = 1.0) : null,
      onTapCancel: ok ? () => setState(() => _scale = 1.0) : null,
      onTap: ok
          ? () {
              HapticFeedback.mediumImpact();
              widget.onTap();
            }
          : null,
      child: AnimatedScale(
        scale: _scale,
        duration: const Duration(milliseconds: 100),
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 200),
          opacity: ok ? 1.0 : 0.5,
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
              boxShadow: ok
                  ? [
                      BoxShadow(
                        color: AppColors.navy.withOpacity(0.3),
                        blurRadius: h * 0.025,
                        offset: Offset(0, h * 0.01),
                      ),
                    ]
                  : null,
            ),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: widget.loading
                  ? SizedBox(
                      key: const ValueKey('l'),
                      width: h * 0.028,
                      height: h * 0.028,
                      child: const CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2.5,
                      ),
                    )
                  : AnimatedBuilder(
                      key: const ValueKey('t'),
                      animation: _shimmer,
                      builder: (_, __) {
                        final sx = -1.0 + (_shimmer.value * 3.0);
                        return ShaderMask(
                          shaderCallback: (b) => LinearGradient(
                            begin: Alignment(sx, 0),
                            end: Alignment(sx + 1, 0),
                            colors: [
                              Colors.white,
                              Colors.white.withOpacity(0.6),
                              Colors.white,
                            ],
                            stops: const [0.0, 0.5, 1.0],
                          ).createShader(b),
                          blendMode: BlendMode.srcIn,
                          child: Text(
                            widget.label,
                            style: theme.textTheme.titleSmall?.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.5,
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BgPainter extends CustomPainter {
  final double progress;
  final Brightness brightness;
  _BgPainter({required this.progress, required this.brightness});
  @override
  void paint(Canvas canvas, Size size) {
    final isLight = brightness == Brightness.light;
    final w = size.width;
    final h = size.height;
    canvas.drawRect(
      Rect.fromLTWH(0, 0, w, h),
      Paint()..color = isLight ? Colors.white : const Color(0xFF050816),
    );
    final bx = w * (0.75 + sin(progress * pi) * 0.08);
    final by = h * (0.08 + sin(progress * pi * 0.7) * 0.04);
    canvas.drawCircle(
      Offset(bx, by),
      w * 0.4,
      Paint()
        ..shader =
            RadialGradient(
              colors: [
                AppColors.navy.withOpacity(isLight ? 0.05 : 0.1),
                Colors.transparent,
              ],
            ).createShader(
              Rect.fromCircle(center: Offset(bx, by), radius: w * 0.4),
            ),
    );
    final b2x = w * (0.2 + cos(progress * pi * 0.6) * 0.05);
    final b2y = h * (0.5 + sin(progress * pi * 0.4) * 0.04);
    canvas.drawCircle(
      Offset(b2x, b2y),
      w * 0.3,
      Paint()
        ..shader =
            RadialGradient(
              colors: [
                AppColors.teal.withOpacity(isLight ? 0.04 : 0.06),
                Colors.transparent,
              ],
            ).createShader(
              Rect.fromCircle(center: Offset(b2x, b2y), radius: w * 0.3),
            ),
    );
    final dp = Paint()
      ..color = AppColors.teal.withOpacity(isLight ? 0.06 : 0.04);
    final rng = Random(42);
    for (int i = 0; i < 6; i++)
      canvas.drawCircle(
        Offset(rng.nextDouble() * w, rng.nextDouble() * h * 0.35),
        w * (0.004 + rng.nextDouble() * 0.006),
        dp,
      );
  }

  @override
  bool shouldRepaint(covariant _BgPainter o) =>
      o.progress != progress || o.brightness != brightness;
}
