import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shoofha/core/theme/app_colors.dart';
import 'package:shoofha/core/widgets/premium_snackbar.dart';
import 'package:shoofha/features/cart/application/cart_controller.dart';
import 'package:shoofha/features/store/domain/store_models.dart';
import 'package:shoofha/core/api/live_api.dart';
import 'package:go_router/go_router.dart';
import 'package:shoofha/features/live/presentation/widgets/live_interaction_widgets.dart';

class LiveStreamViewerScreen extends ConsumerStatefulWidget {
  final String streamId;

  const LiveStreamViewerScreen({
    super.key,
    required this.streamId,
  });

  @override
  ConsumerState<LiveStreamViewerScreen> createState() => _LiveStreamViewerScreenState();
}

class _LiveStreamViewerScreenState extends ConsumerState<LiveStreamViewerScreen> {
  bool _loading = true;
  Map<String, dynamic>? _streamData;
  int _viewerCount = 42;
  Timer? _viewerTimer;
  Timer? _commentsTimer;

  bool _showFlashCoupon = false;
  bool _showAuction = false;
  bool _showReverseAuction = false;
  final bool _isCoLive = true; // Enabled by default to split video view
  bool _activeCoHostProducts = false; // Toggles product catalog
  bool _showMiniGame = false;
  
  final List<Map<String, String>> _comments = [];
  final List<String> _simulatedUsernames = [
    'علي اليافعي', 'مريم عمر', 'حسن العبادي', 'عبير فهد', 'عبدالله قاسم', 'ندى ناصر'
  ];
  final List<String> _simulatedTexts = [
    'بدي اطلب الحذاء كيف؟',
    'الخامات تجنن عن تجربة 👍',
    'صاحب المحل شخص محترم جداً',
    'في توصيل لإربد؟',
    'العروض خرافية المرة هاي!',
    'تم الشراء، شكراً جزيلاً',
  ];
  
  int _commentIndex = 0;
  final _commentCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();

  @override
  void initState() {
    super.initState();
    _loadStream();
  }

  Future<void> _loadStream() async {
    try {
      final res = await LiveApi.getStreamDetails(widget.streamId);
      setState(() {
        _streamData = res;
        _loading = false;
      });
      _startSimulations();
    } catch (_) {
      if (mounted) {
        setState(() => _loading = false);
        PremiumSnackBar.show(
          context,
          message: 'فشل تحميل بيانات البث المباشر',
          type: SnackBarType.error,
        );
        context.pop();
      }
    }
  }

  void _startSimulations() {
    _comments.add({'user': 'مرحباً', 'text': 'أهلاً بك في البث المباشر لمتجر ${_streamData?['store_name'] ?? ''}! 🎉'});

    Future.delayed(const Duration(seconds: 3), () {
      if (mounted) {
        setState(() {
          _showFlashCoupon = true;
        });
      }
    });

    Future.delayed(const Duration(seconds: 9), () {
      if (mounted) {
        setState(() {
          _showAuction = true;
        });
      }
    });

    Future.delayed(const Duration(seconds: 15), () {
      if (mounted) {
        setState(() {
          _showReverseAuction = true;
        });
      }
    });
    
    _viewerTimer = Timer.periodic(const Duration(seconds: 5), (timer) {
      if (!mounted) return;
      setState(() {
        _viewerCount = (_viewerCount + (timer.tick % 2 == 0 ? 4 : -3)).clamp(20, 200);
      });
    });

    _commentsTimer = Timer.periodic(const Duration(seconds: 4), (timer) {
      if (!mounted) return;
      final username = _simulatedUsernames[timer.tick % _simulatedUsernames.length];
      final text = _simulatedTexts[_commentIndex % _simulatedTexts.length];
      
      setState(() {
        _comments.add({'user': username, 'text': text});
        _commentIndex++;
        if (_comments.length > 40) {
          _comments.removeAt(1);
        }
      });
      _scrollToBottom();
    });
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _sendComment() {
    final text = _commentCtrl.text.trim();
    if (text.isEmpty) return;
    HapticFeedback.lightImpact();
    setState(() {
      _comments.add({'user': 'أنت', 'text': text});
    });
    _commentCtrl.clear();
    _scrollToBottom();
  }

  @override
  void dispose() {
    _viewerTimer?.cancel();
    _commentsTimer?.cancel();
    _commentCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final h = MediaQuery.sizeOf(context).height;

    if (_loading) {
      return const Scaffold(
        backgroundColor: Colors.black,
        body: Center(child: CircularProgressIndicator(color: AppColors.teal)),
      );
    }

    final products = _streamData?['products'] as List<dynamic>? ?? [];

    return Scaffold(
      backgroundColor: Colors.black,
      resizeToAvoidBottomInset: true,
      body: Stack(
        children: [
          // 1. Live Video Simulation Background (Split if Co-Live is active)
          Positioned.fill(
            child: _isCoLive
                ? Column(
                    children: [
                      // Top Host Video
                      Expanded(
                        child: Stack(
                          children: [
                            Positioned.fill(
                              child: Image.network(
                                'https://images.unsplash.com/photo-1441986300917-64674bd600d8?q=80&w=600',
                                fit: BoxFit.cover,
                                errorBuilder: (c, e, s) => Container(color: const Color(0xFF1E1E2C)),
                              ),
                            ),
                            // Label
                            Positioned(
                              top: MediaQuery.of(context).padding.top + 70,
                              right: 16,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(
                                  color: Colors.black54,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  'المضيف الأساسي: ${_streamData?['store_name'] ?? ''}',
                                  style: const TextStyle(color: Colors.white, fontSize: 10, fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      // Split Divider line
                      Container(height: 3, color: AppColors.purple),
                      // Bottom Co-Host Video
                      Expanded(
                        child: Stack(
                          children: [
                            Positioned.fill(
                              child: Image.network(
                                'https://images.unsplash.com/photo-1555529669-e69e7aa0ba9a?q=80&w=600',
                                fit: BoxFit.cover,
                                errorBuilder: (c, e, s) => Container(color: const Color(0xFF2C1E1E)),
                              ),
                            ),
                            // Label
                            Positioned(
                              top: 10,
                              right: 16,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(
                                  color: Colors.black54,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: const Text(
                                  'المستضيف الشريك: خطوات مريحة 👠',
                                  style: TextStyle(color: Colors.white, fontSize: 10, fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  )
                : Image.network(
                    'https://images.unsplash.com/photo-1441986300917-64674bd600d8?q=80&w=600',
                    fit: BoxFit.cover,
                    errorBuilder: (c, e, s) => Container(color: const Color(0xFF1E1E2C)),
                  ),
          ),
          Positioned.fill(
            child: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.black.withValues(alpha: 0.55),
                    Colors.transparent,
                    Colors.black.withValues(alpha: 0.75),
                  ],
                ),
              ),
            ),
          ),

          // 2. Top Bar (Store Name, Live status, close button)
          Positioned(
            top: MediaQuery.of(context).padding.top + 12,
            left: 16,
            right: 16,
            child: Row(
              children: [
                // Store Info Card
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: Colors.white10),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 24,
                        height: 24,
                        decoration: const BoxDecoration(
                          color: AppColors.teal,
                          shape: BoxShape.circle,
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          (_streamData?['store_name']?.toString() ?? '?').characters.first,
                          style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        _streamData?['store_name']?.toString() ?? '',
                        style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800, fontFamily: 'Cairo'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),

                // LIVE red tag
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.redAccent,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Text(
                    'مباشر',
                    style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w900, fontFamily: 'Cairo'),
                  ),
                ),
                const SizedBox(width: 6),

                // View count
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.remove_red_eye_rounded, color: Colors.white, size: 10),
                      const SizedBox(width: 4),
                      Text(
                        '$_viewerCount',
                        style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                ),
                const Spacer(),

                // Close Button
                GestureDetector(
                  onTap: () {
                    HapticFeedback.lightImpact();
                    context.pop();
                  },
                  child: Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.5),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.close, color: Colors.white, size: 18),
                  ),
                ),
              ],
            ),
          ),

          // 3. Live Interaction Overlays (Flash Coupons & Live Auctions)
          Positioned(
            left: 0,
            right: 0,
            top: MediaQuery.of(context).padding.top + 55,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_showFlashCoupon)
                  LiveFlashCouponWidget(
                    discountPercentage: 20,
                    durationSeconds: 60,
                    onClaimed: () {
                      PremiumSnackBar.show(
                        context,
                        message: 'تهانينا! تم تفعيل كوبون الخصم 20% في سلتك.',
                        type: SnackBarType.success,
                      );
                    },
                  ),
                if (_showAuction)
                  LiveAuctionWidget(
                    initialPrice: 15.0,
                    durationSeconds: 90,
                    onBidPlaced: (price) {
                      // Custom bid placement
                    },
                  ),
                if (_showReverseAuction)
                  LiveReverseAuctionWidget(
                    initialPrice: 80.0,
                    minPrice: 25.0,
                    durationSeconds: 55,
                    onClaimed: (claimedPrice) {
                      final storeProduct = StoreProduct(
                        id: 'rev_auc_jacket_1',
                        storeId: _streamData?['store_id']?.toString() ?? '',
                        name: 'جاكيت جلد إيطالي فاخر 🧥',
                        description: 'تم اقتناصه بنجاح من المزاد العكسي الفوري!',
                        price: claimedPrice,
                        imageUrl: '',
                        color: Colors.redAccent,
                      );
                      ref.read(cartControllerProvider.notifier).addItem(storeProduct);
                    },
                  ),
              ],
            ),
          ),

          // 4. Comments section and side buttons
          Positioned(
            left: 16,
            right: 16,
            bottom: MediaQuery.of(context).viewInsets.bottom + MediaQuery.of(context).padding.bottom + 16,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                // Title
                Text(
                  _streamData?['title']?.toString() ?? '',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    fontFamily: 'Cairo',
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 10),

                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    // Comments list
                    Expanded(
                      child: SizedBox(
                        height: h * 0.22,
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
                            controller: _scrollCtrl,
                            itemCount: _comments.length,
                            itemBuilder: (context, index) {
                              final c = _comments[index];
                              final isSelf = c['user'] == 'أنت';
                              final isSystem = c['user'] == 'مرحباً';

                              return Container(
                                margin: const EdgeInsets.only(bottom: 6),
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                decoration: BoxDecoration(
                                  color: isSystem
                                      ? AppColors.teal.withValues(alpha: 0.2)
                                      : Colors.black.withValues(alpha: 0.4),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: RichText(
                                  text: TextSpan(
                                    children: [
                                      TextSpan(
                                        text: '${c['user']}: ',
                                        style: TextStyle(
                                          color: isSystem
                                              ? AppColors.teal
                                              : (isSelf ? Colors.greenAccent : Colors.orangeAccent),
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
                    ),
                    const SizedBox(width: 12),

                    // AI Gaming Button
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        GestureDetector(
                          onTap: () {
                            HapticFeedback.mediumImpact();
                            setState(() {
                              _showMiniGame = true;
                            });
                          },
                          child: Container(
                            width: 48,
                            height: 48,
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.65),
                              shape: BoxShape.circle,
                              border: Border.all(color: AppColors.purple.withValues(alpha: 0.6), width: 1.5),
                              boxShadow: [
                                BoxShadow(
                                  color: AppColors.purple.withValues(alpha: 0.3),
                                  blurRadius: 10,
                                ),
                              ],
                            ),
                            child: const Icon(Icons.sports_esports_rounded, color: AppColors.purple),
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'ألعاب 🎮',
                          style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold, fontFamily: 'Cairo'),
                        ),
                      ],
                    ),
                    const SizedBox(width: 12),

                    // Side Shopping Bag Button
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        GestureDetector(
                          onTap: () => _openViewerProductsSheet(products),
                          child: Container(
                            width: 48,
                            height: 48,
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.65),
                              shape: BoxShape.circle,
                              border: Border.all(color: AppColors.teal.withValues(alpha: 0.6), width: 1.5),
                              boxShadow: [
                                BoxShadow(
                                  color: AppColors.teal.withValues(alpha: 0.3),
                                  blurRadius: 10,
                                ),
                              ],
                            ),
                            child: const Icon(Icons.shopping_bag, color: AppColors.teal),
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'تصفح',
                          style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold, fontFamily: 'Cairo'),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // Comment input box
                Row(
                  children: [
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(24),
                        child: BackdropFilter(
                          filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
                          child: Container(
                            color: Colors.white.withValues(alpha: 0.15),
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: TextField(
                              controller: _commentCtrl,
                              style: const TextStyle(color: Colors.white, fontSize: 13.5),
                              decoration: const InputDecoration(
                                hintText: 'اكتب تعليقاً...',
                                hintStyle: TextStyle(color: Colors.white54, fontSize: 12.5, fontFamily: 'Cairo'),
                                border: InputBorder.none,
                              ),
                              onSubmitted: (_) => _sendComment(),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    GestureDetector(
                      onTap: _sendComment,
                      child: Container(
                        padding: const EdgeInsets.all(10),
                        decoration: const BoxDecoration(
                          color: AppColors.teal,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.send_rounded, color: Colors.white, size: 18),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // 5. Interactive Coupon Catch Game Overlay
          if (_showMiniGame)
            Positioned.fill(
              child: Container(
                color: Colors.black87,
                alignment: Alignment.center,
                child: LiveCouponCatchGameWidget(
                  onGameFinished: () {
                    setState(() {
                      _showMiniGame = false;
                    });
                  },
                  onVoucherWon: (percentage) {
                    PremiumSnackBar.show(
                      context,
                      message: percentage == 50 
                          ? 'مبروك! تم تفعيل كوبون الخصم الحصري 50% بسلتك! 🛍️' 
                          : 'حصلت على كاش باك ترضية 10% في سلتك! 💵',
                      type: SnackBarType.success,
                    );
                  },
                ),
              ),
            ),
        ],
      ),
    );
  }

  void _openViewerProductsSheet(List<dynamic> products) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            final activeProducts = _activeCoHostProducts
                ? [
                    {
                      'product_id': 'co_prod_1',
                      'product_name': 'حذاء جري الترا لايت 👟',
                      'original_price': 35.0,
                      'live_discount_price': 24.99,
                      'image_url': '',
                    },
                    {
                      'product_id': 'co_prod_2',
                      'product_name': 'كعب مخملي فاخر 👠',
                      'original_price': 45.0,
                      'live_discount_price': 31.99,
                      'image_url': '',
                    }
                  ]
                : products;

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

                      // Tabs for Co-Live Shopping
                      if (_isCoLive) ...[
                        Row(
                          children: [
                            Expanded(
                              child: GestureDetector(
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  setSheetState(() {
                                    _activeCoHostProducts = false;
                                  });
                                },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(vertical: 8),
                                  decoration: BoxDecoration(
                                    border: Border(
                                      bottom: BorderSide(
                                        color: !_activeCoHostProducts ? AppColors.teal : Colors.transparent,
                                        width: 2.0,
                                      ),
                                    ),
                                  ),
                                  alignment: Alignment.center,
                                  child: Text(
                                    'مضيف: ${_streamData?['store_name'] ?? ''} 🧥',
                                    style: TextStyle(
                                      color: !_activeCoHostProducts ? Colors.white : Colors.white54,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 12,
                                      fontFamily: 'Cairo',
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            Expanded(
                              child: GestureDetector(
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  setSheetState(() {
                                    _activeCoHostProducts = true;
                                  });
                                },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(vertical: 8),
                                  decoration: BoxDecoration(
                                    border: Border(
                                      bottom: BorderSide(
                                        color: _activeCoHostProducts ? AppColors.purple : Colors.transparent,
                                        width: 2.0,
                                      ),
                                    ),
                                  ),
                                  alignment: Alignment.center,
                                  child: Text(
                                    'شريك: خطوات مريحة 👠',
                                    style: TextStyle(
                                      color: _activeCoHostProducts ? Colors.white : Colors.white54,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 12,
                                      fontFamily: 'Cairo',
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                      ],

                      Row(
                        children: [
                          Icon(Icons.bolt, color: _activeCoHostProducts ? AppColors.purple : AppColors.teal),
                          const SizedBox(width: 6),
                          Text(
                            _activeCoHostProducts 
                                ? 'عروض خطوات مريحة الحصرية'
                                : 'عروض ${_streamData?['store_name'] ?? ''} الحصرية',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              fontFamily: 'Cairo',
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'هذه الخصومات متوفرة فقط طوال فترة البث المشترك المباشر!',
                        style: TextStyle(color: Colors.white54, fontSize: 11, fontFamily: 'Cairo'),
                      ),
                      const SizedBox(height: 16),

                      if (activeProducts.isEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 36),
                          child: Center(
                            child: Text(
                              'لا توجد عروض معروضة حالياً بالبث.',
                              style: TextStyle(color: Colors.white54, fontFamily: 'Cairo'),
                            ),
                          ),
                        )
                      else
                        ConstrainedBox(
                          constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.45),
                          child: ListView.builder(
                            shrinkWrap: true,
                            itemCount: activeProducts.length,
                            itemBuilder: (context, index) {
                              final p = activeProducts[index];
                              final productId = p['product_id'].toString();
                              final originalPrice = (p['original_price'] as num).toDouble();
                              final liveDiscount = p['live_discount_price'] != null
                                  ? (p['live_discount_price'] as num).toDouble()
                                  : null;

                              return Container(
                                margin: const EdgeInsets.only(bottom: 12),
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.05),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: Colors.white10),
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 54,
                                      height: 54,
                                      decoration: BoxDecoration(
                                        color: Colors.white12,
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Icon(
                                        _activeCoHostProducts ? Icons.storefront_rounded : Icons.shopping_bag_outlined,
                                        color: Colors.white60,
                                      ),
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
                                          const SizedBox(height: 6),
                                          Row(
                                            children: [
                                              if (liveDiscount != null) ...[
                                                Text(
                                                  '$liveDiscount د.أ',
                                                  style: TextStyle(
                                                    color: _activeCoHostProducts ? AppColors.purple : AppColors.teal,
                                                    fontWeight: FontWeight.bold,
                                                    fontSize: 13,
                                                  ),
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
                                    const SizedBox(width: 8),
                                    
                                    // Buy/Add button
                                    Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        ElevatedButton(
                                          onPressed: () {
                                            final storeProduct = StoreProduct(
                                              id: productId,
                                              storeId: _activeCoHostProducts 
                                                  ? 'co_host_store_shoes'
                                                  : (_streamData?['store_id']?.toString() ?? ''),
                                              name: p['product_name'].toString(),
                                              description: 'تمت إضافته من البث المباشر التفاعلي المشترك',
                                              price: liveDiscount ?? originalPrice,
                                              imageUrl: p['image_url']?.toString(),
                                              color: _activeCoHostProducts ? AppColors.purple : AppColors.teal,
                                            );
                                            
                                            ref.read(cartControllerProvider.notifier).addItem(storeProduct);
                                            Navigator.pop(context);
                                            
                                            PremiumSnackBar.show(
                                              context,
                                              message: 'تمت إضافة العرض الحصري إلى سلتك بنجاح!',
                                              type: SnackBarType.success,
                                            );
                                          },
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor: _activeCoHostProducts ? AppColors.purple : AppColors.teal,
                                            foregroundColor: Colors.white,
                                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                          ),
                                          child: const Text('أضف للسلة', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, fontFamily: 'Cairo')),
                                        ),
                                      ],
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
      },
    );
  }
}
