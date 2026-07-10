import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:shoofha/core/theme/app_colors.dart';
import 'package:shoofha/features/store/domain/store_models.dart';

class StyleSwipeScreen extends StatefulWidget {
  const StyleSwipeScreen({super.key});

  @override
  State<StyleSwipeScreen> createState() => _StyleSwipeScreenState();
}

class _StyleSwipeScreenState extends State<StyleSwipeScreen> with TickerProviderStateMixin {
  late List<StoreProduct> _swipeProducts;
  int _currentIndex = 0;
  bool _gameFinished = false;
  double _swipeOffset = 0.0;
  double _swipeAngle = 0.0;
  bool _isDragging = false;

  // Lucky Wheel States
  late AnimationController _wheelController;
  late Animation<double> _wheelAnimation;
  bool _wheelSpinning = false;
  int _selectedRewardIndex = 0;

  final List<String> _rewards = [
    'توصيل مجاني 🛵',
    'خصم 15% 🏷️',
    'كوبون بقيمة 5 د.أ 💵',
    'خصم 20% للبث القادم ⚡',
    'توصيل مجاني 🛵',
    'خصم 10% 🏷️',
    'كوبون بقيمة 3 د.أ 💵',
    'خصم 25% للبث القادم ⚡',
  ];

  final List<Color> _rewardColors = [
    AppColors.navy,
    AppColors.teal,
    AppColors.purple,
    AppColors.orange,
    AppColors.navy.withValues(alpha: 0.8),
    AppColors.teal.withValues(alpha: 0.8),
    AppColors.purple.withValues(alpha: 0.8),
    AppColors.orange.withValues(alpha: 0.8),
  ];

  @override
  void initState() {
    super.initState();
    // Pick 10 random products or first 10
    _swipeProducts = List.from(kStoreProducts)..shuffle();
    if (_swipeProducts.length > 10) {
      _swipeProducts = _swipeProducts.sublist(0, 10);
    }

    _wheelController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 4),
    );
  }

  @override
  void dispose() {
    _wheelController.dispose();
    super.dispose();
  }

  void _onSwipe(bool liked) {
    HapticFeedback.mediumImpact();
    setState(() {
      _currentIndex++;
      _swipeOffset = 0.0;
      _swipeAngle = 0.0;
      _isDragging = false;
      if (_currentIndex >= _swipeProducts.length) {
        _gameFinished = true;
      }
    });
  }

  void _spinWheel() {
    if (_wheelSpinning) return;
    HapticFeedback.mediumImpact();
    
    final random = Random();
    _selectedRewardIndex = random.nextInt(_rewards.length);
    
    // Calculates a random spin angle ending on the chosen segment
    final segmentDegrees = 360 / _rewards.length;
    final targetDegrees = (360 * 5) + (360 - (_selectedRewardIndex * segmentDegrees)) + (segmentDegrees / 2);
    final targetRadians = targetDegrees * (pi / 180);

    setState(() {
      _wheelSpinning = true;
    });

    _wheelAnimation = Tween<double>(
      begin: 0.0,
      end: targetRadians,
    ).animate(CurvedAnimation(
      parent: _wheelController,
      curve: Curves.easeOutCubic,
    ));

    // Simulate haptic ticks during wheel rotation deceleration
    _wheelController.addListener(() {
      if (_wheelController.value > 0.05 && _wheelController.value < 0.95) {
        if (random.nextDouble() < 0.15) {
          HapticFeedback.lightImpact();
        }
      }
    });

    _wheelController.forward(from: 0.0).then((_) {
      HapticFeedback.mediumImpact();
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Text(
            'مبروك! 🎉',
            textAlign: TextAlign.center,
            style: TextStyle(fontWeight: FontWeight.w800, fontFamily: 'Cairo'),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'لقد ربحت جائزة تحدي الأناقة اليومي:',
                textAlign: TextAlign.center,
                style: TextStyle(fontFamily: 'Cairo'),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                decoration: BoxDecoration(
                  color: AppColors.teal.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.teal, width: 1.5),
                ),
                child: Text(
                  _rewards[_selectedRewardIndex],
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: AppColors.navy,
                    fontFamily: 'Cairo',
                  ),
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'تم إضافة الكوبون لحسابك بنجاح!',
                style: TextStyle(fontSize: 12, color: Colors.grey, fontFamily: 'Cairo'),
              ),
            ],
          ),
          actions: [
            Center(
              child: FilledButton(
                onPressed: () {
                  Navigator.pop(ctx); // Close dialog
                  context.go('/app'); // Back to main feed
                },
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.teal,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                child: const Text('ابدأ التسوق الآن', style: TextStyle(fontFamily: 'Cairo')),
              ),
            ),
          ],
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isLight = theme.brightness == Brightness.light;

    return Scaffold(
      appBar: AppBar(
        title: const Text('تحدي الأناقة اليومي', style: TextStyle(fontWeight: FontWeight.w800, fontFamily: 'Cairo')),
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded),
          onPressed: () => Navigator.maybePop(context),
        ),
      ),
      body: SafeArea(
        child: Container(
          width: double.infinity,
          height: double.infinity,
          padding: const EdgeInsets.all(16.0),
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 500),
            transitionBuilder: (child, animation) => FadeTransition(opacity: animation, child: child),
            child: !_gameFinished
                ? _buildSwipeInterface(size, theme, cs, isLight)
                : _buildLuckyWheelInterface(size, theme, cs),
          ),
        ),
      ),
    );
  }

  Widget _buildSwipeInterface(Size size, ThemeData theme, ColorScheme cs, bool isLight) {
    final currentProduct = _swipeProducts[_currentIndex];
    
    return Column(
      key: const ValueKey(1),
      children: [
        // Top instruction
        Text(
          'اسحب يميناً للموديلات التي تعجبك ويساراً للتخطي\n(${_currentIndex + 1} / 10)',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.w600,
            color: AppColors.greyText,
            fontFamily: 'Cairo',
          ),
        ),
        const SizedBox(height: 20),

        // Product Card Stack
        Expanded(
          child: Stack(
            alignment: Alignment.center,
            children: [
              // Next card behind (preview)
              if (_currentIndex < _swipeProducts.length - 1)
                Opacity(
                  opacity: 0.6,
                  child: Transform.scale(
                    scale: 0.94,
                    child: _buildProductCard(_swipeProducts[_currentIndex + 1], size, theme, cs, isLight, enabled: false),
                  ),
                ),

              // Active card with dragging support
              GestureDetector(
                onPanStart: (details) {
                  setState(() {
                    _isDragging = true;
                  });
                },
                onPanUpdate: (details) {
                  setState(() {
                    _swipeOffset += details.delta.dx;
                    // Rotate slightly based on offset
                    _swipeAngle = (_swipeOffset / size.width) * 0.35;
                  });
                },
                onPanEnd: (details) {
                  if (_swipeOffset.abs() > size.width * 0.35) {
                    _onSwipe(_swipeOffset > 0);
                  } else {
                    setState(() {
                      _swipeOffset = 0.0;
                      _swipeAngle = 0.0;
                      _isDragging = false;
                    });
                  }
                },
                child: Transform.translate(
                  offset: Offset(_swipeOffset, 0),
                  child: Transform.rotate(
                    angle: _swipeAngle,
                    child: _buildProductCard(currentProduct, size, theme, cs, isLight, enabled: true),
                  ),
                ),
              ),

              // Like / Dislike badges
              if (_isDragging && _swipeOffset.abs() > 40)
                Positioned(
                  top: 40,
                  right: _swipeOffset > 0 ? 40 : null,
                  left: _swipeOffset < 0 ? 40 : null,
                  child: Transform.rotate(
                    angle: _swipeOffset > 0 ? -0.15 : 0.15,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      decoration: BoxDecoration(
                        color: _swipeOffset > 0 ? Colors.green.withValues(alpha: 0.9) : Colors.red.withValues(alpha: 0.9),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: Colors.white,
                          width: 2.0,
                        ),
                      ),
                      child: Text(
                        _swipeOffset > 0 ? 'أعجبني' : 'تخطي',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          fontSize: 20,
                          fontFamily: 'Cairo',
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 24),

        // Bottom Action buttons
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // Dislike button
            _buildRoundActionButton(
              icon: Icons.close_rounded,
              color: Colors.redAccent,
              onTap: () {
                setState(() {
                  _swipeOffset = -size.width * 0.5;
                });
                Future.delayed(const Duration(milliseconds: 150), () => _onSwipe(false));
              },
            ),
            const SizedBox(width: 40),
            // Like button
            _buildRoundActionButton(
              icon: Icons.favorite_rounded,
              color: AppColors.teal,
              onTap: () {
                setState(() {
                  _swipeOffset = size.width * 0.5;
                });
                Future.delayed(const Duration(milliseconds: 150), () => _onSwipe(true));
              },
            ),
          ],
        ),
        const SizedBox(height: 16),
      ],
    );
  }

  Widget _buildProductCard(StoreProduct p, Size size, ThemeData theme, ColorScheme cs, bool isLight, {required bool enabled}) {
    return Container(
      width: size.width * 0.85,
      height: size.height * 0.52,
      decoration: BoxDecoration(
        color: isLight ? Colors.white : const Color(0xFF131729),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: cs.outline.withValues(alpha: 0.12), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 16,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Product visual color block or Image
            Expanded(
              child: Container(
                width: double.infinity,
                color: p.color.withValues(alpha: 0.15),
                child: Center(
                  child: Icon(
                    Icons.shopping_bag_outlined,
                    size: 80,
                    color: p.color,
                  ),
                ),
              ),
            ),

            // Product Text details
            Padding(
              padding: const EdgeInsets.all(20.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    p.name,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: isLight ? AppColors.navy : Colors.white,
                      fontFamily: 'Cairo',
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    p.description,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: AppColors.greyText,
                      fontFamily: 'Cairo',
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '${p.price.toStringAsFixed(2)} د.أ',
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: AppColors.teal,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: AppColors.orange.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Row(
                          children: [
                            Icon(Icons.star_rounded, color: AppColors.orange, size: 16),
                            SizedBox(width: 4),
                            Text(
                              '4.8',
                              style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.orange, fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRoundActionButton({required IconData icon, required Color color, required VoidCallback onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 60,
        height: 60,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.white,
          border: Border.all(color: color.withValues(alpha: 0.15), width: 1.5),
          boxShadow: [
            BoxShadow(
              color: color.withValues(alpha: 0.1),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Icon(icon, color: color, size: 28),
      ),
    );
  }

  Widget _buildLuckyWheelInterface(Size size, ThemeData theme, ColorScheme cs) {
    return Column(
      key: const ValueKey(2),
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Icon(Icons.stars_rounded, color: AppColors.orange, size: 64),
        const SizedBox(height: 12),
        const Text(
          'أكملت التحدي بنجاح! 🏆',
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: AppColors.navy, fontFamily: 'Cairo'),
        ),
        const SizedBox(height: 6),
        const Text(
          'لف عجلة الحظ الآن واقتنص جائزتك اليومية الحصرية!',
          textAlign: TextAlign.center,
          style: TextStyle(color: AppColors.greyText, fontSize: 13, fontFamily: 'Cairo'),
        ),
        const SizedBox(height: 30),

        // Custom Lucky Wheel Stack
        Expanded(
          child: Center(
            child: Stack(
              alignment: Alignment.center,
              children: [
                // Animated spinning wheel canvas
                if (_wheelSpinning)
                  AnimatedBuilder(
                    animation: _wheelAnimation,
                    builder: (context, child) => Transform.rotate(
                      angle: _wheelAnimation.value,
                      child: SizedBox(
                        width: size.width * 0.76,
                        height: size.width * 0.76,
                        child: CustomPaint(
                          painter: _WheelPainter(
                            rewards: _rewards,
                            colors: _rewardColors,
                          ),
                        ),
                      ),
                    ),
                  )
                else
                  SizedBox(
                    width: size.width * 0.76,
                    height: size.width * 0.76,
                    child: CustomPaint(
                      painter: _WheelPainter(
                        rewards: _rewards,
                        colors: _rewardColors,
                      ),
                    ),
                  ),

                // Center Pin indicator
                Container(
                  width: 32,
                  height: 32,
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(color: Colors.black26, blurRadius: 8),
                    ],
                  ),
                  child: const Center(
                    child: Icon(Icons.radio_button_checked_rounded, color: AppColors.teal, size: 18),
                  ),
                ),

                // Top Pin marker pointing to winning segment
                Positioned(
                  top: 0,
                  child: CustomPaint(
                    size: const Size(20, 24),
                    painter: _MarkerPainter(),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 30),

        // Spin Button
        SizedBox(
          width: size.width * 0.6,
          height: 52,
          child: FilledButton(
            onPressed: _wheelSpinning ? null : _spinWheel,
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.teal,
              disabledBackgroundColor: AppColors.teal.withValues(alpha: 0.5),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              elevation: 4,
            ),
            child: Text(
              _wheelSpinning ? 'جاري الدوران...' : 'لِف العجلة 🎡',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, fontFamily: 'Cairo', color: Colors.white),
            ),
          ),
        ),
        const SizedBox(height: 20),
      ],
    );
  }
}

class _WheelPainter extends CustomPainter {
  final List<String> rewards;
  final List<Color> colors;

  _WheelPainter({required this.rewards, required this.colors});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = min(size.width / 2, size.height / 2);
    final paint = Paint()..style = PaintingStyle.fill;
    final sweepAngle = (2 * pi) / rewards.length;

    for (int i = 0; i < rewards.length; i++) {
      paint.color = colors[i % colors.length];
      final startAngle = (i * sweepAngle) - (pi / 2); // Start pointing up

      // Draw segment slice
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        startAngle,
        sweepAngle,
        true,
        paint,
      );

      // Render text on segment
      canvas.save();
      canvas.translate(center.dx, center.dy);
      canvas.rotate(startAngle + (sweepAngle / 2));

      final textSpan = TextSpan(
        text: rewards[i].split(' ')[0], // Only first part of rewards text for size constraints
        style: const TextStyle(
          color: Colors.white,
          fontSize: 11,
          fontWeight: FontWeight.w800,
          fontFamily: 'Cairo',
        ),
      );

      final textPainter = TextPainter(
        text: textSpan,
        textDirection: TextDirection.rtl,
        textAlign: TextAlign.center,
      );
      textPainter.layout();
      textPainter.paint(
        canvas,
        Offset(radius * 0.45, -textPainter.height / 2),
      );

      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _WheelPainter oldDelegate) => false;
}

class _MarkerPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AppColors.orange
      ..style = PaintingStyle.fill;

    final path = Path();
    path.moveTo(0, 0);
    path.lineTo(size.width, 0);
    path.lineTo(size.width / 2, size.height);
    path.close();

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
