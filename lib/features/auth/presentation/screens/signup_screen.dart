import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:shoofha/core/theme/app_colors.dart';
import 'package:shoofha/core/api/api_client.dart';
import 'package:shoofha/features/auth/application/auth_notifier.dart';
import 'package:shoofha/core/widgets/premium_snackbar.dart';
import 'package:shoofha/core/localization/app_localizations.dart';

class SignupScreen extends StatefulWidget {
  final String? from;
  const SignupScreen({super.key, this.from});
  @override
  State<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends State<SignupScreen>
    with TickerProviderStateMixin {
  bool _useEmail = true,
      _obscP = true,
      _obscC = true,
      _agree = false,
      _updates = false,
      _loading = false;
  final _nameC = TextEditingController(),
      _emailC = TextEditingController(),
      _phoneC = TextEditingController(),
      _passC = TextEditingController(),
      _confC = TextEditingController();
  final _nameF = FocusNode(),
      _emailF = FocusNode(),
      _phoneF = FocusNode(),
      _passF = FocusNode(),
      _confF = FocusNode();
  String? _nameE, _emailE, _phoneE, _passE, _confE, _termsE;

  late final AnimationController _bgCtrl, _logoCtrl, _formCtrl, _shakeCtrl;
  late final Animation<double> _logoScale, _logoOp;

  bool _isValidEmail(String v) {
    final emailRegex = RegExp(
      r'^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$',
    );
    return emailRegex.hasMatch(v.trim());
  }

  bool _isValidPhone(String v) =>
      v.trim().replaceAll(RegExp(r'[^0-9]'), '').length >= 8;

  bool get _canSubmit {
    final n = _nameC.text.trim();
    final p = _passC.text.trim();
    final c = _confC.text.trim();
    return !_loading &&
        _agree &&
        n.length >= 2 &&
        p.length >= 6 &&
        c == p &&
        c.isNotEmpty &&
        (_useEmail ? _isValidEmail(_emailC.text) : _isValidPhone(_phoneC.text));
  }

  @override
  void initState() {
    super.initState();
    for (final c in [_nameC, _emailC, _phoneC, _passC, _confC]) {
      c.addListener(_lv);
    }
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
      duration: const Duration(milliseconds: 1200),
    );
    _shakeCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );
    _start();
  }

  Future<void> _start() async {
    await Future<void>.delayed(const Duration(milliseconds: 200));
    if (!mounted) return;
    _logoCtrl.forward();
    await Future<void>.delayed(const Duration(milliseconds: 400));
    if (!mounted) return;
    _formCtrl.forward();
  }

  /// Live validator: only fires when a field is non-empty so the user
  /// doesn't see "الحقل مطلوب" before they've started typing. The
  /// "required when empty" check fires only on submit (see _validateForSubmit).
  void _lv() {
    if (!mounted) return;
    final n = _nameC.text.trim();
    final e = _emailC.text.trim();
    final ph = _phoneC.text.trim();
    final p = _passC.text.trim();
    final c = _confC.text.trim();
    setState(() {
      _nameE = n.isEmpty
          ? null
          : (n.length < 2 ? AppLocalizations.of(context).tr('name_min_len') : null);
      _emailE = (!_useEmail || e.isEmpty)
          ? null
          : (_isValidEmail(e) ? null : AppLocalizations.of(context).tr('email_invalid'));
      _phoneE = ph.isEmpty
          ? null
          : (_isValidPhone(ph) ? null : AppLocalizations.of(context).tr('phone_invalid'));
      _passE = p.isEmpty ? null : (p.length < 6 ? AppLocalizations.of(context).tr('pass_min_len') : null);
      _confE = c.isEmpty ? null : (c == p ? null : AppLocalizations.of(context).tr('pass_mismatch'));
    });
  }

  /// Submit-time validator: ALSO marks empty required fields as invalid.
  /// Without this the live validator skipped empty fields, so a user
  /// could tap "Sign up" with everything blank and just see a screen
  /// shake — no inline guidance about WHICH field needed input.
  /// Returns true when the form is fully ready to submit.
  bool _validateForSubmit() {
    final n = _nameC.text.trim();
    final e = _emailC.text.trim();
    final ph = _phoneC.text.trim();
    final p = _passC.text.trim();
    final c = _confC.text.trim();
    setState(() {
      _nameE = n.isEmpty
          ? AppLocalizations.of(context).tr('name_required')
          : (n.length < 2 ? AppLocalizations.of(context).tr('name_min_len') : null);
      if (_useEmail) {
        _emailE = e.isEmpty
            ? AppLocalizations.of(context).tr('email_required')
            : (_isValidEmail(e) ? null : AppLocalizations.of(context).tr('email_invalid'));
      } else {
        _emailE = null;
      }
      if (_useEmail) {
        _phoneE = ph.isEmpty
            ? null
            : (_isValidPhone(ph) ? null : AppLocalizations.of(context).tr('phone_invalid'));
      } else {
        _phoneE = ph.isEmpty
            ? AppLocalizations.of(context).tr('phone_required')
            : (_isValidPhone(ph) ? null : AppLocalizations.of(context).tr('phone_invalid'));
      }
      _passE = p.isEmpty
          ? AppLocalizations.of(context).tr('pass_required')
          : (p.length < 6 ? AppLocalizations.of(context).tr('pass_min_len') : null);
      _confE = c.isEmpty
          ? AppLocalizations.of(context).tr('confirm_password')
          : (c == p ? null : AppLocalizations.of(context).tr('pass_mismatch'));
      _termsE = _agree ? null : AppLocalizations.of(context).tr('agree_terms_required');
    });
    return _nameE == null &&
        _emailE == null &&
        _phoneE == null &&
        _passE == null &&
        _confE == null &&
        _termsE == null;
  }

  Future<void> _onSignup() async {
    if (_loading) return;
    if (!_validateForSubmit()) {
      _shakeCtrl.forward(from: 0.0);
      HapticFeedback.mediumImpact();
      String msg = 'يرجى تصحيح الأخطاء وتعبئة جميع الحقول المطلوبة';
      if (!_agree) {
        msg = 'يجب الموافقة على الشروط والأحكام للمتابعة';
      }
      PremiumSnackBar.show(context, message: msg, type: SnackBarType.info);
      return;
    }
    setState(() => _loading = true);
    HapticFeedback.mediumImpact();
    try {
      await authNotifier.signUp(
        name: _nameC.text.trim(),
        email: _emailC.text.trim(),
        phone: _phoneC.text.trim(),
        password: _passC.text.trim(),
      );
      if (mounted) {
        final dest = widget.from != null ? '?from=${Uri.encodeComponent(widget.from!)}' : '';
        context.go('/otp$dest');
      }
    } on ApiException catch (e) {
      if (mounted) {
        PremiumSnackBar.show(
          context,
          message: e.message,
          type: SnackBarType.error,
        );
      }
    } catch (e) {
      debugPrint('Signup: $e');
      if (mounted) {
        final msg = e.toString();
        final displayMsg = msg.length > 50 ? "${msg.substring(0, 50)}..." : msg;
        PremiumSnackBar.show(
          context,
          message: 'خطأ: $displayMsg',
          type: SnackBarType.error,
          duration: const Duration(seconds: 4),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    for (final c in [_nameC, _emailC, _phoneC, _passC, _confC]) {
      c.dispose();
    }
    for (final f in [_nameF, _emailF, _phoneF, _passF, _confF]) {
      f.dispose();
    }
    _bgCtrl.dispose();
    _logoCtrl.dispose();
    _formCtrl.dispose();
    _shakeCtrl.dispose();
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
    final size = MediaQuery.sizeOf(context);
    final w = size.width;
    final h = size.height;
    const total = 10;
    return Directionality(
      textDirection: AppLocalizations.of(context).isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        body: Stack(
          children: [
            Positioned.fill(
              child: AnimatedBuilder(
                animation: _bgCtrl,
                builder: (_, _) => CustomPaint(
                  painter: _SBg(
                    progress: _bgCtrl.value,
                    brightness: theme.brightness,
                  ),
                ),
              ),
            ),
            SafeArea(
              child: SingleChildScrollView(
                padding: EdgeInsets.symmetric(horizontal: w * 0.07),
                child: AnimatedBuilder(
                  animation: _shakeCtrl,
                  builder: (_, child) {
                    final sv = _shakeCtrl.value;
                    return Transform.translate(
                      offset: Offset(sin(sv * pi * 4) * 6 * (1 - sv), 0),
                      child: child,
                    );
                  },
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
                      SizedBox(height: h * 0.035),
                      _stag(
                        0,
                        total,
                        child: Text(
                          AppLocalizations.of(context).tr('signup_title'),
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
                          AppLocalizations.of(context).tr('signup_subtitle'),
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: isLight
                                ? const Color(0xFF4A4A5A)
                                : cs.onSurface.withValues(alpha: 0.6),
                          ),
                        ),
                      ),
                      SizedBox(height: h * 0.025),
                      _stag(
                        1,
                        total,
                        child: _Tabs(
                          useEmail: _useEmail,
                          onEmail: () {
                            setState(() => _useEmail = true);
                            _formCtrl.forward(from: 0.3);
                          },
                          onPhone: () {
                            setState(() => _useEmail = false);
                            _formCtrl.forward(from: 0.3);
                          },
                        ),
                      ),
                      SizedBox(height: h * 0.025),
                      _stag(
                        2,
                        total,
                        child: _F(
                          ctrl: _nameC,
                          focus: _nameF,
                          label: AppLocalizations.of(context).tr('name'),
                          hint: AppLocalizations.of(context).tr('enter_name'),
                          icon: Icons.person_outline_rounded,
                          error: _nameE,
                          action: TextInputAction.next,
                          onSubmit: (_) =>
                              (_useEmail ? _emailF : _phoneF).requestFocus(),
                        ),
                      ),
                      SizedBox(height: h * 0.016),
                      if (_useEmail) ...[
                        _stag(
                          3,
                          total,
                          child: _F(
                            ctrl: _emailC,
                            focus: _emailF,
                            label: AppLocalizations.of(context).tr('email'),
                            hint: 'you@example.com',
                            icon: Icons.email_outlined,
                            error: _emailE,
                            keyboardType: TextInputType.emailAddress,
                            action: TextInputAction.next,
                            onSubmit: (_) => _phoneF.requestFocus(),
                          ),
                        ),
                        SizedBox(height: h * 0.016),
                        _stag(
                          4,
                          total,
                          child: _F(
                            ctrl: _phoneC,
                            focus: _phoneF,
                            label: AppLocalizations.of(context).tr('phone_optional'),
                            hint: '07XXXXXXXX',
                            icon: Icons.phone_outlined,
                            error: _phoneE,
                            keyboardType: TextInputType.phone,
                            action: TextInputAction.next,
                            onSubmit: (_) => _passF.requestFocus(),
                          ),
                        ),
                      ] else
                        _stag(
                          3,
                          total,
                          child: _F(
                            ctrl: _phoneC,
                            focus: _phoneF,
                            label: AppLocalizations.of(context).tr('phone'),
                            hint: '07XXXXXXXX',
                            icon: Icons.phone_outlined,
                            error: _phoneE,
                            keyboardType: TextInputType.phone,
                            action: TextInputAction.next,
                            onSubmit: (_) => _passF.requestFocus(),
                          ),
                        ),
                      SizedBox(height: h * 0.016),
                      _stag(
                        5,
                        total,
                        child: _F(
                          ctrl: _passC,
                          focus: _passF,
                          label: AppLocalizations.of(context).tr('password'),
                          hint: '••••••••',
                          icon: Icons.lock_outline_rounded,
                          error: _passE,
                          obscure: _obscP,
                          action: TextInputAction.next,
                          onSubmit: (_) => _confF.requestFocus(),
                          suffixIcon: GestureDetector(
                            onTap: () => setState(() => _obscP = !_obscP),
                            child: Icon(
                              _obscP
                                  ? Icons.visibility_off_outlined
                                  : Icons.visibility_outlined,
                              color: cs.onSurface.withValues(alpha: 0.4),
                              size: h * 0.024,
                            ),
                          ),
                        ),
                      ),
                      SizedBox(height: h * 0.016),
                      _stag(
                        6,
                        total,
                        child: _F(
                          ctrl: _confC,
                          focus: _confF,
                          label: AppLocalizations.of(context).tr('confirm_password'),
                          hint: '••••••••',
                          icon: Icons.lock_outline_rounded,
                          error: _confE,
                          obscure: _obscC,
                          action: TextInputAction.done,
                          onSubmit: (_) => _onSignup(),
                          suffixIcon: GestureDetector(
                            onTap: () => setState(() => _obscC = !_obscC),
                            child: Icon(
                              _obscC
                                  ? Icons.visibility_off_outlined
                                  : Icons.visibility_outlined,
                              color: cs.onSurface.withValues(alpha: 0.4),
                              size: h * 0.024,
                            ),
                          ),
                        ),
                      ),
                      SizedBox(height: h * 0.018),
                      _stag(
                        7,
                        total,
                        child: _Chk(
                          value: _agree,
                          error: _termsE,
                          label: AppLocalizations.of(context).tr('agree_terms'),
                          onChanged: (v) => setState(() {
                            _agree = v ?? false;
                            _termsE = null;
                          }),
                        ),
                      ),
                      SizedBox(height: h * 0.006),
                      _stag(
                        7,
                        total,
                        child: _Chk(
                          value: _updates,
                          label: AppLocalizations.of(context).tr('notify_offers'),
                          onChanged: (v) =>
                              setState(() => _updates = v ?? false),
                        ),
                      ),
                      SizedBox(height: h * 0.025),
                      _stag(
                        8,
                        total,
                        child: _ShimmerBtn(
                          loading: _loading,
                          enabled: _canSubmit,
                          label: AppLocalizations.of(context).tr('signup'),
                          onTap: _onSignup,
                        ),
                      ),
                      SizedBox(height: h * 0.03),
                      _stag(
                        9,
                        total,
                        child: Center(
                          child: GestureDetector(
                            onTap: () => context.pushReplacement('/login'),
                            child: RichText(
                              text: TextSpan(
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: cs.onSurface.withValues(alpha: 0.6),
                                ),
                                children: [
                                  TextSpan(text: AppLocalizations.of(context).tr('have_account')),
                                  TextSpan(
                                    text: AppLocalizations.of(context).tr('login_cta'),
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
          ],
        ),
      ),
    );
  }
}

class _Tabs extends StatelessWidget {
  final bool useEmail;
  final VoidCallback onEmail, onPhone;
  const _Tabs({
    required this.useEmail,
    required this.onEmail,
    required this.onPhone,
  });
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isLight = Theme.of(context).brightness == Brightness.light;
    final h = MediaQuery.sizeOf(context).height;
    return Container(
      padding: EdgeInsets.all(h * 0.004),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(h * 0.016),
        color: isLight
            ? cs.surfaceContainerHighest.withValues(alpha: 0.35)
            : cs.surfaceContainerHighest.withValues(alpha: 0.12),
        border: Border.all(color: cs.outline.withValues(alpha: 0.08)),
      ),
      child: Row(
        children: [
          _TTab(
            label: AppLocalizations.of(context).tr('email_tab'),
            sel: useEmail,
            onTap: () {
              HapticFeedback.selectionClick();
              onEmail();
            },
          ),
          _TTab(
            label: AppLocalizations.of(context).tr('phone_tab'),
            sel: !useEmail,
            onTap: () {
              HapticFeedback.selectionClick();
              onPhone();
            },
          ),
        ],
      ),
    );
  }
}

class _TTab extends StatelessWidget {
  final String label;
  final bool sel;
  final VoidCallback onTap;
  const _TTab({required this.label, required this.sel, required this.onTap});
  @override
  Widget build(BuildContext context) {
    final h = MediaQuery.sizeOf(context).height;
    final cs = Theme.of(context).colorScheme;
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: EdgeInsets.symmetric(vertical: h * 0.011),
          decoration: BoxDecoration(
            color: sel ? AppColors.teal : Colors.transparent,
            borderRadius: BorderRadius.circular(h * 0.013),
          ),
          child: Center(
            child: Text(
              label,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: sel ? Colors.white : cs.onSurface.withValues(alpha: 0.6),
                fontWeight: sel ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _F extends StatelessWidget {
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
  const _F({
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

class _Chk extends StatelessWidget {
  final bool value;
  final String label;
  final String? error;
  final ValueChanged<bool?> onChanged;
  const _Chk({
    required this.value,
    required this.label,
    this.error,
    required this.onChanged,
  });
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final h = MediaQuery.sizeOf(context).height;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            SizedBox(
              width: h * 0.035,
              height: h * 0.035,
              child: Checkbox(
                value: value,
                onChanged: onChanged,
                activeColor: AppColors.teal,
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
            SizedBox(width: h * 0.01),
            Expanded(
              child: Text(
                label,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: cs.onSurface.withValues(alpha: 0.6),
                ),
              ),
            ),
          ],
        ),
        if (error != null)
          Padding(
            padding: EdgeInsets.only(top: h * 0.004, right: h * 0.045),
            child: Text(
              error!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: cs.error,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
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

class _SBg extends CustomPainter {
  final double progress;
  final Brightness brightness;
  _SBg({required this.progress, required this.brightness});
  @override
  void paint(Canvas canvas, Size size) {
    final isLight = brightness == Brightness.light;
    final w = size.width;
    final h = size.height;
    canvas.drawRect(
      Rect.fromLTWH(0, 0, w, h),
      Paint()..color = isLight ? Colors.white : const Color(0xFF050816),
    );
    final bx = w * (0.8 + sin(progress * pi) * 0.08);
    final by = h * (0.06 + sin(progress * pi * 0.7) * 0.03);
    canvas.drawCircle(
      Offset(bx, by),
      w * 0.4,
      Paint()
        ..shader =
            RadialGradient(
              colors: [
                AppColors.navy.withValues(alpha: isLight ? 0.05 : 0.1),
                Colors.transparent,
              ],
            ).createShader(
              Rect.fromCircle(center: Offset(bx, by), radius: w * 0.4),
            ),
    );
    final b2x = w * (0.2 + cos(progress * pi * 0.6) * 0.05);
    final b2y = h * (0.45 + sin(progress * pi * 0.4) * 0.04);
    canvas.drawCircle(
      Offset(b2x, b2y),
      w * 0.3,
      Paint()
        ..shader =
            RadialGradient(
              colors: [
                AppColors.teal.withValues(alpha: isLight ? 0.04 : 0.06),
                Colors.transparent,
              ],
            ).createShader(
              Rect.fromCircle(center: Offset(b2x, b2y), radius: w * 0.3),
            ),
    );
    final dp = Paint()
      ..color = AppColors.teal.withValues(alpha: isLight ? 0.06 : 0.04);
    final rng = Random(42);
    for (int i = 0; i < 6; i++) {
      canvas.drawCircle(
        Offset(rng.nextDouble() * w, rng.nextDouble() * h * 0.35),
        w * (0.004 + rng.nextDouble() * 0.006),
        dp,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _SBg o) =>
      o.progress != progress || o.brightness != brightness;
}
