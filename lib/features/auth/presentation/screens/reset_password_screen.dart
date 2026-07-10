import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:shoofha/core/theme/app_colors.dart';
import 'package:shoofha/core/api/auth_api.dart';
import 'package:shoofha/core/localization/app_localizations.dart';
import 'package:shoofha/core/widgets/premium_snackbar.dart';

class ResetPasswordScreen extends StatefulWidget {
  final String identifier;
  const ResetPasswordScreen({super.key, required this.identifier});

  @override
  State<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends State<ResetPasswordScreen>
    with TickerProviderStateMixin {
  final _codeCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _confirmPassCtrl = TextEditingController();
  final _codeFocus = FocusNode();
  final _passFocus = FocusNode();
  final _confirmPassFocus = FocusNode();
  bool _obscure = true, _obscureConfirm = true, _loading = false;
  String? _codeErr, _passErr, _confirmPassErr;

  late final AnimationController _bgCtrl, _formCtrl;

  @override
  void initState() {
    super.initState();
    _codeCtrl.addListener(_validate);
    _passCtrl.addListener(_validate);
    _confirmPassCtrl.addListener(_validate);
    _bgCtrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 8),
    )..repeat(reverse: true);
    _formCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
    _startEntrance();
  }

  Future<void> _startEntrance() async {
    await Future<void>.delayed(const Duration(milliseconds: 200));
    if (!mounted) return;
    _formCtrl.forward();
  }

  void _validate() {
    setState(() {
      final c = _codeCtrl.text.trim();
      final p = _passCtrl.text.trim();
      final cp = _confirmPassCtrl.text.trim();

      if (c.isEmpty) {
        _codeErr = null;
      } else {
        _codeErr = c.length == 6 ? null : 'يجب أن يتكون الرمز من 6 أرقام';
      }

      if (p.isEmpty) {
        _passErr = null;
      } else {
        _passErr = p.length >= 6 ? null : 'كلمة المرور قصيرة جداً';
      }

      if (cp.isEmpty) {
        _confirmPassErr = null;
      } else {
        _confirmPassErr = p == cp 
            ? null 
            : (AppLocalizations.of(context).isArabic 
                ? 'كلمتا المرور غير متطابقتين' 
                : 'Passwords do not match');
      }
    });
  }

  bool get _canSubmit =>
      _codeErr == null &&
      _passErr == null &&
      _confirmPassErr == null &&
      _codeCtrl.text.trim().isNotEmpty &&
      _passCtrl.text.trim().isNotEmpty &&
      _confirmPassCtrl.text.trim().isNotEmpty &&
      !_loading;

  Future<void> _onSubmit() async {
    if (!_canSubmit) return;
    setState(() => _loading = true);
    HapticFeedback.mediumImpact();

    try {
      final id = widget.identifier;
      final isEmail = id.contains('@');
      
      await AuthApi.resetPassword(
        email: isEmail ? id : null,
        phone: isEmail ? null : id,
        code: _codeCtrl.text.trim(),
        newPassword: _passCtrl.text.trim(),
      );

      if (mounted) {
        PremiumSnackBar.show(
          context,
          message: AppLocalizations.of(context).tr('password_reset_success'),
          type: SnackBarType.success,
        );
        // Clear stack and go to login
        context.go('/welcome');
      }
    } catch (e) {
      if (mounted) {
        PremiumSnackBar.show(
          context,
          message: 'الرمز خاطئ أو منتهي الصلاحية',
          type: SnackBarType.error,
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    _codeCtrl.dispose();
    _passCtrl.dispose();
    _confirmPassCtrl.dispose();
    _codeFocus.dispose();
    _passFocus.dispose();
    _confirmPassFocus.dispose();
    _bgCtrl.dispose();
    _formCtrl.dispose();
    super.dispose();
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
    final h = MediaQuery.sizeOf(context).height;
    final w = MediaQuery.sizeOf(context).width;
    final t = AppLocalizations.of(context);
    const total = 6;

    return Directionality(
      textDirection: t.isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        body: Stack(
          children: [
            Positioned.fill(
              child: AnimatedBuilder(
                animation: _bgCtrl,
                builder: (_, _) => CustomPaint(
                  painter: _BgPainter(
                    progress: _bgCtrl.value,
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
                    SizedBox(height: h * 0.1),
                    _stag(
                      0,
                      total,
                      child: Text(
                        t.tr('reset_password'),
                        style: theme.textTheme.headlineMedium?.copyWith(
                          fontWeight: FontWeight.w900,
                          letterSpacing: -0.5,
                        ),
                      ),
                    ),
                    SizedBox(height: h * 0.01),
                    _stag(
                      0,
                      total,
                      child: Text(
                        t.isArabic
                            ? 'أدخل الرمز الذي وصلك وكلمة المرور الجديدة'
                            : 'Enter the code and your new password',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: cs.onSurface.withValues(alpha: 0.6),
                        ),
                      ),
                    ),
                    SizedBox(height: h * 0.05),
                    _stag(
                      1,
                      total,
                      child: _Field(
                        ctrl: _codeCtrl,
                        focus: _codeFocus,
                        label: 'رمز التحقق (OTP)',
                        hint: '123456',
                        icon: Icons.password,
                        error: _codeErr,
                        action: TextInputAction.next,
                        keyboardType: TextInputType.number,
                        onSubmit: (_) => _passFocus.requestFocus(),
                      ),
                    ),
                    SizedBox(height: h * 0.02),
                    _stag(
                      2,
                      total,
                      child: _Field(
                        ctrl: _passCtrl,
                        focus: _passFocus,
                        label: t.tr('new_password'),
                        hint: '••••••••',
                        icon: Icons.lock_outline,
                        error: _passErr,
                        obscure: _obscure,
                        action: TextInputAction.next,
                        onSubmit: (_) => _confirmPassFocus.requestFocus(),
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
                    SizedBox(height: h * 0.02),
                    _stag(
                      3,
                      total,
                      child: _Field(
                        ctrl: _confirmPassCtrl,
                        focus: _confirmPassFocus,
                        label: t.translateString('تأكيد كلمة المرور'),
                        hint: '••••••••',
                        icon: Icons.lock_outline,
                        error: _confirmPassErr,
                        obscure: _obscureConfirm,
                        action: TextInputAction.done,
                        onSubmit: (_) => _onSubmit(),
                        suffixIcon: GestureDetector(
                          onTap: () => setState(() => _obscureConfirm = !_obscureConfirm),
                          child: Icon(
                            _obscureConfirm
                                ? Icons.visibility_off_outlined
                                : Icons.visibility_outlined,
                            color: cs.onSurface.withValues(alpha: 0.4),
                            size: h * 0.024,
                          ),
                        ),
                      ),
                    ),
                    SizedBox(height: h * 0.05),
                    _stag(
                      4,
                      total,
                      child: _ShimmerBtn(
                        loading: _loading,
                        enabled: _canSubmit,
                        label: t.tr('save'),
                        onTap: _onSubmit,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Positioned(
              top: MediaQuery.paddingOf(context).top + h * 0.01,
              right: t.isArabic ? w * 0.04 : null,
              left: t.isArabic ? null : w * 0.04,
              child: GestureDetector(
                onTap: () {
                  if (context.canPop()) {
                    context.pop();
                  } else {
                    context.go('/welcome');
                  }
                },
                child: Container(
                  padding: EdgeInsets.all(h * 0.01),
                  decoration: BoxDecoration(
                    color: cs.surface.withValues(alpha: isLight ? 0.7 : 0.2),
                    borderRadius: BorderRadius.circular(h * 0.012),
                    border: Border.all(color: cs.outline.withValues(alpha: 0.1)),
                  ),
                  child: Icon(
                    t.isArabic
                        ? Icons.arrow_forward_ios_rounded
                        : Icons.arrow_back_ios_new_rounded,
                    size: h * 0.022,
                    color: cs.onSurface.withValues(alpha: 0.7),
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

// ---------------------------------------------------------
// Shared UI Components (Duplicated intentionally to avoid breaking existing code)
// ---------------------------------------------------------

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
      w * 0.45,
      Paint()
        ..shader = RadialGradient(
          colors: [
            AppColors.teal.withValues(alpha: isLight ? 0.08 : 0.15),
            Colors.transparent,
          ],
        ).createShader(Rect.fromCircle(center: Offset(bx, by), radius: w * 0.45)),
    );
  }
  @override
  bool shouldRepaint(covariant _BgPainter old) =>
      old.progress != progress || old.brightness != brightness;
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
            color: cs.onSurface.withValues(alpha: 0.7),
          ),
        ),
        SizedBox(height: h * 0.008),
        Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(h * 0.018),
            color: cs.surfaceContainerHighest.withValues(alpha: isLight ? 0.35 : 0.12),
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
            style: theme.textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w600),
            decoration: InputDecoration(
              hintText: hint,
              hintStyle: theme.textTheme.bodyMedium?.copyWith(
                color: cs.onSurface.withValues(alpha: 0.25),
              ),
              prefixIcon: Padding(
                padding: EdgeInsets.symmetric(horizontal: w * 0.03),
                child: Icon(
                  icon,
                  size: h * 0.024,
                  color: cs.onSurface.withValues(alpha: 0.35),
                ),
              ),
              suffixIcon: suffixIcon,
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
            child: widget.loading
                ? Center(
                    child: SizedBox(
                      width: h * 0.028,
                      height: h * 0.028,
                      child: const CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2.5,
                      ),
                    ),
                  )
                : Center(
                    child: Text(
                      widget.label,
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}
