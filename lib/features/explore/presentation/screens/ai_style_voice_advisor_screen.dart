import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shoofha/core/theme/app_colors.dart';
import 'package:shoofha/core/widgets/premium_snackbar.dart';
import 'package:shoofha/features/cart/application/cart_controller.dart';
import 'package:shoofha/features/store/domain/store_models.dart';

class AIVoiceRoomAdvisorScreen extends ConsumerStatefulWidget {
  const AIVoiceRoomAdvisorScreen({super.key});

  @override
  ConsumerState<AIVoiceRoomAdvisorScreen> createState() => _AIVoiceRoomAdvisorScreenState();
}

class _AIVoiceRoomAdvisorScreenState extends ConsumerState<AIVoiceRoomAdvisorScreen> with TickerProviderStateMixin {
  late TabController _tabCtrl;

  // Voice tab state
  bool _isListening = false;
  String _voicePrompt = 'اضغط على الميكروفون وتكلم بحرية...';
  final List<Map<String, dynamic>> _voiceChat = [];
  List<Map<String, dynamic>> _voiceSuggestions = [];
  late AnimationController _waveCtrl;

  // Room tab state
  bool _isScanning = false;
  bool _scanned = false;
  double _laserY = 0.0;
  Timer? _laserTimer;
  String? _selectedPin;
  String? _pickedRoomImagePath;

  Future<void> _pickRoomImage(ImageSource source) async {
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(source: source);
      if (picked != null) {
        setState(() {
          _pickedRoomImagePath = picked.path;
          _scanned = false;
          _isScanning = false;
          _selectedPin = null;
        });
        if (mounted) {
          PremiumSnackBar.show(
            context,
            message: 'تم تحميل صورة غرفتك بنجاح! جاهز للمسح الضوئي. 📸',
            type: SnackBarType.success,
          );
        }
      }
    } catch (e) {
      if (mounted) {
        PremiumSnackBar.show(
          context,
          message: 'فشل تحميل الصورة: $e',
          type: SnackBarType.error,
        );
      }
    }
  }

  // Mock hotspots for furniture placement on room photo
  // Coordinates are percentages relative to room container
  final List<Map<String, dynamic>> _hotspots = [
    {
      'id': 'sofa',
      'name': 'كنبة ثلاثية قماشية رمادية 🛋️',
      'price': 149.0,
      'x': 0.35,
      'y': 0.65,
      'desc': 'أثاث الأناقة - صالة مريحة',
    },
    {
      'id': 'table',
      'name': 'طاولة قهوة خشبية بتصميم ريفي 🪵',
      'price': 45.0,
      'x': 0.62,
      'y': 0.78,
      'desc': 'معرض خطوات مريحة للأثاث',
    },
    {
      'id': 'lamp',
      'name': 'مصباح إنارة أرضي بتأثير دافئ 💡',
      'price': 19.99,
      'x': 0.8,
      'y': 0.45,
      'desc': 'إنارات البيت العصري',
    },
  ];

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 2, vsync: this);
    _waveCtrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 1),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    _waveCtrl.dispose();
    _laserTimer?.cancel();
    super.dispose();
  }

  void _startVoiceListening() async {
    if (_isListening) return;
    HapticFeedback.selectionClick();
    setState(() {
      _isListening = true;
      _voicePrompt = 'جاري الاستماع لصوتك... 🎙️';
    });

    // Simulated voice response
    await Future.delayed(const Duration(seconds: 3));
    if (!mounted) return;

    HapticFeedback.mediumImpact();
    setState(() {
      _isListening = false;
      _voicePrompt = 'تم استلام طلبك بنجاح! ✅';
      _voiceChat.add({
        'user': true,
        'text': 'أريد سجادة صوفية عصرية تناسب طاولة خشبية دائرية بميزانية 35 دينار.',
      });
    });

    await Future.delayed(const Duration(seconds: 1));
    if (!mounted) return;

    setState(() {
      _voiceChat.add({
        'user': false,
        'text': 'لقد قمت بتحليل مواصفات الأثاث المتوفرة محلياً. إليك أفضل خيار مناسب لميزانيتك وتنسيقك:',
      });
      _voiceSuggestions = [
        {
          'id': 'carpet_1',
          'name': 'سجادة بوهيمية منسوجة يدوياً 🪢',
          'price': 29.9,
          'store': 'مفروشات البيت السعيد',
        }
      ];
    });
  }

  void _triggerLaserScan() {
    if (_isScanning) return;
    HapticFeedback.heavyImpact();
    setState(() {
      _isScanning = true;
      _scanned = false;
      _laserY = 0.0;
      _selectedPin = null;
    });

    _laserTimer = Timer.periodic(const Duration(milliseconds: 25), (timer) {
      if (!mounted) return;
      setState(() {
        _laserY += 0.02;
        if (_laserY >= 1.0) {
          _laserTimer?.cancel();
          _isScanning = false;
          _scanned = true;
          HapticFeedback.mediumImpact();
          PremiumSnackBar.show(
            context,
            message: 'اكتمل تحليل الغرفة بالذكاء الاصطناعي! تم تحديد 3 نقاط لزيادة جماليتها. 📸✨',
            type: SnackBarType.success,
          );
        }
      });
    });
  }

  void _addSuggestionToCart(Map<String, dynamic> item) {
    HapticFeedback.mediumImpact();
    final storeProduct = StoreProduct(
      id: item['id'] ?? 'item_room_1',
      storeId: 'furniture_partner',
      name: item['name'] ?? item['name'].toString(),
      description: 'قطعة ديكور مقترحة بالذكاء الاصطناعي لتأثيث غرفتك',
      price: (item['price'] as num).toDouble(),
      imageUrl: '',
      color: AppColors.teal,
    );

    ref.read(cartControllerProvider.notifier).addItem(storeProduct);
    PremiumSnackBar.show(
      context,
      message: 'تمت إضافة القطعة المقترحة لسلتك بنجاح!',
      type: SnackBarType.success,
    );
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);

    return Scaffold(
      backgroundColor: const Color(0xFF090A15),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: const Text(
          'المنسق الصوتي ومصمم الغرف 🎙️🏠',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15, fontFamily: 'Cairo'),
        ),
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white),
          onPressed: () => context.pop(),
        ),
        bottom: TabBar(
          controller: _tabCtrl,
          indicatorColor: AppColors.teal,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white54,
          labelStyle: const TextStyle(fontWeight: FontWeight.bold, fontFamily: 'Cairo', fontSize: 12),
          tabs: const [
            Tab(text: 'المنسق الصوتي الذكي 🎙️'),
            Tab(text: 'مصمم الغرف بالذكاء الاصطناعي 📸'),
          ],
        ),
      ),
      body: Stack(
        children: [
          // Background visual grid
          Positioned.fill(
            child: Opacity(
              opacity: 0.03,
              child: GridPaper(
                color: AppColors.teal,
                divisions: 1,
                subdivisions: 1,
                interval: 40,
              ),
            ),
          ),

          TabBarView(
            controller: _tabCtrl,
            children: [
              // 1. Voice Advisor Tab
              _buildVoiceAdvisorTab(size),

              // 2. Room AI Designer Tab
              _buildRoomAIDesignerTab(size),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildVoiceAdvisorTab(Size size) {
    return Padding(
      padding: const EdgeInsets.all(20.0),
      child: Column(
        children: [
          // Chat area
          Expanded(
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.03),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.white10),
              ),
              child: _voiceChat.isEmpty
                  ? const Center(
                      child: Text(
                        'لا توجد محادثات صوتية حالية.\nاضغط على المايك لبدء الطلب الصوتي وتنسيق أزيائك أو أثاث غرفتك!',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.white54, fontSize: 12, fontFamily: 'Cairo', height: 1.5),
                      ),
                    )
                  : ListView(
                      children: [
                        ..._voiceChat.map((msg) {
                          final isUser = msg['user'] as bool;
                          return Align(
                            alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
                            child: Container(
                              margin: const EdgeInsets.symmetric(vertical: 6),
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                              decoration: BoxDecoration(
                                color: isUser ? AppColors.teal.withValues(alpha: 0.15) : Colors.white.withValues(alpha: 0.08),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: isUser ? AppColors.teal.withValues(alpha: 0.3) : Colors.white10,
                                ),
                              ),
                              child: Text(
                                msg['text'] as String,
                                style: const TextStyle(color: Colors.white, fontSize: 12, fontFamily: 'Cairo'),
                              ),
                            ),
                          );
                        }),

                        // Dynamic suggestion card
                        if (_voiceSuggestions.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          ..._voiceSuggestions.map((item) {
                            return Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(colors: [Color(0xFF0F1E31), Color(0xFF070B14)]),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: AppColors.teal.withValues(alpha: 0.4)),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(8),
                                    decoration: BoxDecoration(
                                      color: AppColors.teal.withValues(alpha: 0.15),
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(Icons.shopping_bag_outlined, color: AppColors.teal, size: 20),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          item['name'] as String,
                                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12, fontFamily: 'Cairo'),
                                        ),
                                        Text(
                                          'متجر: ${item['store']}',
                                          style: const TextStyle(color: Colors.white54, fontSize: 10, fontFamily: 'Cairo'),
                                        ),
                                      ],
                                    ),
                                  ),
                                  ElevatedButton(
                                    onPressed: () => _addSuggestionToCart(item),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: AppColors.teal,
                                      foregroundColor: Colors.white,
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                    ),
                                    child: Text(
                                      'شراء ${item['price']} د.أ',
                                      style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, fontFamily: 'Cairo'),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }),
                        ],
                      ],
                    ),
            ),
          ),
          const SizedBox(height: 20),

          // Listening visualizer and trigger
          Text(
            _voicePrompt,
            style: const TextStyle(color: Colors.white70, fontSize: 11, fontFamily: 'Cairo'),
          ),
          const SizedBox(height: 12),

          GestureDetector(
            onTap: _startVoiceListening,
            child: AnimatedBuilder(
              animation: _waveCtrl,
              builder: (context, child) {
                final pulse = _waveCtrl.value;
                return Container(
                  width: 76,
                  height: 76,
                  decoration: BoxDecoration(
                    color: _isListening ? AppColors.teal.withValues(alpha: 0.2) : Colors.white.withValues(alpha: 0.05),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: _isListening ? AppColors.teal : Colors.white24,
                      width: _isListening ? 2 + pulse * 2 : 1.5,
                    ),
                    boxShadow: _isListening
                        ? [
                            BoxShadow(
                              color: AppColors.teal.withValues(alpha: 0.3),
                              blurRadius: 15 + pulse * 10,
                            )
                          ]
                        : null,
                  ),
                  child: Icon(
                    _isListening ? Icons.mic_rounded : Icons.mic_none_rounded,
                    color: _isListening ? AppColors.teal : Colors.white,
                    size: 32,
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  Widget _buildRoomAIDesignerTab(Size size) {
    return Padding(
      padding: const EdgeInsets.all(20.0),
      child: Column(
        children: [
          const Text(
            'التقط صورة لغرفتك الحالية أو اختر من المعرض ودع الذكاء الاصطناعي يقترح الأثاث والتصميم الملائم! 📸✨',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white70, fontSize: 11, fontFamily: 'Cairo', height: 1.4),
          ),
          const SizedBox(height: 16),
          
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              ElevatedButton.icon(
                onPressed: () => _pickRoomImage(ImageSource.camera),
                icon: const Icon(Icons.camera_alt_outlined, size: 18),
                label: const Text('التقط صورة للغرفة', style: TextStyle(fontFamily: 'Cairo', fontSize: 11)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.white.withValues(alpha: 0.08),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
              const SizedBox(width: 12),
              ElevatedButton.icon(
                onPressed: () => _pickRoomImage(ImageSource.gallery),
                icon: const Icon(Icons.photo_library_outlined, size: 18),
                label: const Text('رفع صورة الغرفة', style: TextStyle(fontFamily: 'Cairo', fontSize: 11)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.white.withValues(alpha: 0.08),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Room container view with scanner overlay
          Expanded(
            child: Container(
              width: double.infinity,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.03),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: Colors.white10),
              ),
              clipBehavior: Clip.antiAlias,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: _pickedRoomImagePath != null
                        ? Image.file(
                            File(_pickedRoomImagePath!),
                            fit: BoxFit.cover,
                          )
                        : Image.network(
                            'https://images.unsplash.com/photo-1618221195710-dd6b41faaea6?q=80&w=600',
                            fit: BoxFit.cover,
                            errorBuilder: (c, e, s) => Container(color: const Color(0xFF131526)),
                          ),
                  ),

                  // Laser scanner effect line
                  if (_isScanning)
                    Positioned(
                      left: 0,
                      right: 0,
                      top: _laserY * 360, // approximate height mapping
                      child: Container(
                        height: 3,
                        decoration: BoxDecoration(
                          color: AppColors.teal,
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.teal.withValues(alpha: 0.8),
                              blurRadius: 10,
                              spreadRadius: 2,
                            ),
                          ],
                        ),
                      ),
                    ),

                  // Scanner overlay text
                  if (_isScanning)
                    Positioned.fill(
                      child: Container(
                        color: Colors.black38,
                        alignment: Alignment.center,
                        child: const Text(
                          'جاري الفحص بالأشعة الليزرية الذكية... 🔍🤖',
                          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13, fontFamily: 'Cairo'),
                        ),
                      ),
                    ),

                  // Blinking interactive pins hotspots when scanned
                  if (_scanned && !_isScanning)
                    ..._hotspots.map((pin) {
                      final isSelected = _selectedPin == pin['id'];
                      return Positioned(
                        left: pin['x'] * (size.width - 40) - 15,
                        top: pin['y'] * 320 - 15, // approximate scale
                        child: GestureDetector(
                          onTap: () {
                            HapticFeedback.selectionClick();
                            setState(() {
                              _selectedPin = pin['id'];
                            });
                          },
                          child: _buildBlinkingHotspot(isSelected),
                        ),
                      );
                    }),

                  // Hotspot item details panel floating overlay
                  if (_scanned && !_isScanning && _selectedPin != null)
                    Positioned(
                      left: 12,
                      right: 12,
                      bottom: 12,
                      child: _buildHotspotDetailsCard(),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),

          // Trigger button
          SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton(
              onPressed: _triggerLaserScan,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.teal,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: Text(
                _scanned ? 'إعادة مسح الغرفة 📸🔄' : 'مسح الغرفة بالذكاء الاصطناعي 📸🔬',
                style: const TextStyle(fontWeight: FontWeight.bold, fontFamily: 'Cairo'),
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],
      ),
    );
  }

  Widget _buildBlinkingHotspot(bool selected) {
    return Container(
      width: 32,
      height: 32,
      decoration: BoxDecoration(
        color: selected ? AppColors.orange.withValues(alpha: 0.3) : AppColors.teal.withValues(alpha: 0.3),
        shape: BoxShape.circle,
        border: Border.all(
          color: selected ? AppColors.orange : AppColors.teal,
          width: 2,
        ),
      ),
      child: Center(
        child: Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            color: selected ? AppColors.orange : AppColors.teal,
            shape: BoxShape.circle,
          ),
        ),
      ),
    );
  }

  Widget _buildHotspotDetailsCard() {
    final pin = _hotspots.firstWhere((p) => p['id'] == _selectedPin);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF0F1223).withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.teal.withValues(alpha: 0.3)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.4),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.teal.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.chair_rounded, color: AppColors.teal),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  pin['name'] as String,
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12.5, fontFamily: 'Cairo'),
                ),
                const SizedBox(height: 4),
                Text(
                  pin['desc'] as String,
                  style: const TextStyle(color: Colors.white54, fontSize: 10.5, fontFamily: 'Cairo'),
                ),
              ],
            ),
          ),
          ElevatedButton(
            onPressed: () => _addSuggestionToCart(pin),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.teal,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: Text(
              'شراء بـ ${pin['price']} د.أ 🛒',
              style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, fontFamily: 'Cairo'),
            ),
          ),
        ],
      ),
    );
  }
}

// _SoundWavePainter removed because it was unused.
