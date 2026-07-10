import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shoofha/core/theme/app_colors.dart';
import 'package:shoofha/core/widgets/premium_snackbar.dart';
import 'package:shoofha/features/cart/application/cart_controller.dart';
import 'package:shoofha/features/store/domain/store_models.dart';

class AIFittingMysteryBoxScreen extends ConsumerStatefulWidget {
  const AIFittingMysteryBoxScreen({super.key});

  @override
  ConsumerState<AIFittingMysteryBoxScreen> createState() => _AIFittingMysteryBoxScreenState();
}

class _AIFittingMysteryBoxScreenState extends ConsumerState<AIFittingMysteryBoxScreen> with TickerProviderStateMixin {
  int _selectedBudget = 10; // default 10 JOD
  final List<int> _budgets = [5, 10, 20, 50];

  String _state = 'idle'; // idle, analyzing, packing, unboxing, done
  bool _isSuperWinner = false;
  final List<Map<String, dynamic>> _unboxedItems = [];
  double _totalValue = 0.0;

  late AnimationController _boxController;
  late Animation<double> _boxShake;
  late Animation<double> _boxScale;

  // Confetti particles for winner
  final List<_ConfettiParticle> _particles = [];
  Timer? _particleTimer;

  @override
  void initState() {
    super.initState();
    _boxController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    );

    _boxShake = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 0.0, end: -10.0), weight: 1),
      TweenSequenceItem(tween: Tween(begin: -10.0, end: 10.0), weight: 2),
      TweenSequenceItem(tween: Tween(begin: 10.0, end: -8.0), weight: 2),
      TweenSequenceItem(tween: Tween(begin: -8.0, end: 8.0), weight: 2),
      TweenSequenceItem(tween: Tween(begin: 8.0, end: 0.0), weight: 1),
    ]).animate(CurvedAnimation(
      parent: _boxController,
      curve: const Interval(0.0, 0.7, curve: Curves.easeInOut),
    ));

    _boxScale = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 1.0, end: 1.15), weight: 1),
      TweenSequenceItem(tween: Tween(begin: 1.15, end: 0.9), weight: 1),
      TweenSequenceItem(tween: Tween(begin: 0.9, end: 1.3), weight: 2),
    ]).animate(CurvedAnimation(
      parent: _boxController,
      curve: const Interval(0.6, 1.0, curve: Curves.elasticOut),
    ));
  }

  @override
  void dispose() {
    _boxController.dispose();
    _particleTimer?.cancel();
    super.dispose();
  }

  void _triggerUnboxing() async {
    if (_state != 'idle') return;

    HapticFeedback.heavyImpact();
    setState(() {
      _state = 'analyzing';
    });

    // 1. Analyze profile
    await Future.delayed(const Duration(seconds: 2));
    if (!mounted) return;
    HapticFeedback.mediumImpact();
    setState(() {
      _state = 'packing';
    });

    // 2. Select products and determine winner
    await Future.delayed(const Duration(seconds: 2));
    if (!mounted) return;

    // Gacha logic: 1 in 20 (5%) chance to be a Super Winner!
    final isLucky = Random().nextInt(20) == 0;
    
    _generateItems(isLucky);

    HapticFeedback.mediumImpact();
    setState(() {
      _state = 'unboxing';
      _isSuperWinner = isLucky;
    });

    _boxController.forward(from: 0.0).then((_) {
      if (!mounted) return;
      HapticFeedback.heavyImpact();
      setState(() {
        _state = 'done';
      });

      if (_isSuperWinner) {
        _startConfetti();
      }
    });
  }

  void _generateItems(bool isLucky) {
    _unboxedItems.clear();

    if (isLucky) {
      // Super Winner gets items worth 5x their budget!
      _totalValue = _selectedBudget * 5.0;
      if (_selectedBudget == 5) {
        _unboxedItems.add({
          'id': 'win_5_1',
          'name': 'نظارة شمسية من ماركة عصرية 🕶️',
          'value': 25.0,
          'category': 'إكسسوارات',
        });
      } else if (_selectedBudget == 10) {
        _unboxedItems.add({
          'id': 'win_10_1',
          'name': 'ساعة ذكية Smart Watch Pro ⌚',
          'value': 50.0,
          'category': 'تقنية',
        });
      } else if (_selectedBudget == 20) {
        _unboxedItems.add({
          'id': 'win_20_1',
          'name': 'حذاء جري الترا لوكس 👟',
          'value': 70.0,
          'category': 'أحذية',
        });
        _unboxedItems.add({
          'id': 'win_20_2',
          'name': 'سوار ذكي لتتبع اللياقة 🏃‍♂️',
          'value': 30.0,
          'category': 'رياضة',
        });
      } else {
        _unboxedItems.add({
          'id': 'win_50_1',
          'name': 'معطف شتوي جلدي فاخر 🧥',
          'value': 180.0,
          'category': 'ملابس',
        });
        _unboxedItems.add({
          'id': 'win_50_2',
          'name': 'عطر بريميوم نسائي 100 مل 🧪',
          'value': 70.0,
          'category': 'عطور',
        });
      }
    } else {
      // Normal case: gets exactly or slightly less than their budget to guarantee fair value
      _totalValue = _selectedBudget.toDouble();
      if (_selectedBudget == 5) {
        _unboxedItems.add({
          'id': 'norm_5_1',
          'name': 'جوارب رياضية فاخرة قطنية 🧦',
          'value': 4.5,
          'category': 'ملابس',
        });
      } else if (_selectedBudget == 10) {
        _unboxedItems.add({
          'id': 'norm_10_1',
          'name': 'تي شيرت صيفي قطني مريح 👕',
          'value': 9.9,
          'category': 'ملابس',
        });
      } else if (_selectedBudget == 20) {
        _unboxedItems.add({
          'id': 'norm_20_1',
          'name': 'بنطال رياضي مريح Casual Jogger 👖',
          'value': 19.5,
          'category': 'ملابس',
        });
      } else {
        _unboxedItems.add({
          'id': 'norm_50_1',
          'name': 'حذاء رياضي يومي مريح Sneakers 👟',
          'value': 48.0,
          'category': 'أحذية',
        });
      }
    }
  }

  void _startConfetti() {
    _particleTimer = Timer.periodic(const Duration(milliseconds: 50), (timer) {
      if (!mounted) return;
      setState(() {
        if (_particles.length < 80) {
          _particles.add(
            _ConfettiParticle(
              x: Random().nextDouble() * 320,
              y: -10,
              color: [Colors.amber, Colors.orangeAccent, Colors.pinkAccent, Colors.blueAccent][Random().nextInt(4)],
              size: 5 + Random().nextDouble() * 8,
              speedY: 2 + Random().nextDouble() * 4,
              speedX: -1 + Random().nextDouble() * 2,
            ),
          );
        }

        for (final p in List.from(_particles)) {
          p.y += p.speedY;
          p.x += p.speedX;
          if (p.y > 500) {
            _particles.remove(p);
          }
        }
      });
    });
  }

  void _addItemsToCart() {
    HapticFeedback.mediumImpact();
    for (final item in _unboxedItems) {
      final storeProduct = StoreProduct(
        id: item['id'].toString(),
        storeId: 'mystery_box_partner',
        name: item['name'].toString(),
        description: 'منتج غامض تم تخصيصه بالذكاء الاصطناعي لمظهرك',
        price: item['value'] as double,
        imageUrl: '',
        color: _isSuperWinner ? Colors.amber : AppColors.teal,
      );
      ref.read(cartControllerProvider.notifier).addItem(storeProduct);
    }

    PremiumSnackBar.show(
      context,
      message: _isSuperWinner
          ? 'تم شحن الصندوق الذهبي الفاخر وإضافته لسلتك! 🏆'
          : 'تم إضافة منتجات الصندوق الغامض الذكي إلى سلتك بنجاح!',
      type: SnackBarType.success,
    );
    context.pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF090A15),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: const Text(
          'الصندوق الغامض بالذكاء الاصطناعي',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16, fontFamily: 'Cairo'),
        ),
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white),
          onPressed: () => context.pop(),
        ),
      ),
      body: Stack(
        children: [
          // Background visual grid
          Positioned.fill(
            child: Opacity(
              opacity: 0.05,
              child: GridPaper(
                color: AppColors.purple,
                divisions: 1,
                subdivisions: 1,
                interval: 35,
              ),
            ),
          ),

          // Main Content
          SafeArea(
            child: Column(
              children: [
                const SizedBox(height: 12),

                // State description text
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Text(
                    _getStateText(),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      fontFamily: 'Cairo',
                      height: 1.5,
                    ),
                  ),
                ),

                const Spacer(),

                // The Mystery Box Render Card
                Center(
                  child: AnimatedBuilder(
                    animation: _boxController,
                    builder: (context, child) {
                      final shakeX = _boxShake.value;
                      final scale = _boxScale.value;
                      
                      return Transform.translate(
                        offset: Offset(shakeX, 0),
                        child: Transform.scale(
                          scale: _state == 'unboxing' || _state == 'done' ? scale : 1.0,
                          child: _buildMysteryBoxVisual(),
                        ),
                      );
                    },
                  ),
                ),

                const Spacer(),

                // Unboxed Items display
                if (_state == 'done') ...[
                  Container(
                    margin: const EdgeInsets.symmetric(horizontal: 24),
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.07),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: _isSuperWinner ? Colors.amber.withValues(alpha: 0.3) : Colors.white10,
                      ),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _isSuperWinner ? '🏆 محتويات الصندوق الذهبي العملاق! 🏆' : 'محتويات الصندوق الغامض المخصص لك:',
                          style: TextStyle(
                            color: _isSuperWinner ? Colors.amberAccent : Colors.white70,
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                            fontFamily: 'Cairo',
                          ),
                        ),
                        const SizedBox(height: 12),
                        ..._unboxedItems.map((item) {
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Text(
                                    item['name'] as String,
                                    style: const TextStyle(color: Colors.white, fontSize: 12, fontFamily: 'Cairo'),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                Text(
                                  '${item['value']} د.أ',
                                  style: TextStyle(
                                    color: _isSuperWinner ? Colors.amberAccent : AppColors.teal,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          );
                        }),
                        const Divider(color: Colors.white10, height: 16),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'إجمالي القيمة المستردة:',
                              style: TextStyle(color: Colors.white54, fontSize: 11, fontFamily: 'Cairo'),
                            ),
                            Text(
                              '$_totalValue د.أ',
                              style: TextStyle(
                                color: _isSuperWinner ? Colors.amber : Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                ],

                // Action Controls Bottom panel
                if (_state == 'idle') ...[
                  // Budget selector
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 24),
                    child: Text(
                      'اختر ميزانية الصندوق الغامض الذكي 🔮',
                      style: TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.bold, fontFamily: 'Cairo'),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: _budgets.map((b) {
                      final isSelected = _selectedBudget == b;
                      return GestureDetector(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          setState(() {
                            _selectedBudget = b;
                          });
                        },
                        child: Container(
                          margin: const EdgeInsets.symmetric(horizontal: 6),
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                          decoration: BoxDecoration(
                            gradient: isSelected
                                ? const LinearGradient(colors: [AppColors.purple, AppColors.orange])
                                : null,
                            color: isSelected ? null : Colors.white.withValues(alpha: 0.05),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: isSelected ? Colors.transparent : Colors.white10,
                            ),
                          ),
                          child: Text(
                            '$b د.أ',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 24),

                  // Open button
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: SizedBox(
                      width: double.infinity,
                      height: 50,
                      child: ElevatedButton(
                        onPressed: _triggerUnboxing,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.tealAccent.shade700,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                          elevation: 8,
                          shadowColor: Colors.tealAccent.withValues(alpha: 0.4),
                        ),
                        child: const Text(
                          'شراء وتوليد الصندوق بالذكاء الاصطناعي 🎁🧠',
                          style: TextStyle(fontWeight: FontWeight.bold, fontFamily: 'Cairo', fontSize: 13),
                        ),
                      ),
                    ),
                  ),
                ] else if (_state == 'done') ...[
                  // Claim button
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: SizedBox(
                      width: double.infinity,
                      height: 50,
                      child: ElevatedButton(
                        onPressed: _addItemsToCart,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _isSuperWinner ? Colors.amber : AppColors.teal,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                        ),
                        child: Text(
                          _isSuperWinner ? 'شحن الجائزة الكبرى للسلة 🛒🏆' : 'إضافة المنتجات للسلة وشحن الصندوق 🛍️',
                          style: const TextStyle(fontWeight: FontWeight.bold, fontFamily: 'Cairo', fontSize: 13),
                        ),
                      ),
                    ),
                  ),
                ] else ...[
                  // Loading Indicator
                  const Center(
                    child: CircularProgressIndicator(color: AppColors.teal),
                  ),
                ],

                const SizedBox(height: 28),
              ],
            ),
          ),

          // Confetti painter rendering layer
          if (_isSuperWinner && _state == 'done')
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(
                  painter: _ConfettiPainter(particles: _particles),
                ),
              ),
            ),
        ],
      ),
    );
  }

  String _getStateText() {
    return switch (_state) {
      'idle' => 'الصندوق الغامض الذكي يُنسق لك قطع ملابس وإكسسوارات حقيقية مطابقة لميزانيتك، مع فرصة 5% للفوز بجائزة كبرى قيمتها 5 أضعاف السعر! 🎁🏆',
      'analyzing' => 'جاري تحليل قياسات جسدك والدرجة الترابية لبشرتك... 🧠🎨',
      'packing' => 'جاري انتقاء القطع وتغليف صندوقك الغامض من المتاجر المجاورة... 🎁📦',
      'unboxing' => 'فتح الصندوق السحري الآن! ✨🔮',
      'done' => _isSuperWinner
          ? '🎉 مبروك! لقد فزت بالصندوق الذهبي العملاق الفاخر! 🎉'
          : '🎁 تم تخصيص وتعبئة صندوقك الغامض بنجاح! 🎁',
      _ => '',
    };
  }

  Widget _buildMysteryBoxVisual() {
    if (_state == 'done') {
      return Container(
        width: 160,
        height: 160,
        decoration: BoxDecoration(
          color: _isSuperWinner ? Colors.amber.withValues(alpha: 0.15) : AppColors.teal.withValues(alpha: 0.1),
          shape: BoxShape.circle,
          border: Border.all(
            color: _isSuperWinner ? Colors.amber : AppColors.teal,
            width: 3,
          ),
          boxShadow: [
            BoxShadow(
              color: _isSuperWinner ? Colors.amber.withValues(alpha: 0.3) : AppColors.teal.withValues(alpha: 0.2),
              blurRadius: 20,
              spreadRadius: 5,
            ),
          ],
        ),
        child: Icon(
          _isSuperWinner ? Icons.emoji_events_rounded : Icons.card_giftcard_rounded,
          color: _isSuperWinner ? Colors.amber : AppColors.teal,
          size: 72,
        ),
      );
    }

    // Default or shaking mystery box representation
    return Container(
      width: 180,
      height: 180,
      decoration: BoxDecoration(
        color: const Color(0xFF14172C),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: _state == 'analyzing'
              ? AppColors.teal.withValues(alpha: 0.6)
              : (_state == 'packing' ? AppColors.orange.withValues(alpha: 0.6) : AppColors.purple.withValues(alpha: 0.4)),
          width: 2,
        ),
        boxShadow: [
          BoxShadow(
            color: _state == 'analyzing'
                ? AppColors.teal.withValues(alpha: 0.25)
                : (_state == 'packing' ? AppColors.orange.withValues(alpha: 0.25) : AppColors.purple.withValues(alpha: 0.15)),
            blurRadius: 15,
            spreadRadius: 2,
          ),
        ],
      ),
      alignment: Alignment.center,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            _state == 'analyzing'
                ? Icons.psychology_rounded
                : (_state == 'packing' ? Icons.inventory_2_rounded : Icons.help_outline_rounded),
            color: _state == 'analyzing'
                ? AppColors.teal
                : (_state == 'packing' ? AppColors.orange : Colors.purpleAccent),
            size: 64,
          ),
          const SizedBox(height: 12),
          Text(
            _state == 'analyzing' ? 'تحليل... 🧠' : (_state == 'packing' ? 'تعبئة... 📦' : '؟ ؟ ؟'),
            style: TextStyle(
              color: _state == 'analyzing'
                  ? AppColors.teal
                  : (_state == 'packing' ? AppColors.orange : Colors.purpleAccent),
              fontSize: 14,
              fontWeight: FontWeight.bold,
              fontFamily: 'Cairo',
            ),
          ),
        ],
      ),
    );
  }
}

class _ConfettiParticle {
  double x;
  double y;
  final Color color;
  final double size;
  final double speedY;
  final double speedX;

  _ConfettiParticle({
    required this.x,
    required this.y,
    required this.color,
    required this.size,
    required this.speedY,
    required this.speedX,
  });
}

class _ConfettiPainter extends CustomPainter {
  final List<_ConfettiParticle> particles;

  _ConfettiPainter({required this.particles});

  @override
  void paint(Canvas canvas, Size size) {
    for (final p in particles) {
      final paint = Paint()..color = p.color;
      canvas.drawRect(
        Rect.fromCenter(center: Offset(p.x, p.y), width: p.size, height: p.size),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}
