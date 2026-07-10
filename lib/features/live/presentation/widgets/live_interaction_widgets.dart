import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shoofha/core/theme/app_colors.dart';
import 'package:go_router/go_router.dart';

class LiveFlashCouponWidget extends StatefulWidget {
  final VoidCallback onClaimed;
  final int discountPercentage;
  final int durationSeconds;

  const LiveFlashCouponWidget({
    super.key,
    required this.onClaimed,
    this.discountPercentage = 20,
    this.durationSeconds = 60,
  });

  @override
  State<LiveFlashCouponWidget> createState() => _LiveFlashCouponWidgetState();
}

class _LiveFlashCouponWidgetState extends State<LiveFlashCouponWidget> with TickerProviderStateMixin {
  late int _timeLeft;
  Timer? _timer;
  bool _claimed = false;
  late AnimationController _glowController;

  @override
  void initState() {
    super.initState();
    _timeLeft = widget.durationSeconds;
    _startTimer();
    
    _glowController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 1),
    )..repeat(reverse: true);
  }

  void _startTimer() {
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (_timeLeft > 0) {
        setState(() {
          _timeLeft--;
        });
      } else {
        _timer?.cancel();
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _glowController.dispose();
    super.dispose();
  }

  void _claim() {
    if (_claimed || _timeLeft <= 0) return;
    HapticFeedback.mediumImpact();
    setState(() {
      _claimed = true;
    });
    _timer?.cancel();
    widget.onClaimed();
  }

  @override
  Widget build(BuildContext context) {
    if (_timeLeft <= 0 && !_claimed) return const SizedBox.shrink();

    return AnimatedBuilder(
      animation: _glowController,
      builder: (context, child) => Container(
        margin: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color(0xFF0F1221).withValues(alpha: 0.9),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: _claimed 
                ? AppColors.teal 
                : AppColors.orange.withValues(alpha: 0.3 + (_glowController.value * 0.7)),
            width: 2,
          ),
          boxShadow: [
            BoxShadow(
              color: _claimed 
                  ? AppColors.teal.withValues(alpha: 0.2) 
                  : AppColors.orange.withValues(alpha: 0.1 + (_glowController.value * 0.2)),
              blurRadius: 12,
              spreadRadius: 2,
            ),
          ],
        ),
        child: Row(
          children: [
            // Left: Icon & Discount
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: _claimed 
                    ? AppColors.teal.withValues(alpha: 0.15) 
                    : AppColors.orange.withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: Icon(
                _claimed ? Icons.check_circle_rounded : Icons.flash_on_rounded,
                color: _claimed ? AppColors.teal : AppColors.orange,
                size: 28,
              ),
            ),
            const SizedBox(width: 14),

            // Middle: Text details
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _claimed ? 'تم اقتناص الكوبون! 🎉' : 'كوبون فلاش خاطف! ⚡',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      fontFamily: 'Cairo',
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _claimed 
                        ? 'كود الخصم جاهز للاستخدام بالسلة' 
                        : 'خصم بقيمة ${widget.discountPercentage}% ينتهي قريباً!',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.6),
                      fontSize: 12,
                      fontFamily: 'Cairo',
                    ),
                  ),
                ],
              ),
            ),

            // Right: Countdown or Claim button
            if (!_claimed)
              GestureDetector(
                onTap: _claim,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  decoration: BoxDecoration(
                    color: AppColors.orange,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      Text(
                        'اقتنص ($_timeLeftث)',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          fontFamily: 'Cairo',
                        ),
                      ),
                    ],
                  ),
                ),
              )
            else
              const Icon(Icons.check_circle, color: AppColors.teal, size: 28),
          ],
        ),
      ),
    );
  }
}

// =========================================================================

class LiveAuctionWidget extends StatefulWidget {
  final double initialPrice;
  final Function(double) onBidPlaced;
  final int durationSeconds;

  const LiveAuctionWidget({
    super.key,
    required this.initialPrice,
    required this.onBidPlaced,
    this.durationSeconds = 120,
  });

  @override
  State<LiveAuctionWidget> createState() => _LiveAuctionWidgetState();
}

class _LiveAuctionWidgetState extends State<LiveAuctionWidget> {
  late double _currentPrice;
  late int _timeLeft;
  Timer? _timer;
  String _highestBidder = 'لا يوجد مزايدات';
  bool _ended = false;
  bool _wonByMe = false;

  @override
  void initState() {
    super.initState();
    _currentPrice = widget.initialPrice;
    _timeLeft = widget.durationSeconds;
    _startTimer();
  }

  void _startTimer() {
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (_timeLeft > 0) {
        setState(() {
          _timeLeft--;
        });
      } else {
        _timer?.cancel();
        setState(() {
          _ended = true;
          // For demo purposes, if user placed at least one bid, they win!
          _wonByMe = _highestBidder == 'أنت (مشتري)';
        });
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _placeBid(double amount) {
    if (_ended) return;
    HapticFeedback.heavyImpact();
    setState(() {
      _currentPrice += amount;
      _highestBidder = 'أنت (مشتري)';
    });
    widget.onBidPlaced(_currentPrice);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF0F1221).withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.purple.withValues(alpha: 0.4), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: AppColors.purple.withValues(alpha: 0.15),
            blurRadius: 10,
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Top Row: Title & Timer
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  const Icon(Icons.gavel_rounded, color: AppColors.purple, size: 20),
                  const SizedBox(width: 8),
                  Text(
                    _ended ? 'انتهى المزاد 📢' : 'مزاد خاطف مباشر! 🔨',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      fontFamily: 'Cairo',
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: _ended ? Colors.grey.withValues(alpha: 0.2) : Colors.red.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  _ended ? 'مغلق' : '$_timeLeft ثانية',
                  style: TextStyle(
                    color: _ended ? Colors.grey : Colors.redAccent,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const Divider(color: Colors.white12, height: 20),

          // Price & Leader Section
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'السعر الحالي:',
                    style: TextStyle(color: Colors.white54, fontSize: 11, fontFamily: 'Cairo'),
                  ),
                  Text(
                    '${_currentPrice.toStringAsFixed(2)} د.أ',
                    style: const TextStyle(
                      color: AppColors.teal,
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ],
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  const Text(
                    'المزايد الأعلى:',
                    style: TextStyle(color: Colors.white54, fontSize: 11, fontFamily: 'Cairo'),
                  ),
                  Text(
                    _highestBidder,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      fontFamily: 'Cairo',
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Bottom Actions
          if (!_ended)
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => _placeBid(1.0),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.purple,
                      side: const BorderSide(color: AppColors.purple, width: 1.5),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                    child: const Text('+1 د.أ', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => _placeBid(5.0),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.purple,
                      side: const BorderSide(color: AppColors.purple, width: 1.5),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                    child: const Text('+5 د.أ', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                  ),
                ),
              ],
            )
          else if (_wonByMe)
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () {
                  HapticFeedback.mediumImpact();
                  // Go to checkout
                  GoRouter.of(context).push('/checkout');
                },
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.orange,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
                child: const Text(
                  'لقد فزت! اذهب للدفع الفوري 🛍️',
                  style: TextStyle(fontWeight: FontWeight.w800, fontFamily: 'Cairo', fontSize: 13, color: Colors.white),
                ),
              ),
            )
          else
            const SizedBox(
              width: double.infinity,
              child: Text(
                'لقد فاز بالمزاد مزايد آخر. حظاً أوفر في البثوث القادمة!',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white54, fontSize: 12, fontFamily: 'Cairo'),
              ),
            ),
        ],
      ),
    );
  }
}

// =========================================================================

class LiveCouponCatchGameWidget extends StatefulWidget {
  final VoidCallback onGameFinished;
  final Function(int) onVoucherWon;

  const LiveCouponCatchGameWidget({
    super.key,
    required this.onGameFinished,
    required this.onVoucherWon,
  });

  @override
  State<LiveCouponCatchGameWidget> createState() => _LiveCouponCatchGameWidgetState();
}

class _LiveCouponCatchGameWidgetState extends State<LiveCouponCatchGameWidget> {
  int _score = 0;
  int _timeLeft = 15;
  Timer? _gameTimer;
  Timer? _updateTimer;
  final List<_FloatingCoupon> _coupons = [];
  final Random _random = Random();
  bool _ended = false;
  bool _won = false;

  @override
  void initState() {
    super.initState();
    _startGame();
  }

  void _startGame() {
    // Game countdown timer
    _gameTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_timeLeft > 0) {
        setState(() {
          _timeLeft--;
        });
        // Spawn a coupon occasionally
        if (_timeLeft > 1 && _random.nextDouble() < 0.8) {
          _spawnCoupon();
        }
      } else {
        _endGame();
      }
    });

    // Positions updater timer (runs at 60fps / 16ms)
    _updateTimer = Timer.periodic(const Duration(milliseconds: 16), (timer) {
      if (_ended) return;
      setState(() {
        for (final coupon in List.from(_coupons)) {
          coupon.y -= 0.007; // Move upwards
          if (coupon.y < -0.1) {
            _coupons.remove(coupon);
          }
        }
      });
    });

    // Initial spawn
    _spawnCoupon();
    _spawnCoupon();
  }

  void _spawnCoupon() {
    if (_ended) return;
    _coupons.add(
      _FloatingCoupon(
        id: _random.nextInt(100000),
        x: 0.1 + _random.nextDouble() * 0.8, // 10% to 90% width
        y: 1.0, // Start at bottom
        size: 40 + _random.nextDouble() * 20,
        speed: 0.005 + _random.nextDouble() * 0.005,
      ),
    );
  }

  void _onTapCoupon(_FloatingCoupon coupon) {
    if (_ended) return;
    HapticFeedback.lightImpact();
    setState(() {
      _coupons.removeWhere((c) => c.id == coupon.id);
      _score++;
      if (_score >= 5) {
        _won = true;
        _endGame();
      }
    });
  }

  void _endGame() {
    _gameTimer?.cancel();
    _updateTimer?.cancel();
    setState(() {
      _ended = true;
    });

    if (_won) {
      widget.onVoucherWon(50); // Win 50% discount!
    } else {
      widget.onVoucherWon(10); // Compensation 10% cashback!
    }
  }

  @override
  void dispose() {
    _gameTimer?.cancel();
    _updateTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 380,
      width: double.infinity,
      margin: const EdgeInsets.symmetric(horizontal: 20),
      decoration: BoxDecoration(
        color: const Color(0xFF0F1221).withValues(alpha: 0.95),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.purple.withValues(alpha: 0.3), width: 2),
        boxShadow: const [
          BoxShadow(color: Colors.black54, blurRadius: 20, spreadRadius: 5),
        ],
      ),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // Background visual grid
          Positioned.fill(
            child: Opacity(
              opacity: 0.05,
              child: GridPaper(
                color: AppColors.purple,
                divisions: 1,
                subdivisions: 1,
                interval: 40,
              ),
            ),
          ),

          if (!_ended) ...[
            // Game Stats Header
            Positioned(
              top: 16,
              left: 16,
              right: 16,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  // Sizing score indicator
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'كوبونات مقتنصة: $_score / 5',
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13, fontFamily: 'Cairo'),
                      ),
                      const SizedBox(height: 4),
                      Container(
                        width: 120,
                        height: 6,
                        decoration: BoxDecoration(
                          color: Colors.white10,
                          borderRadius: BorderRadius.circular(3),
                        ),
                        child: FractionallySizedBox(
                          alignment: Alignment.centerRight,
                          widthFactor: (_score / 5).clamp(0.0, 1.0),
                          child: Container(
                            decoration: BoxDecoration(
                              color: AppColors.teal,
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),

                  // Timer indicator
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.red.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.redAccent.withValues(alpha: 0.3)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.timer_rounded, color: Colors.redAccent, size: 14),
                        const SizedBox(width: 4),
                        Text(
                          '$_timeLeft ثانية',
                          style: const TextStyle(color: Colors.redAccent, fontWeight: FontWeight.bold, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // Help Label
            const Positioned(
              top: 70,
              left: 0,
              right: 0,
              child: Text(
                'المس الكوبونات الطائرة لاقتناص خصم 50%! ⚡🚀',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white60, fontSize: 10, fontFamily: 'Cairo', fontWeight: FontWeight.bold),
              ),
            ),

            // Game Area (Floating Coupons renderer)
            Positioned.fill(
              top: 90,
              bottom: 20,
              child: ClipRect(
                child: Stack(
                  children: _coupons.map((coupon) {
                    return Positioned(
                      left: (coupon.x * 250).clamp(10.0, 270.0),
                      bottom: (1.0 - coupon.y) * 260,
                      child: GestureDetector(
                        onTap: () => _onTapCoupon(coupon),
                        child: Container(
                          width: coupon.size,
                          height: coupon.size * 0.7,
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [AppColors.orange, AppColors.purple],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(10),
                            boxShadow: [
                              BoxShadow(
                                color: AppColors.orange.withValues(alpha: 0.4),
                                blurRadius: 8,
                                spreadRadius: 1,
                              ),
                            ],
                          ),
                          alignment: Alignment.center,
                          child: const Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.card_giftcard_rounded, color: Colors.white, size: 14),
                              Text(
                                'خصم 50%',
                                style: TextStyle(color: Colors.white, fontSize: 8, fontWeight: FontWeight.bold, fontFamily: 'Cairo'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
            ),
          ] else ...[
            // End Game Screen
            Positioned.fill(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    _won ? Icons.emoji_events_rounded : Icons.sentiment_dissatisfied_rounded,
                    color: _won ? Colors.amber : Colors.redAccent,
                    size: 64,
                  ),
                  const SizedBox(height: 14),
                  Text(
                    _won ? 'فوز مذهل! 🎉🏆' : 'انتهى الوقت!',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.w900,
                      fontFamily: 'Cairo',
                    ),
                  ),
                  const SizedBox(height: 8),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: Text(
                      _won 
                          ? 'لقد اقتنصت الكوبونات المطلوبة! تم إرسال كوبون خصم 50% فوري وصالح لمدة 5 دقائق لسلتك!' 
                          : 'حظاً أوفر بالمرة القادمة! تقديراً لمشاركتك حصلت على كاش باك 10% فوري على طلبيتك القادمة! 🎁',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 12,
                        fontFamily: 'Cairo',
                        height: 1.5,
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  FilledButton(
                    onPressed: widget.onGameFinished,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.teal,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                    ),
                    child: const Text(
                      'العودة للبث 📺',
                      style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 13, color: Colors.white),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _FloatingCoupon {
  final int id;
  final double x;
  double y;
  final double size;
  final double speed;

  _FloatingCoupon({
    required this.id,
    required this.x,
    required this.y,
    required this.size,
    required this.speed,
  });
}

// =========================================================================

class LiveReverseAuctionWidget extends StatefulWidget {
  final double initialPrice;
  final double minPrice;
  final int durationSeconds;
  final Function(double) onClaimed;

  const LiveReverseAuctionWidget({
    super.key,
    required this.initialPrice,
    required this.minPrice,
    required this.durationSeconds,
    required this.onClaimed,
  });

  @override
  State<LiveReverseAuctionWidget> createState() => _LiveReverseAuctionWidgetState();
}

class _LiveReverseAuctionWidgetState extends State<LiveReverseAuctionWidget> {
  late double _currentPrice;
  late int _timeLeft;
  Timer? _timer;
  bool _claimed = false;

  @override
  void initState() {
    super.initState();
    _currentPrice = widget.initialPrice;
    _timeLeft = widget.durationSeconds;
    _startAuction();
  }

  void _startAuction() {
    final priceDropPerSecond = (widget.initialPrice - widget.minPrice) / widget.durationSeconds;
    
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_timeLeft > 0 && !_claimed) {
        HapticFeedback.lightImpact();
        setState(() {
          _timeLeft--;
          _currentPrice = (widget.initialPrice - (timer.tick * priceDropPerSecond)).clamp(widget.minPrice, widget.initialPrice);
        });
      } else {
        _timer?.cancel();
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _claim() {
    HapticFeedback.heavyImpact();
    setState(() {
      _claimed = true;
    });
    _timer?.cancel();
    widget.onClaimed(_currentPrice);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF0C0E1E).withValues(alpha: 0.95),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.redAccent.withValues(alpha: 0.4), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: Colors.redAccent.withValues(alpha: 0.15),
            blurRadius: 15,
            spreadRadius: 2,
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              // Blinking warning indicator
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.red.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.redAccent.withValues(alpha: 0.5)),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.trending_down_rounded, color: Colors.redAccent, size: 14),
                    SizedBox(width: 4),
                    Text(
                      'مزاد عكسي: السعر يهبط! 📉⚡',
                      style: TextStyle(color: Colors.redAccent, fontSize: 10, fontWeight: FontWeight.bold, fontFamily: 'Cairo'),
                    ),
                  ],
                ),
              ),

              // Timer
              Text(
                '$_timeLeft ثانية متبقية',
                style: const TextStyle(color: Colors.white70, fontSize: 11, fontFamily: 'Cairo'),
              ),
            ],
          ),
          const SizedBox(height: 16),

          const Text(
            'جاكيت من الجلد الإيطالي الفاخر 🧥',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14, fontFamily: 'Cairo'),
          ),
          const SizedBox(height: 4),
          const Text(
            'متبقي قطعة واحدة فقط بالبث! السعر يتناقص باستمرار.',
            style: TextStyle(color: Colors.white54, fontSize: 10.5, fontFamily: 'Cairo'),
          ),
          const SizedBox(height: 16),

          // Price display
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                _currentPrice.toStringAsFixed(1),
                style: const TextStyle(
                  color: Colors.redAccent,
                  fontWeight: FontWeight.w900,
                  fontSize: 32,
                  letterSpacing: -1,
                ),
              ),
              const SizedBox(width: 6),
              const Text(
                'د.أ',
                style: TextStyle(color: Colors.redAccent, fontWeight: FontWeight.bold, fontSize: 16, fontFamily: 'Cairo'),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Action Button
          if (!_claimed) ...[
            SizedBox(
              width: double.infinity,
              height: 44,
              child: ElevatedButton(
                onPressed: _claim,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.redAccent,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  elevation: 6,
                  shadowColor: Colors.redAccent.withValues(alpha: 0.4),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.shopping_cart_checkout_rounded, size: 16),
                    const SizedBox(width: 6),
                    Text(
                      'اقتنص المزاد الآن بـ ${_currentPrice.toStringAsFixed(1)} د.أ! 🛒🔥',
                      style: const TextStyle(fontWeight: FontWeight.bold, fontFamily: 'Cairo', fontSize: 12),
                    ),
                  ],
                ),
              ),
            ),
          ] else ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(
                color: Colors.green.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.green.withValues(alpha: 0.4)),
              ),
              alignment: Alignment.center,
              child: const Text(
                '🎉 تم الفوز بالمزاد واقتناص القطعة بنجاح! 🎉',
                style: TextStyle(color: Colors.green, fontWeight: FontWeight.bold, fontSize: 12, fontFamily: 'Cairo'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

