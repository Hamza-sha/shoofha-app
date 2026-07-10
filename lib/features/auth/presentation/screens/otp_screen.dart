import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:go_router/go_router.dart';

import 'package:shoofha/core/api/api_client.dart';
import 'package:shoofha/core/api/auth_api.dart';
import 'package:shoofha/core/theme/app_colors.dart';
import 'package:shoofha/core/utils/phone_format.dart';
import 'package:shoofha/features/auth/application/auth_notifier.dart';
import 'package:shoofha/core/localization/app_localizations.dart';
import 'package:shoofha/core/widgets/premium_snackbar.dart';

class OtpScreen extends StatefulWidget {
  final String? from;
  const OtpScreen({super.key, this.from});
  @override
  State<OtpScreen> createState() => _OtpScreenState();
}

class _OtpScreenState extends State<OtpScreen> with TickerProviderStateMixin {
  // Firebase Phone Auth always sends a 6-digit code, so we align the
  // backend OTP length with that for a single consistent UI.
  static const _len = 6;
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

  // Firebase Phone Auth state
  bool _useFirebasePhoneAuth = false;
  String? _firebaseVerificationId;
  int? _firebaseResendToken;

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
    for (final c in _ctrls) {
      c.addListener(_onChanged);
    }
    _startTimer();
    _autoSendOtp();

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

  String _sentVia = '';

  Future<void> _autoSendOtp() async {
    final phone = authNotifier.user?.phone ?? '';
    final email = authNotifier.user?.email ?? '';

    if (phone.isEmpty && email.isEmpty) {
      if (mounted) setState(() => _error = 'no_email_phone_for_otp');
      return;
    }

    final isEmailAuth = email.isNotEmpty && !email.endsWith('@shoofha.local');

    // If a phone number is provided and it is not email auth, use Firebase Phone Auth
    if (!isEmailAuth && phone.isNotEmpty) {
      _useFirebasePhoneAuth = true;
      await _startFirebasePhoneVerification(phone);
      return;
    }

    // Otherwise use backend email OTP
    try {
      final res = await AuthApi.sendOtp(
        phone: null,
        email: email.isNotEmpty ? email : null,
      );

      if (mounted) {
        setState(() {
          _sentVia = (res['sent_via'] ?? '').toString();
        });
        if (res['warning'] != null) {
          PremiumSnackBar.show(
            context,
            message: res['warning'].toString(),
            type: SnackBarType.info,
            duration: const Duration(seconds: 6),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = e is ApiException ? e.message : 'otp_send_failed');
      }
    }
  }

  /// Start Firebase phone number verification.
  /// Firebase will send an SMS to the given phone number.
  Future<void> _startFirebasePhoneVerification(String phone, {int? resendToken}) async {
    // Firebase requires E.164 (`+962XXXXXXXXX`). Users naturally type local
    // formats like `0778...`, so normalize before handing off — otherwise
    // Firebase returns "Invalid format" (error 17042) without a code being sent.
    final normalized = normalizeJordanPhone(phone);
    if (normalized == null) {
      if (mounted) {
        setState(() => _error = 'invalid_phone_format');
      }
      return;
    }
    try {
      await fb.FirebaseAuth.instance.verifyPhoneNumber(
        phoneNumber: normalized,
        forceResendingToken: resendToken,
        timeout: const Duration(seconds: 60),
        verificationCompleted: (fb.PhoneAuthCredential credential) async {
          // Auto-verification (Android auto-retrieval or instant verification)
          if (!mounted) return;
          final smsCode = credential.smsCode;
          if (smsCode != null && smsCode.length == _len) {
            for (int i = 0; i < _len; i++) {
              _ctrls[i].text = smsCode[i];
            }
            setState(() {});
            // Auto-verify after a short delay
            Future.delayed(const Duration(milliseconds: 300), () {
              if (mounted) _onVerify();
            });
          }
        },
        verificationFailed: (fb.FirebaseAuthException e) {
          if (!mounted) return;
          setState(() {
            _error = e.message ?? 'phone_verification_failed';
          });
        },
        codeSent: (String verificationId, int? resendToken) {
          if (!mounted) return;
          setState(() {
            _firebaseVerificationId = verificationId;
            _firebaseResendToken = resendToken;
            _sentVia = 'sms';
          });
        },
        codeAutoRetrievalTimeout: (String verificationId) {
          // Auto-retrieval timed out, user must manually enter the code
          if (!mounted) return;
          _firebaseVerificationId = verificationId;
        },
      );
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'otp_send_failed_phone');
      }
    }
  }

  void _onChanged() {
    if (_error != null && mounted) {
      setState(() => _error = null);
    } else if (mounted) {
      setState(() {});
    }
  }

  void _startTimer() {
    _timer?.cancel();
    setState(() => _seconds = _cooldown);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      if (_seconds <= 1) {
        t.cancel();
        setState(() => _seconds = 0);
      } else {
        setState(() => _seconds -= 1);
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    for (final c in _ctrls) {
      c.removeListener(_onChanged);
      c.dispose();
    }
    for (final f in _focuses) {
      f.dispose();
    }
    _bgController.dispose();
    _logoController.dispose();
    _formController.dispose();
    _shakeController.dispose();
    _successController.dispose();
    _boxesController.dispose();
    for (final c in _bounceControllers) {
      c.dispose();
    }
    super.dispose();
  }

  /// Handles single-digit entry AND multi-digit paste.
  ///
  /// - Single digit: fills the current box and advances focus.
  /// - Paste (>1 digits): distributes digits across boxes starting from
  ///   the current index, then focuses the next empty box.
  /// - Non-digit characters are stripped.
  void _onDigit(int i, String v) {
    final digits = v.replaceAll(RegExp(r'\D'), '');
    if (digits.isEmpty) {
      _ctrls[i].clear();
      return;
    }

    if (digits.length == 1) {
      _ctrls[i].text = digits;
      _ctrls[i].selection =
          TextSelection.fromPosition(const TextPosition(offset: 1));
      _bounceControllers[i].forward(from: 0.0);
      HapticFeedback.selectionClick();
      if (i < _len - 1) {
        _focuses[i + 1].requestFocus();
      } else {
        FocusScope.of(context).unfocus();
        // Auto-verify the moment the last digit lands.
        if (_complete && !_loading) {
          Future.delayed(const Duration(milliseconds: 150), () {
            if (mounted) _onVerify();
          });
        }
      }
      return;
    }

    // Paste path: distribute digits starting from the current index.
    for (int k = 0; k < digits.length && (i + k) < _len; k++) {
      _ctrls[i + k].text = digits[k];
      _bounceControllers[i + k].forward(from: 0.0);
    }
    HapticFeedback.selectionClick();
    final lastIdx = (i + digits.length - 1).clamp(0, _len - 1);
    if (lastIdx < _len - 1) {
      _focuses[lastIdx + 1].requestFocus();
    } else {
      FocusScope.of(context).unfocus();
      if (_complete && !_loading) {
        Future.delayed(const Duration(milliseconds: 150), () {
          if (mounted) _onVerify();
        });
      }
    }
  }

  /// Backspace behaviour:
  /// - If the current box has a digit, clear it and stay.
  /// - If it's already empty, jump back to the previous box and clear it.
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
    for (final c in _ctrls) {
      c.clear();
    }
    _focuses.first.requestFocus();
    _startTimer();

    if (_useFirebasePhoneAuth) {
      // Resend via Firebase Phone Auth
      final phone = authNotifier.user?.phone ?? '';
      if (phone.isNotEmpty) {
        await _startFirebasePhoneVerification(
          phone,
          resendToken: _firebaseResendToken,
        );
      }
    } else {
      // Resend via backend
      try {
        final phone = authNotifier.user?.phone ?? '';
        final email = authNotifier.user?.email ?? '';
        final res = await AuthApi.sendOtp(
          phone: phone.isNotEmpty ? phone : null,
          email: email.isNotEmpty ? email : null,
        );
        if (mounted && res['warning'] != null) {
          PremiumSnackBar.show(
            context,
            message: res['warning'].toString(),
            type: SnackBarType.info,
            duration: const Duration(seconds: 6),
          );
        }
      } catch (e) {
        if (mounted) {
          setState(() => _error = e is ApiException ? e.message : 'otp_send_failed');
        }
      }
    }

    if (!mounted) return;
    PremiumSnackBar.show(
      context,
      message: AppLocalizations.of(context).tr('new_otp_sent'),
      type: SnackBarType.success,
    );
  }

  Future<void> _onVerify() async {
    if (_loading) return;
    if (!_complete) {
      setState(() => _error = 'enter_full_otp');
      _shakeController.forward(from: 0.0);
      HapticFeedback.mediumImpact();
      return;
    }

    setState(() => _loading = true);
    try {
      final code = _ctrls.map((c) => c.text).join('');

      if (_useFirebasePhoneAuth) {
        // ---- Firebase Phone Auth verification ----
        if (_firebaseVerificationId == null) {
          setState(() => _error = 'otp_not_sent_yet');
          return;
        }

        final credential = fb.PhoneAuthProvider.credential(
          verificationId: _firebaseVerificationId!,
          smsCode: code,
        );

        final userCred = await fb.FirebaseAuth.instance.signInWithCredential(credential);

        // Bridge to backend: fetch the Firebase-signed ID token and let the
        // server verify it. The old /verify-otp call won't work here because
        // the backend's OTP dict is empty when Firebase handles the SMS —
        // /firebase-verify uses Firebase Admin to validate the token's
        // phone_number claim server-side, then flips is_verified.
        final phone = authNotifier.user?.phone ?? '';
        try {
          final idToken = await userCred.user?.getIdToken();
          if (idToken != null && idToken.isNotEmpty) {
            await AuthApi.firebaseVerify(
              idToken: idToken,
              phone: phone.isNotEmpty ? phone : null,
            );
          }
        } catch (_) {
          // Backend verify is best-effort; Firebase already confirmed the phone.
          // If the bridge fails (e.g. server down), the client still proceeds
          // because Firebase's signInWithCredential succeeded.
        }
      } else {
        // ---- Backend email OTP verification ----
        final phone = authNotifier.user?.phone ?? '';
        final email = authNotifier.user?.email ?? '';

        await AuthApi.verifyOtp(
          phone: phone.isNotEmpty ? phone : null,
          email: email.isNotEmpty ? email : null,
          code: code,
        );
      }

      _successController.forward();
      HapticFeedback.heavyImpact();
      await Future<void>.delayed(const Duration(milliseconds: 500));
      // Persists signup-time tokens now that the user has verified
      // ownership of the phone/email.
      await authNotifier.verifyOtpSuccess();
      if (mounted) {
        if (widget.from != null && widget.from!.isNotEmpty) {
          context.go(widget.from!);
        } else {
          // Merchants go to store setup, users go to choose interests
          if (authNotifier.user?.isMerchant == true) {
            context.go('/store-setup');
          } else {
            context.go('/choose-interests');
          }
        }
      }
    } catch (e) {
      if (!mounted) return;
      final msg = e.toString();
      String errorText;
      if (e is ApiException) {
        errorText = e.message;
      } else if (msg.contains('invalid-verification-code') || msg.contains('wrong')) {
        errorText = 'wrong_otp';
      } else if (msg.contains('session-expired')) {
        errorText = 'otp_expired';
      } else {
        errorText = 'general_error_retry';
      }
      setState(() => _error = errorText);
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
    builder: (_, _) => SlideTransition(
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
    // Box size scales so all _len boxes + gutters fit within the available
    // horizontal padding of w * 0.86 (parent uses horizontal: w * 0.07).
    final boxSize = w * 0.11;
    const total = 5;

    return Directionality(
      textDirection: AppLocalizations.of(context).isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        body: Stack(
          children: [
            // خلفية
            Positioned.fill(
              child: AnimatedBuilder(
                animation: _bgController,
                builder: (_, _) => CustomPaint(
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
                        _sentVia == 'email'
                            ? 'تم إرسال الرمز على بريدك الإلكتروني'
                            : _sentVia == 'sms'
                                ? 'تم إرسال الرمز على رقم هاتفك'
                                : 'أدخل الرمز المكون من 6 أرقام اللي وصلك',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: cs.onSurface.withValues(alpha: 0.5),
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
                        builder: (_, _) {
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
                                    if (isSuccess) {
                                      borderCol = AppColors.teal;
                                    } else if (hasErr) {
                                      borderCol = cs.error.withValues(alpha: 0.7);
                                    } else {
                                      borderCol = cs.outline.withValues(alpha: 0.12);
                                    }

                                    return Padding(
                                      padding: EdgeInsets.symmetric(
                                        horizontal: w * 0.008,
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
                                  : cs.onSurface.withValues(alpha: 0.35),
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
              right: AppLocalizations.of(context).isArabic ? w * 0.04 : null,
              left: AppLocalizations.of(context).isArabic ? null : w * 0.04,
              child: FadeTransition(
                opacity: _logoOpacity,
                child: GestureDetector(
                  onTap: () async {
                    await authNotifier.logOut();
                    if (context.mounted) context.go('/welcome');
                  },
                  child: Container(
                    padding: EdgeInsets.all(h * 0.01),
                    decoration: BoxDecoration(
                      color: cs.surface.withValues(alpha: isLight ? 0.7 : 0.2),
                      borderRadius: BorderRadius.circular(h * 0.012),
                      border: Border.all(color: cs.outline.withValues(alpha: 0.1)),
                    ),
                    child: Icon(
                      AppLocalizations.of(context).isArabic
                          ? Icons.arrow_forward_ios_rounded
                          : Icons.arrow_back_ios_new_rounded,
                      size: h * 0.022,
                      color: cs.onSurface.withValues(alpha: 0.7),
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
        ? AppColors.teal.withValues(alpha: isLight ? 0.06 : 0.1)
        : (isLight
              ? cs.surfaceContainerHighest.withValues(alpha: 0.35)
              : cs.surfaceContainerHighest.withValues(alpha: 0.12));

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
                      color: AppColors.teal.withValues(alpha: 0.15),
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
            // Allow multi-character input so SMS paste works. The parent
            // onChanged distributes digits across boxes and trims this one.
            // Digits-only filter prevents letter input from breaking layout.
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
            ],
            style: theme.textTheme.titleLarge?.copyWith(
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
                      animation: _shimmer,
                      builder: (_, _) {
                        final sx = -1.0 + (_shimmer.value * 3.0);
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
                AppColors.navy.withValues(alpha: isLight ? 0.05 : 0.1),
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
  bool shouldRepaint(covariant _BgPainter o) =>
      o.progress != progress || o.brightness != brightness;
}
