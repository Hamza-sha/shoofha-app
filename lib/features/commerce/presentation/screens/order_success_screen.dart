// ignore: unused_import
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import 'package:shoofha/core/theme/app_colors.dart';
import 'package:shoofha/features/main_shell/presentation/main_shell.dart';

class OrderSuccessArgs {
  final String orderId;
  final double total;
  const OrderSuccessArgs({required this.orderId, required this.total});
}

class OrderSuccessScreen extends StatefulWidget {
  final OrderSuccessArgs args;
  const OrderSuccessScreen({super.key, required this.args});

  @override
  State<OrderSuccessScreen> createState() => _OrderSuccessScreenState();
}

class _OrderSuccessScreenState extends State<OrderSuccessScreen>
    with TickerProviderStateMixin {
  late final AnimationController _checkController;
  late final Animation<double> _checkScale;
  late final Animation<double> _checkOpacity;

  late final AnimationController _textController;
  late final Animation<double> _textOpacity;
  late final Animation<Offset> _textSlide;

  late final AnimationController _cardController;
  late final Animation<double> _cardOpacity;
  late final Animation<Offset> _cardSlide;

  late final AnimationController _buttonsController;
  late final Animation<double> _buttonsOpacity;

  late final AnimationController _ringController;
  late final Animation<double> _ringScale;
  late final Animation<double> _ringOpacity;

  @override
  void initState() {
    super.initState();

    _ringController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
    _ringScale = Tween<double>(begin: 0.3, end: 1.0).animate(
      CurvedAnimation(parent: _ringController, curve: Curves.easeOutCubic),
    );
    _ringOpacity = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _ringController,
        curve: const Interval(0.0, 0.5, curve: Curves.easeOut),
      ),
    );

    _checkController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );
    _checkScale = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _checkController, curve: Curves.easeOutBack),
    );
    _checkOpacity = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _checkController,
        curve: const Interval(0.0, 0.5, curve: Curves.easeOut),
      ),
    );

    _textController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _textOpacity = Tween<double>(
      begin: 0.0,
      end: 1.0,
    ).animate(CurvedAnimation(parent: _textController, curve: Curves.easeOut));
    _textSlide = Tween<Offset>(begin: const Offset(0, 0.15), end: Offset.zero)
        .animate(
          CurvedAnimation(parent: _textController, curve: Curves.easeOutCubic),
        );

    _cardController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _cardOpacity = Tween<double>(
      begin: 0.0,
      end: 1.0,
    ).animate(CurvedAnimation(parent: _cardController, curve: Curves.easeOut));
    _cardSlide = Tween<Offset>(begin: const Offset(0, 0.1), end: Offset.zero)
        .animate(
          CurvedAnimation(parent: _cardController, curve: Curves.easeOutCubic),
        );

    _buttonsController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );
    _buttonsOpacity = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _buttonsController, curve: Curves.easeOut),
    );

    _startSequence();
  }

  Future<void> _startSequence() async {
    await Future<void>.delayed(const Duration(milliseconds: 200));
    if (!mounted) return;
    _ringController.forward();
    HapticFeedback.heavyImpact();

    await Future<void>.delayed(const Duration(milliseconds: 300));
    if (!mounted) return;
    _checkController.forward();

    await Future<void>.delayed(const Duration(milliseconds: 400));
    if (!mounted) return;
    _textController.forward();

    await Future<void>.delayed(const Duration(milliseconds: 300));
    if (!mounted) return;
    _cardController.forward();

    await Future<void>.delayed(const Duration(milliseconds: 300));
    if (!mounted) return;
    _buttonsController.forward();
  }

  @override
  void dispose() {
    _checkController.dispose();
    _textController.dispose();
    _cardController.dispose();
    _buttonsController.dispose();
    _ringController.dispose();
    super.dispose();
  }

  void _goHome() {
    MainShellTabs.goHome();
    context.go('/app');
  }

  void _goOrders() => context.pushNamed('orders');

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final size = MediaQuery.sizeOf(context);
    final w = size.width;
    final h = size.height;
    final checkSize = w * 0.26;
    final ringSize = checkSize * 1.35;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _goHome();
        },
        child: Scaffold(
          body: Container(
            width: double.infinity,
            height: double.infinity,
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [AppColors.navy, AppColors.purple],
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
              ),
            ),
            child: SafeArea(
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: w * 0.08),
                child: Column(
                  children: [
                    SizedBox(height: h * 0.1),

                    // أيقونة النجاح مع ring + scale
                    SizedBox(
                      width: ringSize,
                      height: ringSize,
                      child: AnimatedBuilder(
                        animation: Listenable.merge([
                          _ringController,
                          _checkController,
                        ]),
                        builder: (_, __) => Stack(
                          alignment: Alignment.center,
                          children: [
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
                                      color: AppColors.teal.withOpacity(0.25),
                                      width: 2,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            FadeTransition(
                              opacity: _checkOpacity,
                              child: ScaleTransition(
                                scale: _checkScale,
                                child: Container(
                                  width: checkSize,
                                  height: checkSize,
                                  decoration: BoxDecoration(
                                    color: AppColors.teal.withOpacity(0.15),
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    Icons.check_rounded,
                                    color: AppColors.teal,
                                    size: checkSize * 0.55,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    SizedBox(height: h * 0.03),

                    // النص
                    SlideTransition(
                      position: _textSlide,
                      child: FadeTransition(
                        opacity: _textOpacity,
                        child: Column(
                          children: [
                            Text(
                              'تم إرسال الطلب بنجاح!',
                              style: theme.textTheme.headlineSmall?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                              ),
                              textAlign: TextAlign.center,
                            ),
                            SizedBox(height: h * 0.01),
                            Text(
                              'رح نبلّشك بتحديثات حالة الطلب أول بأول.',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: Colors.white.withOpacity(0.75),
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      ),
                    ),

                    SizedBox(height: h * 0.03),

                    // كارد التفاصيل
                    SlideTransition(
                      position: _cardSlide,
                      child: FadeTransition(
                        opacity: _cardOpacity,
                        child: Container(
                          width: double.infinity,
                          padding: EdgeInsets.all(w * 0.05),
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.08),
                            borderRadius: BorderRadius.circular(h * 0.02),
                            border: Border.all(
                              color: Colors.white.withOpacity(0.15),
                            ),
                          ),
                          child: Column(
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      'رقم الطلب: ${widget.args.orderId}',
                                      style: theme.textTheme.bodyMedium
                                          ?.copyWith(
                                            color: Colors.white.withOpacity(
                                              0.9,
                                            ),
                                            fontWeight: FontWeight.w600,
                                          ),
                                    ),
                                  ),
                                  GestureDetector(
                                    onTap: () async {
                                      await Clipboard.setData(
                                        ClipboardData(
                                          text: widget.args.orderId,
                                        ),
                                      );
                                      HapticFeedback.lightImpact();
                                      if (!context.mounted) return;
                                      ScaffoldMessenger.of(
                                        context,
                                      ).clearSnackBars();
                                      ScaffoldMessenger.of(
                                        context,
                                      ).showSnackBar(
                                        const SnackBar(
                                          content: Text('تم نسخ رقم الطلب ✅'),
                                        ),
                                      );
                                    },
                                    child: Icon(
                                      Icons.copy_rounded,
                                      color: Colors.white.withOpacity(0.7),
                                      size: h * 0.022,
                                    ),
                                  ),
                                ],
                              ),
                              SizedBox(height: h * 0.012),
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    'الإجمالي:',
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      color: Colors.white.withOpacity(0.8),
                                    ),
                                  ),
                                  Text(
                                    '${widget.args.total.toStringAsFixed(2)} د.أ',
                                    style: theme.textTheme.titleMedium
                                        ?.copyWith(
                                          color: AppColors.teal,
                                          fontWeight: FontWeight.w800,
                                        ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),

                    const Spacer(),

                    // الأزرار
                    FadeTransition(
                      opacity: _buttonsOpacity,
                      child: Column(
                        children: [
                          SizedBox(
                            width: double.infinity,
                            height: h * 0.055,
                            child: FilledButton(
                              onPressed: _goOrders,
                              style: FilledButton.styleFrom(
                                backgroundColor: AppColors.teal,
                              ),
                              child: const Text('تتبع الطلب'),
                            ),
                          ),
                          SizedBox(height: h * 0.012),
                          SizedBox(
                            width: double.infinity,
                            height: h * 0.055,
                            child: OutlinedButton(
                              onPressed: _goHome,
                              style: OutlinedButton.styleFrom(
                                foregroundColor: Colors.white,
                                side: BorderSide(
                                  color: Colors.white.withOpacity(0.4),
                                ),
                              ),
                              child: const Text('الرجوع للرئيسية'),
                            ),
                          ),
                        ],
                      ),
                    ),

                    SizedBox(height: h * 0.04),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
