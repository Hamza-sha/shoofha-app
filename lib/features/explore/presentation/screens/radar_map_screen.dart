import 'dart:math';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:shoofha/core/theme/app_colors.dart';

class RadarMapScreen extends StatefulWidget {
  const RadarMapScreen({super.key});

  @override
  State<RadarMapScreen> createState() => _RadarMapScreenState();
}

class _RadarMapScreenState extends State<RadarMapScreen> with TickerProviderStateMixin {
  late AnimationController _sweepController;
  late AnimationController _sonarController;
  late Animation<double> _sweepAngle;
  late Animation<double> _sonarPulse;
  
  // Custom mock stores with added DNA Matching scores (linked to the style system)
  final List<Map<String, dynamic>> _radarPoints = [
    {
      'storeId': 'coffee-mood',
      'name': 'Coffee Mood',
      'category': 'كافيه',
      'dx': -0.25,
      'dy': 0.18,
      'color': AppColors.teal,
      'reelsCount': 3,
      'matchScore': 98,
    },
    {
      'storeId': 'fit-zone',
      'name': 'Fit Zone Gym',
      'category': 'نادي رياضي',
      'dx': 0.32,
      'dy': -0.22,
      'color': AppColors.orange,
      'reelsCount': 1,
      'matchScore': 85,
    },
    {
      'storeId': 'pizza-house',
      'name': 'Pizza House',
      'category': 'مطعم بيتزا',
      'dx': -0.15,
      'dy': -0.4,
      'color': AppColors.purple,
      'reelsCount': 5,
      'matchScore': 92,
    },
    {
      'storeId': 'geo-gift-box',
      'name': 'هدية من أحمد 🎁',
      'category': 'هدية جغرافية',
      'dx': 0.18,
      'dy': 0.32,
      'color': Colors.redAccent,
      'type': 'gift',
      'matchScore': 100,
    },
  ];

  @override
  void initState() {
    super.initState();
    // 360-degree radar sweep animation
    _sweepController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 4),
    )..repeat();
    
    _sweepAngle = Tween<double>(begin: 0.0, end: 2 * pi).animate(
      CurvedAnimation(parent: _sweepController, curve: Curves.linear),
    );

    // Sonar concentric pulsing animation
    _sonarController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat();

    _sonarPulse = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _sonarController, curve: Curves.easeOut),
    );
  }

  @override
  void dispose() {
    _sweepController.dispose();
    _sonarController.dispose();
    super.dispose();
  }

  void _openStoreReelPreview(Map<String, dynamic> storePoint) {
    if (storePoint['type'] == 'gift') {
      _openGeoGiftSheet(storePoint);
      return;
    }
    HapticFeedback.heavyImpact();
    final h = MediaQuery.sizeOf(context).height;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
        child: Container(
          height: h * 0.55,
          decoration: BoxDecoration(
            color: const Color(0xFF0F1121).withValues(alpha: 0.95),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            border: Border.all(color: Colors.white12),
          ),
          padding: const EdgeInsets.all(22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Handle bar
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 20),

              // Store Info Header
              Row(
                children: [
                  CircleAvatar(
                    radius: 24,
                    backgroundColor: (storePoint['color'] as Color).withValues(alpha: 0.12),
                    child: Icon(Icons.store_rounded, color: storePoint['color'] as Color, size: 24),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              storePoint['name'] as String,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                fontFamily: 'Cairo',
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: AppColors.teal.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                '%${storePoint['matchScore']} DNA',
                                style: const TextStyle(color: AppColors.teal, fontSize: 8.5, fontWeight: FontWeight.bold),
                              ),
                            ),
                          ],
                        ),
                        Text(
                          storePoint['category'] as String,
                          style: const TextStyle(
                            color: Colors.white54,
                            fontSize: 12,
                            fontFamily: 'Cairo',
                          ),
                        ),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: () {
                      Navigator.pop(ctx); 
                      context.push('/store/${storePoint['storeId']}'); 
                    },
                    child: const Text(
                      'زيارة المتجر',
                      style: TextStyle(color: AppColors.teal, fontWeight: FontWeight.bold, fontFamily: 'Cairo', fontSize: 13),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // Reel video card preview
              const Text(
                'أحدث ريلز رواجاً بالمنطقة:',
                style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w700, fontSize: 13, fontFamily: 'Cairo'),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: Container(
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.04),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.white12),
                  ),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Positioned.fill(
                        child: Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(16),
                            gradient: LinearGradient(
                              colors: [
                                Colors.transparent,
                                Colors.black.withValues(alpha: 0.8),
                              ],
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                            ),
                          ),
                        ),
                      ),

                      // Store tag overlay
                      Positioned(
                        bottom: 12,
                        right: 12,
                        left: 12,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'وصل حديثاً! أحدث صيحات الموضة 🧥',
                              style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700, fontFamily: 'Cairo'),
                            ),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                const Icon(Icons.shopping_bag_outlined, color: AppColors.teal, size: 13),
                                const SizedBox(width: 4),
                                Text(
                                  'شاهد المنتجات واشترِ الآن',
                                  style: TextStyle(color: AppColors.teal.withValues(alpha: 0.9), fontSize: 10, fontFamily: 'Cairo'),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),

                      // Play icon
                      IconButton(
                        icon: const Icon(Icons.play_circle_fill_rounded, color: AppColors.teal, size: 50),
                        onPressed: () {
                          Navigator.pop(ctx); 
                          context.push('/store/${storePoint['storeId']}/reels?i=0'); 
                        },
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }

  void _openGeoGiftSheet(Map<String, dynamic> giftPoint) {
    HapticFeedback.heavyImpact();
    final h = MediaQuery.sizeOf(context).height;
    bool showQR = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
        child: StatefulBuilder(
          builder: (context, setSheetState) {
            return Container(
              height: h * 0.58,
              decoration: BoxDecoration(
                color: const Color(0xFF0F1121).withValues(alpha: 0.95),
                borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
                border: Border.all(color: Colors.white12),
              ),
              padding: const EdgeInsets.all(22),
              child: Column(
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.white24,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  const Icon(Icons.redeem_rounded, color: Colors.redAccent, size: 48),
                  const SizedBox(height: 14),
                  const Text(
                    'لقد عثرت على هدية جغرافية! 🎉🎁',
                    style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16, fontFamily: 'Cairo'),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'هذه الهدية متاحة لك لكونك متواجداً بالقرب من هذا الموقع.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white54, fontSize: 11, fontFamily: 'Cairo'),
                  ),
                  const SizedBox(height: 20),

                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.03),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: Colors.white12),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AppColors.teal.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(Icons.local_cafe_rounded, color: AppColors.teal),
                        ),
                        const SizedBox(width: 14),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'كوب إسبريسو ماكياتو بارد مجاني ☕',
                                style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12.5, fontFamily: 'Cairo'),
                              ),
                              SizedBox(height: 4),
                              Text(
                                'متجر شريك: كافيه Coffee Mood',
                                style: TextStyle(color: Colors.white54, fontSize: 10.5, fontFamily: 'Cairo'),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),

                  if (!showQR) ...[
                    SizedBox(
                      width: double.infinity,
                      height: 46,
                      child: ElevatedButton(
                        onPressed: () {
                          HapticFeedback.mediumImpact();
                          setSheetState(() {
                            showQR = true;
                          });
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.redAccent,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        child: const Text(
                          'فتح وتوليد رمز الاستلام (QR Code) 🔑',
                          style: TextStyle(fontWeight: FontWeight.bold, fontFamily: 'Cairo', fontSize: 12),
                        ),
                      ),
                    ),
                  ] else ...[
                    Container(
                      width: 90,
                      height: 90,
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: GridView.builder(
                        physics: const NeverScrollableScrollPhysics(),
                        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 6,
                          mainAxisSpacing: 2,
                          crossAxisSpacing: 2,
                        ),
                        itemCount: 36,
                        itemBuilder: (context, index) {
                          final isDarkBlock = (index % 3 == 0 || index % 5 == 1 || index < 6 || index % 6 == 0);
                          return Container(
                            decoration: BoxDecoration(
                              color: isDarkBlock ? Colors.black : Colors.white,
                              borderRadius: BorderRadius.circular(1.5),
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'اعرض رمز الـ QR هذا للبائع لاستلام قهوتك المجانية!',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.greenAccent, fontSize: 10.5, fontWeight: FontWeight.bold, fontFamily: 'Cairo'),
                    ),
                  ],
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    return Scaffold(
      backgroundColor: const Color(0xFF070A17),
      appBar: AppBar(
        title: const Text(
          'رادار المتاجر القريبة 2.0',
          style: TextStyle(fontWeight: FontWeight.bold, fontFamily: 'Cairo', fontSize: 15, color: Colors.white),
        ),
        centerTitle: true,
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white, size: 18),
          onPressed: () => Navigator.maybePop(context),
        ),
      ),
      body: Stack(
        children: [
          // Concentric circular radar waves & sweep beam
          Positioned.fill(
            child: AnimatedBuilder(
              animation: Listenable.merge([_sweepAngle, _sonarPulse]),
              builder: (context, child) => CustomPaint(
                painter: _RadarBackgroundPainter(
                  sweepAngle: _sweepAngle.value,
                  sonarPulse: _sonarPulse.value,
                ),
              ),
            ),
          ),

          // Interative Store bubbles with DNA matching badges
          ..._radarPoints.map((point) {
            final left = (size.width / 2) + (point['dx'] as double) * (size.width * 0.42) - 28;
            final top = (size.height / 2) + (point['dy'] as double) * (size.height * 0.32) - 28;

            return Positioned(
              left: left,
              top: top,
              child: GestureDetector(
                onTap: () => _openStoreReelPreview(point),
                child: Column(
                  children: [
                    Stack(
                      clipBehavior: Clip.none,
                      children: [
                        // Glassmorphic Outer pulsing bubble ring
                        Container(
                          width: 54,
                          height: 54,
                          padding: const EdgeInsets.all(3),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: SweepGradient(
                              colors: point['type'] == 'gift'
                                  ? [Colors.redAccent, Colors.orangeAccent, Colors.redAccent]
                                  : [AppColors.teal, AppColors.purple, AppColors.orange, AppColors.teal],
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: (point['color'] as Color).withValues(alpha: 0.3),
                                blurRadius: 12,
                                spreadRadius: 1,
                              ),
                            ],
                          ),
                          child: Container(
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              color: Color(0xFF0F1121),
                            ),
                            padding: const EdgeInsets.all(2),
                            child: CircleAvatar(
                              backgroundColor: (point['color'] as Color).withValues(alpha: 0.08),
                              child: Icon(
                                point['type'] == 'gift' ? Icons.redeem_rounded : Icons.storefront_rounded,
                                color: point['color'] as Color,
                                size: 20,
                              ),
                            ),
                          ),
                        ),

                        // DNA Match Score Badge on top-right
                        Positioned(
                          top: -4,
                          right: -4,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                            decoration: BoxDecoration(
                              color: AppColors.teal,
                              borderRadius: BorderRadius.circular(6),
                              boxShadow: const [
                                BoxShadow(color: Colors.black45, blurRadius: 4),
                              ],
                            ),
                            child: Text(
                              point['type'] == 'gift' ? 'هديّة' : '%${point['matchScore']}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 8,
                                fontFamily: 'Cairo',
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    // Store Name Tag
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: const Color(0xFF131729).withValues(alpha: 0.8),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.white10),
                      ),
                      child: Text(
                        point['name'] as String,
                        style: const TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                          color: Colors.white70,
                          fontFamily: 'Cairo',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),

          // Center User Location Avatar
          Positioned(
            left: (size.width / 2) - 18,
            top: (size.height / 2) - 18,
            child: Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.teal,
                border: Border.all(color: Colors.white, width: 2.2),
                boxShadow: const [
                  BoxShadow(color: Colors.tealAccent, blurRadius: 8),
                ],
              ),
              child: const Icon(Icons.my_location_rounded, color: Colors.white, size: 16),
            ),
          ),
          
          // Instructions floating panel
          Positioned(
            bottom: 24,
            left: 20,
            right: 20,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  decoration: BoxDecoration(
                    color: const Color(0xFF101426).withValues(alpha: 0.8),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: Colors.white10),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.wifi_tethering_rounded, color: AppColors.teal, size: 22),
                      SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'اضغط على فقاعات المتاجر القريبة لمشاهدة ريلز المنتجات المعروضة والتسوق المباشر المتوافق مع بصمتك (Style DNA).',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            color: Colors.white70,
                            fontFamily: 'Cairo',
                            height: 1.4,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// Optimized CustomPainter for Aurora sweeps and concentric Sonar waves
class _RadarBackgroundPainter extends CustomPainter {
  final double sweepAngle;
  final double sonarPulse;

  _RadarBackgroundPainter({required this.sweepAngle, required this.sonarPulse});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final maxRadius = min(size.width, size.height) * 0.44;

    // Outer boundary outline
    final linePaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.05)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    // Draw concentric waves
    for (int i = 1; i <= 4; i++) {
      canvas.drawCircle(center, maxRadius * (i / 4), linePaint);
    }

    // Draw axes
    canvas.drawLine(Offset(center.dx - maxRadius, center.dy), Offset(center.dx + maxRadius, center.dy), linePaint);
    canvas.drawLine(Offset(center.dx, center.dy - maxRadius), Offset(center.dx, center.dy + maxRadius), linePaint);

    // Draw Sonar Pulse Wave
    final pulsePaint = Paint()
      ..color = AppColors.teal.withValues(alpha: 0.12 * (1.0 - sonarPulse))
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;
    canvas.drawCircle(center, maxRadius * sonarPulse, pulsePaint);

    // Draw rotating sweep beam sector
    final sweepPaint = Paint()
      ..shader = SweepGradient(
        center: Alignment.center,
        startAngle: 0.0,
        endAngle: 2 * pi,
        colors: [
          AppColors.teal.withValues(alpha: 0.15),
          Colors.transparent,
        ],
        stops: const [0.15, 1.0],
        transform: GradientRotation(sweepAngle),
      ).createShader(Rect.fromCircle(center: center, radius: maxRadius))
      ..style = PaintingStyle.fill;

    canvas.drawCircle(center, maxRadius, sweepPaint);
  }

  @override
  bool shouldRepaint(covariant _RadarBackgroundPainter oldDelegate) =>
      oldDelegate.sweepAngle != sweepAngle || oldDelegate.sonarPulse != sonarPulse;
}
