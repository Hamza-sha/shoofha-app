import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:shoofha/core/theme/app_colors.dart';
import 'package:shoofha/core/api/api_client.dart';
import 'package:shoofha/features/auth/application/auth_notifier.dart';
import 'package:shoofha/core/localization/app_localizations.dart';

class AdminLoginScreen extends StatefulWidget {
  const AdminLoginScreen({super.key});
  @override
  State<AdminLoginScreen> createState() => _AdminLoginScreenState();
}

class _AdminLoginScreenState extends State<AdminLoginScreen>
    with TickerProviderStateMixin {
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _emailFocus = FocusNode();
  final _passFocus = FocusNode();
  bool _obscure = true, _loading = false;
  String? _error;

  late final AnimationController _bgCtrl;
  late final AnimationController _logoCtrl;
  late final AnimationController _formCtrl;
  late final Animation<double> _logoScale, _logoOp;

  bool get _canSubmit =>
      _emailCtrl.text.trim().isNotEmpty && _passCtrl.text.trim().isNotEmpty;

  @override
  void initState() {
    super.initState();
    _emailCtrl.addListener(() => setState(() {}));
    _passCtrl.addListener(() => setState(() {}));

    _bgCtrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 8),
    )..repeat(reverse: true);

    _logoCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
    _logoScale = Tween<double>(begin: 0.7, end: 1.0).animate(
      CurvedAnimation(parent: _logoCtrl, curve: Curves.easeOutBack),
    );
    _logoOp = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _logoCtrl,
        curve: const Interval(0.0, 0.6, curve: Curves.easeOut),
      ),
    );

    _formCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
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
    super.dispose();
  }

  Future<void> _onLogin() async {
    if (!_canSubmit || _loading) return;
    FocusScope.of(context).unfocus();

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      // Log out current user first if any
      if (authNotifier.isLoggedIn) {
        await authNotifier.logOut();
      }
      await authNotifier.adminLogin(
        email: _emailCtrl.text.trim(),
        password: _passCtrl.text.trim(),
      );
      HapticFeedback.heavyImpact();
      if (mounted) context.go('/admin');
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
      HapticFeedback.mediumImpact();
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'حدث خطأ في الاتصال');
      HapticFeedback.mediumImpact();
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Animation<double> _staggerOp(int i, int total) {
    final s = (i / total) * 0.5;
    final e = (s + 0.5).clamp(0.0, 1.0);
    return Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _formCtrl,
        curve: Interval(s, e, curve: Curves.easeOut),
      ),
    );
  }

  Animation<Offset> _staggerSlide(int i, int total) {
    final s = (i / total) * 0.5;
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
          position: _staggerSlide(i, t),
          child: FadeTransition(opacity: _staggerOp(i, t), child: child),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final size = MediaQuery.sizeOf(context);
    final w = size.width;
    final h = size.height;
    const total = 6;

    return Directionality(
      textDirection: AppLocalizations.of(context).isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        body: Stack(
          children: [
            // Background
            Positioned.fill(
              child: AnimatedBuilder(
                animation: _bgCtrl,
                builder: (_, _) => CustomPaint(
                  painter: _AdminBgPainter(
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
                    SizedBox(height: h * 0.08),

                    // Logo
                    Center(
                      child: FadeTransition(
                        opacity: _logoOp,
                        child: ScaleTransition(
                          scale: _logoScale,
                          child: Container(
                            width: h * 0.1,
                            height: h * 0.1,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: const LinearGradient(
                                colors: [AppColors.navy, AppColors.purple],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: AppColors.navy.withValues(alpha: 0.3),
                                  blurRadius: h * 0.04,
                                  offset: Offset(0, h * 0.015),
                                ),
                              ],
                            ),
                            child: Icon(
                              Icons.admin_panel_settings_rounded,
                              color: Colors.white,
                              size: h * 0.05,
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
                        'لوحة التحكم',
                        style: theme.textTheme.headlineMedium?.copyWith(
                          fontWeight: FontWeight.w900,
                          letterSpacing: -0.5,
                          color: AppColors.navy,
                        ),
                      ),
                    ),
                    SizedBox(height: h * 0.006),
                    _stag(
                      0,
                      total,
                      child: Text(
                        'سجّل دخول بحساب المشرف',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: cs.onSurface.withValues(alpha: 0.5),
                        ),
                      ),
                    ),

                    SizedBox(height: h * 0.04),

                    // Email field
                    _stag(
                      1,
                      total,
                      child: _buildField(
                        controller: _emailCtrl,
                        focusNode: _emailFocus,
                        label: 'البريد الإلكتروني',
                        icon: Icons.email_outlined,
                        keyboard: TextInputType.emailAddress,
                        onSubmit: () => _passFocus.requestFocus(),
                      ),
                    ),

                    SizedBox(height: h * 0.02),

                    // Password field
                    _stag(
                      2,
                      total,
                      child: _buildField(
                        controller: _passCtrl,
                        focusNode: _passFocus,
                        label: 'كلمة المرور',
                        icon: Icons.lock_outlined,
                        obscure: _obscure,
                        suffixIcon: IconButton(
                          icon: Icon(
                            _obscure
                                ? Icons.visibility_off_outlined
                                : Icons.visibility_outlined,
                            color: cs.onSurface.withValues(alpha: 0.4),
                            size: h * 0.024,
                          ),
                          onPressed: () =>
                              setState(() => _obscure = !_obscure),
                        ),
                        onSubmit: _onLogin,
                      ),
                    ),

                    // Error message
                    if (_error != null) ...[
                      SizedBox(height: h * 0.015),
                      _stag(
                        3,
                        total,
                        child: Container(
                          width: double.infinity,
                          padding: EdgeInsets.symmetric(
                            horizontal: w * 0.04,
                            vertical: h * 0.012,
                          ),
                          decoration: BoxDecoration(
                            color: cs.error.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: cs.error.withValues(alpha: 0.2),
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.error_outline,
                                  color: cs.error, size: h * 0.022),
                              SizedBox(width: w * 0.02),
                              Expanded(
                                child: Text(
                                  _error!,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: cs.error,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],

                    SizedBox(height: h * 0.035),

                    // Login button
                    _stag(
                      4,
                      total,
                      child: GestureDetector(
                        onTap: _canSubmit && !_loading ? _onLogin : null,
                        child: AnimatedOpacity(
                          duration: const Duration(milliseconds: 200),
                          opacity: _canSubmit && !_loading ? 1.0 : 0.5,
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
                              boxShadow: _canSubmit
                                  ? [
                                      BoxShadow(
                                        color:
                                            AppColors.navy.withValues(alpha: 0.3),
                                        blurRadius: h * 0.025,
                                        offset: Offset(0, h * 0.01),
                                      ),
                                    ]
                                  : null,
                            ),
                            child: Center(
                              child: _loading
                                  ? SizedBox(
                                      width: h * 0.028,
                                      height: h * 0.028,
                                      child:
                                          const CircularProgressIndicator(
                                        color: Colors.white,
                                        strokeWidth: 2.5,
                                      ),
                                    )
                                  : Text(
                                      'دخول',
                                      style: theme.textTheme.titleSmall
                                          ?.copyWith(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: 0.5,
                                      ),
                                    ),
                            ),
                          ),
                        ),
                      ),
                    ),

                    SizedBox(height: h * 0.025),

                    // Back to app
                    _stag(
                      5,
                      total,
                      child: Center(
                        child: TextButton(
                          onPressed: () {
                            final r = GoRouter.of(context);
                            r.canPop() ? r.pop() : r.go('/welcome');
                          },
                          child: Text(
                            'الرجوع للتطبيق',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: AppColors.teal,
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
          ],
        ),
      ),
    );
  }

  Widget _buildField({
    required TextEditingController controller,
    required FocusNode focusNode,
    required String label,
    required IconData icon,
    TextInputType keyboard = TextInputType.text,
    bool obscure = false,
    Widget? suffixIcon,
    VoidCallback? onSubmit,
  }) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isLight = theme.brightness == Brightness.light;
    final h = MediaQuery.sizeOf(context).height;

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(h * 0.018),
        color: isLight
            ? cs.surfaceContainerHighest.withValues(alpha: 0.35)
            : cs.surfaceContainerHighest.withValues(alpha: 0.12),
        border: Border.all(color: cs.outline.withValues(alpha: 0.1)),
      ),
      child: TextField(
        controller: controller,
        focusNode: focusNode,
        obscureText: obscure,
        keyboardType: keyboard,
        textDirection: TextDirection.ltr,
        textAlign: TextAlign.right,
        style: theme.textTheme.bodyLarge?.copyWith(
          fontWeight: FontWeight.w600,
        ),
        decoration: InputDecoration(
          hintText: label,
          hintStyle: theme.textTheme.bodyLarge?.copyWith(
            color: cs.onSurface.withValues(alpha: 0.35),
            fontWeight: FontWeight.w500,
          ),
          prefixIcon: Icon(icon,
              color: cs.onSurface.withValues(alpha: 0.4), size: h * 0.024),
          suffixIcon: suffixIcon,
          border: InputBorder.none,
          contentPadding: EdgeInsets.symmetric(
            horizontal: h * 0.02,
            vertical: h * 0.02,
          ),
        ),
        onSubmitted: (_) => onSubmit?.call(),
      ),
    );
  }
}

class _AdminBgPainter extends CustomPainter {
  final double progress;
  final Brightness brightness;
  _AdminBgPainter({required this.progress, required this.brightness});

  @override
  void paint(Canvas canvas, Size size) {
    final isLight = brightness == Brightness.light;
    final w = size.width;
    final h = size.height;

    canvas.drawRect(
      Rect.fromLTWH(0, 0, w, h),
      Paint()..color = isLight ? Colors.white : const Color(0xFF050816),
    );

    final bx = w * (0.8 + sin(progress * pi) * 0.06);
    final by = h * (0.1 + sin(progress * pi * 0.7) * 0.04);
    canvas.drawCircle(
      Offset(bx, by),
      w * 0.45,
      Paint()
        ..shader = RadialGradient(
          colors: [
            AppColors.purple.withValues(alpha: isLight ? 0.06 : 0.1),
            Colors.transparent,
          ],
        ).createShader(
          Rect.fromCircle(center: Offset(bx, by), radius: w * 0.45),
        ),
    );

    final b2x = w * (0.15 + cos(progress * pi * 0.5) * 0.05);
    final b2y = h * (0.55 + sin(progress * pi * 0.3) * 0.04);
    canvas.drawCircle(
      Offset(b2x, b2y),
      w * 0.35,
      Paint()
        ..shader = RadialGradient(
          colors: [
            AppColors.navy.withValues(alpha: isLight ? 0.04 : 0.07),
            Colors.transparent,
          ],
        ).createShader(
          Rect.fromCircle(center: Offset(b2x, b2y), radius: w * 0.35),
        ),
    );
  }

  @override
  bool shouldRepaint(covariant _AdminBgPainter o) =>
      o.progress != progress || o.brightness != brightness;
}
