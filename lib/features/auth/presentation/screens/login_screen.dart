import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:shoofha/core/theme/app_colors.dart';
import 'package:shoofha/core/api/api_client.dart';
import 'package:shoofha/features/auth/application/auth_notifier.dart';
import 'package:shoofha/core/localization/app_localizations.dart';
import 'package:shoofha/core/widgets/premium_snackbar.dart';

class LoginScreen extends StatefulWidget {
  final String? from;
  const LoginScreen({super.key, this.from});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen>
    with TickerProviderStateMixin {
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _emailFocus = FocusNode();
  final _passFocus = FocusNode();
  bool _obscure = true, _loading = false;
  String? _emailErr, _passErr;

  late final AnimationController _bgCtrl, _logoCtrl, _formCtrl, _loadCtrl;
  late final Animation<double> _logoScale, _logoOp;

  bool get _canSubmit =>
      _emailErr == null &&
      _passErr == null &&
      _emailCtrl.text.trim().isNotEmpty &&
      _passCtrl.text.trim().isNotEmpty;

  String? _valIdentifier(String v) {
    final t = v.trim();
    if (t.isEmpty) return null;
    if (t.contains('@')) {
      return (t.contains('.') && t.length >= 5)
          ? null
          : 'email_invalid';
    }
    final cleanPhone = t.replaceAll(RegExp(r'[^0-9]'), '');
    if (cleanPhone.length >= 8) {
      return null;
    }
    return 'invalid_email_or_phone';
  }

  String? _valPass(String v) {
    final t = v.trim();
    if (t.isEmpty) return null;
    return t.length >= 6 ? null : 'password_too_short';
  }

  void _validate() => setState(() {
    _emailErr = _valIdentifier(_emailCtrl.text);
    _passErr = _valPass(_passCtrl.text);
  });

  @override
  void initState() {
    super.initState();
    _emailCtrl.addListener(_validate);
    _passCtrl.addListener(_validate);
    _bgCtrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 8),
    )..repeat(reverse: true);
    _logoCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
    _logoScale = Tween<double>(
      begin: 0.7,
      end: 1.0,
    ).animate(CurvedAnimation(parent: _logoCtrl, curve: Curves.easeOutBack));
    _logoOp = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _logoCtrl,
        curve: const Interval(0.0, 0.6, curve: Curves.easeOut),
      ),
    );
    _formCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    );
    _loadCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );
    _startEntrance();
  }

  Future<void> _startEntrance() async {
    await Future<void>.delayed(const Duration(milliseconds: 200));
    if (!mounted) return;
    _logoCtrl.forward();
    await Future<void>.delayed(const Duration(milliseconds: 400));
    if (!mounted) return;
    _formCtrl.forward();
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passCtrl.dispose();
    _emailFocus.dispose();
    _passFocus.dispose();
    _bgCtrl.dispose();
    _logoCtrl.dispose();
    _formCtrl.dispose();
    _loadCtrl.dispose();
    super.dispose();
  }

  Future<void> _onLogin() async {
    if (_loading) return;
    _validate();
    if (!_canSubmit) {
      String msg = 'يرجى تعبئة جميع الحقول بشكل صحيح';
      if (_emailCtrl.text.trim().isEmpty) {
        msg = 'يرجى إدخال البريد الإلكتروني أو رقم الهاتف';
      } else if (_passCtrl.text.trim().isEmpty) {
        msg = 'يرجى إدخال كلمة المرور';
      } else if (_emailErr != null) {
        msg = 'البريد الإلكتروني أو رقم الهاتف غير صالح';
      } else if (_passErr != null) {
        msg = 'كلمة المرور قصيرة جداً (6 رموز على الأقل)';
      }
      PremiumSnackBar.show(context, message: msg, type: SnackBarType.info);
      return;
    }
    setState(() => _loading = true);
    HapticFeedback.mediumImpact();
    try {
      await authNotifier.signIn(
        email: _emailCtrl.text.trim(),
        password: _passCtrl.text.trim(),
      );
      if (mounted) context.go(widget.from ?? '/app');
    } on ApiException catch (e) {
      if (mounted) {
        PremiumSnackBar.show(
          context,
          message: e.message,
          type: SnackBarType.error,
        );
      }
    } catch (e) {
      debugPrint('Login error: $e');
      if (mounted) {
        PremiumSnackBar.show(
          context,
          message: AppLocalizations.of(context).tr('general_error_retry'),
          type: SnackBarType.error,
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _onGoogleLogin() async {
    if (_loading) return;
    setState(() => _loading = true);
    HapticFeedback.mediumImpact();
    try {
      await authNotifier.signInWithGoogle();
      if (mounted) {
        if (authNotifier.user != null) {
          context.go(widget.from ?? '/app');
        }
      }
    } catch (e) {
      debugPrint('Google Login error: $e');
      if (mounted) {
        PremiumSnackBar.show(
          context,
          message: AppLocalizations.of(context).tr(_friendlyGoogleError(e)),
          type: SnackBarType.error,
          duration: const Duration(seconds: 4),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Translate Google sign-in exceptions into plain Arabic. The previous
  /// version printed the first 50 chars of `e.toString()` which leaked
  /// raw `PlatformException(sign_in_canceled, ...)` strings — looked
  /// broken to users and exposed implementation detail.
  String _friendlyGoogleError(Object e) {
    final s = e.toString();
    if (s.contains('sign_in_canceled') ||
        s.contains('SIGN_IN_CANCELLED') ||
        s.contains('cancelled')) {
      return 'login_cancelled';
    }
    if (s.contains('network_error') ||
        s.contains('SocketException') ||
        s.contains('TimeoutException')) {
      return 'google_network_error';
    }
    if (s.contains('sign_in_failed') || s.contains('SIGN_IN_FAILED')) {
      return 'google_login_failed';
    }
    if (s.contains('account-exists-with-different-credential')) {
      return 'email_already_registered_diff';
    }
    return 'google_login_failed';
  }

  Animation<double> _so(int i, int t) {
    final s = (i / t) * 0.5;
    final e = (s + 0.5).clamp(0.0, 1.0);
    return Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _formCtrl,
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
        parent: _formCtrl,
        curve: Interval(s, e, curve: Curves.easeOutCubic),
      ),
    );
  }

  Widget _stag(int i, int t, {required Widget child}) => AnimatedBuilder(
    animation: _formCtrl,
    builder: (_, _) => SlideTransition(
      position: _ss(i, t),
      child: FadeTransition(opacity: _so(i, t), child: child),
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
    const total = 7;
    return Directionality(
      textDirection: AppLocalizations.of(context).isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        body: Stack(
          children: [
            Positioned.fill(
              child: AnimatedBuilder(
                animation: _bgCtrl,
                builder: (_, _) => CustomPaint(
                  painter: _LBg(
                    progress: _bgCtrl.value,
                    brightness: theme.brightness,
                  ),
                ),
              ),
            ),
            Positioned(
              top: MediaQuery.paddingOf(context).top + 10,
              left: AppLocalizations.of(context).isArabic ? null : 16,
              right: AppLocalizations.of(context).isArabic ? 16 : null,
              child: IconButton(
                icon: Icon(
                  AppLocalizations.of(context).isArabic
                      ? Icons.arrow_forward_ios_rounded
                      : Icons.arrow_back_ios_new_rounded,
                  color: cs.onSurface,
                ),
                onPressed: () {
                  if (context.canPop()) {
                    context.pop();
                  } else {
                    context.go('/welcome');
                  }
                },
              ),
            ),
            SafeArea(
              child: SingleChildScrollView(
                padding: EdgeInsets.symmetric(horizontal: w * 0.07),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(height: h * 0.06),
                    Center(
                      child: FadeTransition(
                        opacity: _logoOp,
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
                                  color: AppColors.navy.withValues(alpha: 
                                    isLight ? 0.12 : 0.4,
                                  ),
                                  blurRadius: h * 0.04,
                                  offset: Offset(0, h * 0.015),
                                ),
                                BoxShadow(
                                  color: AppColors.teal.withValues(alpha: 0.1),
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
                        'مرحباً بعودتك',
                        style: theme.textTheme.headlineMedium?.copyWith(
                          fontWeight: FontWeight.w900,
                          letterSpacing: -0.5,
                          color: isLight
                              ? const Color(0xFF1A1A2E)
                              : Colors.white,
                        ),
                      ),
                    ),
                    SizedBox(height: h * 0.006),
                    _stag(
                      0,
                      total,
                      child: Text(
                        'سجّل دخولك واستكشف عروض جديدة كل يوم',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: isLight
                              ? const Color(0xFF4A4A5A)
                              : cs.onSurface.withValues(alpha: 0.6),
                        ),
                      ),
                    ),
                    SizedBox(height: h * 0.04),
                    _stag(
                      1,
                      total,
                      child: _Field(
                        ctrl: _emailCtrl,
                        focus: _emailFocus,
                        label: AppLocalizations.of(context).tr('email_or_phone'),
                        hint: 'you@example.com / 07XXXXXXXX',
                        icon: Icons.person_outline_rounded,
                        error: _emailErr,
                        keyboardType: TextInputType.text,
                        action: TextInputAction.next,
                        onSubmit: (_) => _passFocus.requestFocus(),
                      ),
                    ),
                    SizedBox(height: h * 0.018),
                    _stag(
                      2,
                      total,
                      child: _Field(
                        ctrl: _passCtrl,
                        focus: _passFocus,
                        label: 'كلمة المرور',
                        hint: '••••••••',
                        icon: Icons.lock_outline_rounded,
                        error: _passErr,
                        obscure: _obscure,
                        action: TextInputAction.done,
                        onSubmit: (_) => _onLogin(),
                        suffixIcon: GestureDetector(
                          onTap: () => setState(() => _obscure = !_obscure),
                          child: Icon(
                            _obscure
                                ? Icons.visibility_off_outlined
                                : Icons.visibility_outlined,
                            color: cs.onSurface.withValues(alpha: 0.4),
                            size: h * 0.024,
                          ),
                        ),
                      ),
                    ),
                    SizedBox(height: h * 0.015),
                    _stag(
                      3,
                      total,
                      child: Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: GestureDetector(
                          onTap: () => context.push('/forgot-password'),
                          child: Text(
                            'هل نسيت كلمة المرور؟',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: AppColors.teal,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ),
                    SizedBox(height: h * 0.03),
                    _stag(
                      4,
                      total,
                      child: _ShimmerBtn(
                        loading: _loading,
                        enabled: _canSubmit,
                        label: 'تسجيل الدخول',
                        onTap: _onLogin,
                      ),
                    ),
                    SizedBox(height: h * 0.03),
                    _stag(
                      5,
                      total,
                      child: Row(
                        children: [
                          Expanded(
                            child: Divider(color: cs.outline.withValues(alpha: 0.15)),
                          ),
                          Padding(
                            padding: EdgeInsets.symmetric(horizontal: w * 0.04),
                            child: Text(
                              'أو سجل دخولك بـ',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: cs.onSurface.withValues(alpha: 0.4),
                              ),
                            ),
                          ),
                          Expanded(
                            child: Divider(color: cs.outline.withValues(alpha: 0.15)),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(height: h * 0.02),
                    _stag(
                      6,
                      total,
                      // Apple sign-in is not implemented yet, so we show
                      // Google only to avoid a dead button.
                      child: _SocialBtn(
                        icon: Icons.g_mobiledata,
                        label: 'Google',
                        onTap: _onGoogleLogin,
                      ),
                    ),
                    SizedBox(height: h * 0.04),
                    _stag(
                      6,
                      total,
                      child: Center(
                        child: GestureDetector(
                          onTap: () => context.pushReplacement('/signup'),
                          child: RichText(
                            text: TextSpan(
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: cs.onSurface.withValues(alpha: 0.6),
                              ),
                              children: [
                                const TextSpan(text: 'ما عندك حساب؟ '),
                                TextSpan(
                                  text: AppLocalizations.of(context).tr('signup_now'),
                                  style: TextStyle(
                                    color: AppColors.teal,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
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

          ],
        ),
      ),
    );
  }
}

class _Field extends StatelessWidget {
  final TextEditingController ctrl;
  final FocusNode focus;
  final String label, hint;
  final IconData icon;
  final String? error;
  final bool obscure;
  final TextInputType? keyboardType;
  final TextInputAction? action;
  final ValueChanged<String>? onSubmit;
  final Widget? suffixIcon;
  const _Field({
    required this.ctrl,
    required this.focus,
    required this.label,
    required this.hint,
    required this.icon,
    this.error,
    this.obscure = false,
    this.keyboardType,
    this.action,
    this.onSubmit,
    this.suffixIcon,
  });
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isLight = theme.brightness == Brightness.light;
    final h = MediaQuery.sizeOf(context).height;
    final w = MediaQuery.sizeOf(context).width;
    final hasErr = error != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(
            fontWeight: FontWeight.w700,
            color: isLight
                ? const Color(0xFF2D2D3A)
                : cs.onSurface.withValues(alpha: 0.7),
          ),
        ),
        SizedBox(height: h * 0.008),
        Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(h * 0.018),
            color: isLight
                ? cs.surfaceContainerHighest.withValues(alpha: 0.35)
                : cs.surfaceContainerHighest.withValues(alpha: 0.12),
            border: Border.all(
              color: hasErr
                  ? cs.error.withValues(alpha: 0.6)
                  : cs.outline.withValues(alpha: 0.08),
              width: hasErr ? 1.5 : 1,
            ),
          ),
          child: TextField(
            controller: ctrl,
            focusNode: focus,
            obscureText: obscure,
            keyboardType: keyboardType,
            textInputAction: action,
            onSubmitted: onSubmit,
            style: theme.textTheme.bodyLarge?.copyWith(
              fontWeight: FontWeight.w600,
            ),
            decoration: InputDecoration(
              hintText: hint,
              hintStyle: theme.textTheme.bodyMedium?.copyWith(
                color: cs.onSurface.withValues(alpha: 0.25),
              ),
              prefixIcon: Padding(
                padding: EdgeInsetsDirectional.only(
                  start: w * 0.04,
                  end: w * 0.02,
                ),
                child: Icon(
                  icon,
                  size: h * 0.024,
                  color: cs.onSurface.withValues(alpha: 0.35),
                ),
              ),
              prefixIconConstraints: BoxConstraints(minWidth: h * 0.05),
              suffixIcon: suffixIcon != null
                  ? Padding(
                      padding: EdgeInsetsDirectional.only(end: w * 0.03),
                      child: suffixIcon,
                    )
                  : null,
              suffixIconConstraints: BoxConstraints(minWidth: h * 0.05),
              border: InputBorder.none,
              contentPadding: EdgeInsets.symmetric(vertical: h * 0.018),
            ),
          ),
        ),
        if (hasErr) ...[
          SizedBox(height: h * 0.006),
          Padding(
            padding: EdgeInsetsDirectional.only(start: w * 0.02),
            child: Text(
              error!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: cs.error,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _ShimmerBtn extends StatefulWidget {
  final bool loading, enabled;
  final String label;
  final VoidCallback onTap;
  const _ShimmerBtn({
    required this.loading,
    required this.enabled,
    required this.label,
    required this.onTap,
  });
  @override
  State<_ShimmerBtn> createState() => _ShimmerBtnState();
}

class _ShimmerBtnState extends State<_ShimmerBtn>
    with SingleTickerProviderStateMixin {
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
    final ok = widget.enabled && !widget.loading;
    return GestureDetector(
      onTapDown: ok ? (_) => setState(() => _s = 0.96) : null,
      onTapUp: ok ? (_) => setState(() => _s = 1.0) : null,
      onTapCancel: ok ? () => setState(() => _s = 1.0) : null,
      onTap: ok
          ? () {
              HapticFeedback.mediumImpact();
              widget.onTap();
            }
          : null,
      child: AnimatedScale(
        scale: _s,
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
                        color: AppColors.navy.withValues(alpha: 0.3),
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
        ),
      ),
    );
  }
}

class _SocialBtn extends StatefulWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _SocialBtn({
    required this.icon,
    required this.label,
    required this.onTap,
  });
  @override
  State<_SocialBtn> createState() => _SocialBtnState();
}

class _SocialBtnState extends State<_SocialBtn> {
  double _s = 1.0;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isLight = theme.brightness == Brightness.light;
    final h = MediaQuery.sizeOf(context).height;
    final w = MediaQuery.sizeOf(context).width;
    return GestureDetector(
      onTapDown: (_) => setState(() => _s = 0.95),
      onTapUp: (_) => setState(() => _s = 1.0),
      onTapCancel: () => setState(() => _s = 1.0),
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _s,
        duration: const Duration(milliseconds: 100),
        child: Container(
          height: h * 0.058,
          decoration: BoxDecoration(
            color: isLight
                ? cs.surfaceContainerHighest.withValues(alpha: 0.35)
                : cs.surfaceContainerHighest.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(h * 0.016),
            border: Border.all(color: cs.outline.withValues(alpha: 0.1)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                widget.icon,
                color: cs.onSurface.withValues(alpha: 0.65),
                size: h * 0.028,
              ),
              SizedBox(width: w * 0.02),
              Text(
                widget.label,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: cs.onSurface.withValues(alpha: 0.7),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LBg extends CustomPainter {
  final double progress;
  final Brightness brightness;
  _LBg({required this.progress, required this.brightness});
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
      w * 0.45,
      Paint()
        ..shader =
            RadialGradient(
              colors: [
                AppColors.navy.withValues(alpha: isLight ? 0.06 : 0.12),
                AppColors.purple.withValues(alpha: isLight ? 0.02 : 0.04),
                Colors.transparent,
              ],
              stops: const [0.0, 0.6, 1.0],
            ).createShader(
              Rect.fromCircle(center: Offset(bx, by), radius: w * 0.45),
            ),
    );
    final b2x = w * (0.15 + cos(progress * pi * 0.8) * 0.06);
    final b2y = h * (0.55 + sin(progress * pi * 0.5) * 0.05);
    canvas.drawCircle(
      Offset(b2x, b2y),
      w * 0.35,
      Paint()
        ..shader =
            RadialGradient(
              colors: [
                AppColors.teal.withValues(alpha: isLight ? 0.04 : 0.08),
                Colors.transparent,
              ],
            ).createShader(
              Rect.fromCircle(center: Offset(b2x, b2y), radius: w * 0.35),
            ),
    );
    final dp = Paint()
      ..color = AppColors.teal.withValues(alpha: isLight ? 0.07 : 0.05);
    final rng = Random(42);
    for (int i = 0; i < 8; i++) {
      canvas.drawCircle(
        Offset(rng.nextDouble() * w, rng.nextDouble() * h * 0.4),
        w * (0.004 + rng.nextDouble() * 0.008),
        dp,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _LBg o) =>
      o.progress != progress || o.brightness != brightness;
}
