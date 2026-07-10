import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shoofha/core/api/live_api.dart';
import 'package:shoofha/core/theme/app_colors.dart';
import 'package:shoofha/core/widgets/premium_snackbar.dart';

class MerchantLiveBroadcastScreen extends StatefulWidget {
  final String streamId;
  final Map<String, dynamic>? initialData;

  const MerchantLiveBroadcastScreen({
    super.key,
    required this.streamId,
    this.initialData,
  });

  @override
  State<MerchantLiveBroadcastScreen> createState() =>
      _MerchantLiveBroadcastScreenState();
}

class _MerchantLiveBroadcastScreenState extends State<MerchantLiveBroadcastScreen> {
  bool _ending = false;
  int _viewerCount = 28;
  Timer? _viewerTimer;
  Timer? _commentsTimer;

  final List<Map<String, String>> _comments = [];
  final List<String> _simulatedUsernames = [
    'سارة أحمد', 'محمد علي', 'ريما خالد', 'يوسف عمر', 'أميرة حسن', 'أحمد محمود'
  ];
  final List<String> _simulatedTexts = [
    'ما شاء الله منتجات روعة! 😍',
    'بكم سعر المنتج الأول؟',
    'التوصيل متوفر لعمان؟ 🚗',
    'هل العرض المباشر مستمر لبعد البث؟',
    'تمت الإضافة للسلة! ✅',
    'يسعد مساكم، البث واصل وواضح جداً',
  ];

  int _commentIndex = 0;

  @override
  void initState() {
    super.initState();
    _startSimulations();
  }

  void _startSimulations() {
    // Add initial welcome comments
    _comments.add({'user': 'النظام', 'text': 'بدأ البث المباشر بنجاح! شارك البث مع زبائنك 📢'});
    
    // Simulate viewer count fluctuating
    _viewerTimer = Timer.periodic(const Duration(seconds: 4), (timer) {
      if (!mounted) return;
      setState(() {
        _viewerCount = (_viewerCount + (timer.tick % 2 == 0 ? 3 : -2)).clamp(10, 150);
      });
    });

    // Simulate incoming comments
    _commentsTimer = Timer.periodic(const Duration(seconds: 3), (timer) {
      if (!mounted) return;
      final username = _simulatedUsernames[timer.tick % _simulatedUsernames.length];
      final text = _simulatedTexts[_commentIndex % _simulatedTexts.length];
      
      setState(() {
        _comments.add({'user': username, 'text': text});
        _commentIndex++;
        // Keep comments list small to avoid performance lags
        if (_comments.length > 30) {
          _comments.removeAt(1); // Keep the system welcome message
        }
      });
    });
  }

  @override
  void dispose() {
    _viewerTimer?.cancel();
    _commentsTimer?.cancel();
    super.dispose();
  }

  Future<void> _endLive() async {
    setState(() => _ending = true);
    try {
      await LiveApi.endLiveStream(widget.streamId);
      if (!mounted) return;
      HapticFeedback.heavyImpact();
      PremiumSnackBar.show(
        context,
        message: 'تم إنهاء البث المباشر بنجاح وإلغاء صفقات البث الحصرية.',
        type: SnackBarType.success,
      );
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _ending = false);
      PremiumSnackBar.show(
        context,
        message: 'فشل إنهاء البث المباشر: ${e.toString()}',
        type: SnackBarType.error,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final h = MediaQuery.sizeOf(context).height;
    final products = widget.initialData?['products'] as List<dynamic>? ?? [];

    return PopScope(
      canPop: false, // Force user to use "End Live" button to clean up status
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          children: [
            // 1. Camera Simulation Layer (Darker gradient + active camera simulation view)
            Positioned.fill(
              child: Image.network(
                'https://images.unsplash.com/photo-1441986300917-64674bd600d8?q=80&w=600',
                fit: BoxFit.cover,
                errorBuilder: (c, e, s) => Container(color: const Color(0xFF1E1E2C)),
              ),
            ),
            Positioned.fill(
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 4, sigmaY: 4),
                child: Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.black.withValues(alpha: 0.6),
                        Colors.black.withValues(alpha: 0.2),
                        Colors.black.withValues(alpha: 0.7),
                      ],
                    ),
                  ),
                ),
              ),
            ),

            // Pulsing Red Camera Ring Indicator in Center
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.redAccent.withValues(alpha: 0.8), width: 3),
                    ),
                    child: const Icon(
                      Icons.videocam_rounded,
                      color: Colors.redAccent,
                      size: 36,
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'الكاميرا نشطة (بث مباشر)',
                    style: TextStyle(
                      color: Colors.white70,
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                      fontFamily: 'Cairo',
                    ),
                  ),
                ],
              ),
            ),

            // 2. Top Bar Details (LIVE badge, view count, end button)
            Positioned(
              top: MediaQuery.of(context).padding.top + 16,
              left: 16,
              right: 16,
              child: Row(
                children: [
                  // LIVE tag
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.redAccent,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.fiber_manual_record, color: Colors.white, size: 10),
                        SizedBox(width: 4),
                        Text(
                          'مباشر',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w900,
                            fontFamily: 'Cairo',
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),

                  // View count
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.5),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.remove_red_eye_rounded, color: Colors.white, size: 12),
                        const SizedBox(width: 4),
                        Text(
                          '$_viewerCount',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Spacer(),

                  // End Live Button
                  GestureDetector(
                    onTap: _ending ? null : _endLive,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      decoration: BoxDecoration(
                        color: Colors.redAccent,
                        borderRadius: BorderRadius.circular(12),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.redAccent.withValues(alpha: 0.3),
                            blurRadius: 8,
                          ),
                        ],
                      ),
                      child: _ending
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : const Text(
                              'إنهاء البث',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                fontFamily: 'Cairo',
                              ),
                            ),
                    ),
                  ),
                ],
              ),
            ),

            // 3. Comments Overlay Layer (Floating bottom-left)
            Positioned(
              left: 16,
              right: 80, // Leave space for side tools
              bottom: MediaQuery.of(context).padding.bottom + 16,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Title of Stream
                  Text(
                    widget.initialData?['title']?.toString() ?? 'بث مباشر تفاعلي',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      fontFamily: 'Cairo',
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 10),

                  // Comments container
                  SizedBox(
                    height: h * 0.25,
                    child: ShaderMask(
                      shaderCallback: (rect) {
                        return const LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Colors.transparent, Colors.black],
                        ).createShader(rect);
                      },
                      blendMode: BlendMode.dstIn,
                      child: ListView.builder(
                        reverse: true,
                        itemCount: _comments.length,
                        itemBuilder: (context, index) {
                          final c = _comments[_comments.length - 1 - index];
                          final isSystem = c['user'] == 'النظام';
                          
                          return Container(
                            margin: const EdgeInsets.only(bottom: 6),
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: isSystem
                                  ? AppColors.teal.withValues(alpha: 0.25)
                                  : Colors.black.withValues(alpha: 0.35),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: RichText(
                              text: TextSpan(
                                children: [
                                  TextSpan(
                                    text: '${c['user']}: ',
                                    style: TextStyle(
                                      color: isSystem ? AppColors.teal : Colors.orangeAccent,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 12,
                                      fontFamily: 'Cairo',
                                    ),
                                  ),
                                  TextSpan(
                                    text: c['text'],
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                      fontFamily: 'Cairo',
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // 4. Products Side Buttons (Floating right)
            Positioned(
              right: 16,
              bottom: MediaQuery.of(context).padding.bottom + 16,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Shopping Bag button
                  GestureDetector(
                    onTap: () => _openFeaturedProductsSheet(products),
                    child: Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.6),
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white24),
                      ),
                      child: const Icon(Icons.shopping_bag_outlined, color: Colors.white),
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'المنتجات',
                    style: TextStyle(color: Colors.white70, fontSize: 10, fontWeight: FontWeight.bold, fontFamily: 'Cairo'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _openFeaturedProductsSheet(List<dynamic> products) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.85),
                borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
                border: Border.all(color: Colors.white12),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 5,
                      decoration: BoxDecoration(
                        color: Colors.white24,
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'المنتجات المعروضة بالبث المباشر',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      fontFamily: 'Cairo',
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (products.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 24),
                      child: Center(
                        child: Text(
                          'لا يوجد منتجات معروضة حالياً.',
                          style: TextStyle(color: Colors.white54, fontFamily: 'Cairo'),
                        ),
                      ),
                    )
                  else
                    SizedBox(
                      height: 250,
                      child: ListView.builder(
                        itemCount: products.length,
                        itemBuilder: (context, index) {
                          final p = products[index];
                          final originalPrice = (p['original_price'] as num).toDouble();
                          final liveDiscount = p['live_discount_price'] != null
                              ? (p['live_discount_price'] as num).toDouble()
                              : null;

                          return Container(
                            margin: const EdgeInsets.only(bottom: 12),
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.05),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 50,
                                  height: 50,
                                  decoration: BoxDecoration(
                                    color: Colors.white12,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: const Icon(Icons.shopping_bag_outlined, color: Colors.white60),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        p['product_name'].toString(),
                                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      const SizedBox(height: 4),
                                      Row(
                                        children: [
                                          if (liveDiscount != null) ...[
                                            Text(
                                              '$liveDiscount د.أ',
                                              style: const TextStyle(color: AppColors.teal, fontWeight: FontWeight.bold, fontSize: 13),
                                            ),
                                            const SizedBox(width: 8),
                                            Text(
                                              '$originalPrice د.أ',
                                              style: const TextStyle(color: Colors.white54, decoration: TextDecoration.lineThrough, fontSize: 11),
                                            ),
                                          ] else ...[
                                            Text(
                                              '$originalPrice د.أ',
                                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
