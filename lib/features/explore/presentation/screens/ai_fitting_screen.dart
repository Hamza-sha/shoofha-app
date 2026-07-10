import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:shoofha/core/theme/app_colors.dart';
import 'package:shoofha/core/widgets/premium_snackbar.dart';
import 'package:shoofha/features/store/domain/store_models.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shoofha/core/api/ai_api.dart';

class AIFittingScreen extends StatefulWidget {
  const AIFittingScreen({super.key});

  @override
  State<AIFittingScreen> createState() => _AIFittingScreenState();
}

class _AIFittingScreenState extends State<AIFittingScreen> with TickerProviderStateMixin {
  // --- Core Physical Dimensions ---
  double _height = 175.0; // cm
  double _weight = 72.0;  // kg
  double _age = 26.0;     // years
  String _gender = 'male'; // male, female
  String _bodyShape = 'rectangle'; // hourglass, rectangle, invertedTriangle, pear, oval

  // --- Advanced Measurements (with auto-calculate & override) ---
  double _shoulderWidth = 44.0; // cm
  double _chestCircum = 96.0;   // cm
  double _waistCircum = 82.0;   // cm
  double _hipsCircum = 94.0;    // cm
  double _shoeSize = 42.0;      // EUR size

  // --- Visual Characteristics ---
  int _selectedSkinIndex = 2; // Medium/Chanti
  String _hairColor = 'black'; // black, brown, blonde, grey
  String _eyeColor = 'brown';  // brown, black, green, blue

  // --- Stylistic & Financial Preferences ---
  String _stylePreference = 'casual'; // casual, formal, sporty, classic
  String _preferredOccasion = 'daily'; // daily, work, travel, events
  double _budgetRange = 40.0; // JOD max per item

  Map<String, String> _brandSizes = {'Zara': 'M', 'Nike': 'M', 'Adidas': 'M', 'H&M': 'M'};
  bool _loadingSizing = false;

  late final AnimationController _scanController;
  late final Animation<double> _scanAnimation;

  // --- Curated Skin Tones ---
  final List<Map<String, dynamic>> _skinTones = [
    {
      'name': 'بشرة بيضاء',
      'color': const Color(0xFFFCE4D6),
      'advice': 'الألوان العميقة مثل الكحلي، الزيتي، والنبيذي. تضفي تباينًا مذهلاً مع بشرتك الفاتحة.',
      'palette': [Color(0xFF0F172A), Color(0xFF1E3A8A), Color(0xFF7F1D1D), Color(0xFF14532D)],
      'suitability': 'ملائم بنسبة 95% للملابس الداكنة'
    },
    {
      'name': 'بشرة فاتحة',
      'color': const Color(0xFFF3D2C1),
      'advice': 'الألوان الترابية الدافئة مثل البيج، الرمادي الفاتح، والباستيل تعطي مظهراً متوازناً وجذاباً.',
      'palette': [Color(0xFFD6D3D1), Color(0xFFE7E5E4), Color(0xFFF5E0C3), Color(0xFFBFDBFE)],
      'suitability': 'ملائم بنسبة 92% للألوان الترابية والباستيل'
    },
    {
      'name': 'بشرة حنطية',
      'color': const Color(0xFFE2B295),
      'advice': 'الألوان الحيوية والدافئة مثل الزيتوني، المشمشي، والتيل، والبنفسجي تعكس إشراقة بشرتك بشكل ممتاز.',
      'palette': [Color(0xFF3F6212), Color(0xFFF97316), Color(0xFF0D9488), Color(0xFF581C87)],
      'suitability': 'ملائم بنسبة 98% لألوان الزيتوني والتيل'
    },
    {
      'name': 'بشرة سمراء',
      'color': const Color(0xFFC68A64),
      'advice': 'الألوان المشرقة مثل الوردي الهادئ، الأبيض الناصع، والتيل الفاتح تبرز دفء بشرتك وجاذبيتها.',
      'palette': [Color(0xFFFFFFFF), Color(0xFFF472B6), Color(0xFF2DD4BF), Color(0xFFFB923C)],
      'suitability': 'ملائم بنسبة 96% للألوان المشرقة والبيضاء'
    },
    {
      'name': 'سمراء داكنة',
      'color': const Color(0xFF8B5A2B),
      'advice': 'الألوان القوية والمشعة مثل الأصفر الخردلي، الذهبي، والفوشيا تمنحك إطلالة ملكية جريئة وتباينًا ساحرًا.',
      'palette': [Color(0xFFEAB308), Color(0xFFD946EF), Color(0xFFEF4444), Color(0xFFF97316)],
      'suitability': 'ملائم بنسبة 97% للألوان الذهبية والقوية'
    },
  ];

  @override
  void initState() {
    super.initState();
    _loadSavedDNA();
    _scanController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 3),
    )..repeat(reverse: true);

    _scanAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _scanController, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _scanController.dispose();
    super.dispose();
  }

  // --- Auto-calculates base dimensions depending on Height, Weight and Gender ---
  void _recalculateMetrics() {
    final bmi = _weight / ((_height / 100) * (_height / 100));
    final scale = (bmi / 22.0).clamp(0.8, 1.4);

    setState(() {
      if (_gender == 'male') {
        _shoulderWidth = (40.0 * scale).roundToDouble();
        _chestCircum = (95.0 * scale).roundToDouble();
        _waistCircum = (80.0 * scale).roundToDouble();
        _hipsCircum = (92.0 * scale).roundToDouble();
      } else {
        _shoulderWidth = (37.0 * scale).roundToDouble();
        _chestCircum = (90.0 * scale).roundToDouble();
        _waistCircum = (72.0 * scale).roundToDouble();
        _hipsCircum = (98.0 * scale).roundToDouble();
      }

      // Adjust based on Body Shape properties
      switch (_bodyShape) {
        case 'hourglass':
          _waistCircum -= 6.0;
          _hipsCircum += 6.0;
          break;
        case 'rectangle':
          _waistCircum += 4.0;
          break;
        case 'invertedTriangle':
          _shoulderWidth += 4.0;
          _hipsCircum -= 4.0;
          break;
        case 'pear':
          _shoulderWidth -= 3.0;
          _hipsCircum += 8.0;
          break;
        case 'oval':
          _waistCircum += 10.0;
          break;
      }
    });
    _fetchRealSizing();
  }

  Future<void> _fetchRealSizing() async {
    if (_loadingSizing) return;
    setState(() => _loadingSizing = true);
    try {
      final brands = ['Zara', 'Nike', 'Adidas', 'H&M'];
      final Map<String, String> newSizes = {};
      for (var brand in brands) {
        final res = await AiApi.getSizingRecommendation(
          height: _height,
          weight: _weight,
          age: _age.toInt(),
          gender: _gender,
          bodyShape: _bodyShape,
        );
        newSizes[brand] = res['recommended_size'] ?? 'M';
      }
      setState(() {
        _brandSizes = newSizes;
      });
    } catch (_) {
      setState(() {
        _brandSizes = _getBrandSizes();
      });
    } finally {
      setState(() => _loadingSizing = false);
    }
  }

  Future<void> _loadSavedDNA() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      setState(() {
        _height = prefs.getDouble('ai_fitting_height') ?? _height;
        _weight = prefs.getDouble('ai_fitting_weight') ?? _weight;
        _age = prefs.getDouble('ai_fitting_age') ?? _age;
        _gender = prefs.getString('ai_fitting_gender') ?? _gender;
        _bodyShape = prefs.getString('ai_fitting_body_shape') ?? _bodyShape;

        _selectedSkinIndex = prefs.getInt('ai_fitting_skin') ?? _selectedSkinIndex;
        _hairColor = prefs.getString('ai_fitting_hair_color') ?? _hairColor;
        _eyeColor = prefs.getString('ai_fitting_eye_color') ?? _eyeColor;

        _stylePreference = prefs.getString('ai_fitting_style') ?? _stylePreference;
        _preferredOccasion = prefs.getString('ai_fitting_occasion') ?? _preferredOccasion;
        _budgetRange = prefs.getDouble('ai_fitting_budget') ?? _budgetRange;

        _shoeSize = prefs.getDouble('ai_fitting_shoe_size') ?? _shoeSize;
      });
      _recalculateMetrics();
    } catch (_) {}
  }

  Future<void> _saveDNA() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble('ai_fitting_height', _height);
      await prefs.setDouble('ai_fitting_weight', _weight);
      await prefs.setDouble('ai_fitting_age', _age);
      await prefs.setString('ai_fitting_gender', _gender);
      await prefs.setString('ai_fitting_body_shape', _bodyShape);

      await prefs.setInt('ai_fitting_skin', _selectedSkinIndex);
      await prefs.setString('ai_fitting_hair_color', _hairColor);
      await prefs.setString('ai_fitting_eye_color', _eyeColor);

      await prefs.setString('ai_fitting_style', _stylePreference);
      await prefs.setString('ai_fitting_occasion', _preferredOccasion);
      await prefs.setDouble('ai_fitting_budget', _budgetRange);

      await prefs.setDouble('ai_fitting_shoe_size', _shoeSize);

      // Sync with Backend
      final skinTone = _skinTones[_selectedSkinIndex];
      await AiApi.updateFashionDna(
        stylePreferences: [_stylePreference],
        favoriteColors: [skinTone['color'].value.toRadixString(16)],
        favoriteBrands: ['Zara', 'Nike', 'Adidas', 'H&M'],
      );

      if (mounted) {
        PremiumSnackBar.show(
          context,
          message: 'تم حفظ ومزامنة بصمة الأناقة بنجاح! 💾✨',
          type: SnackBarType.success,
        );
      }
    } catch (_) {}
  }

  double _calculateBMI() {
    final heightInMeters = _height / 100.0;
    return _weight / (heightInMeters * heightInMeters);
  }

  // Brand sizing logic dynamically calculated
  Map<String, String> _getBrandSizes() {
    final bmi = _calculateBMI();
    String baseSize = 'M';
    if (bmi < 18.5) {
      baseSize = 'XS';
    } else if (bmi < 23) {
      baseSize = 'S';
    } else if (bmi < 26.5) {
      baseSize = 'M';
    } else if (bmi < 29.5) {
      baseSize = 'L';
    } else if (bmi < 33) {
      baseSize = 'XL';
    } else {
      baseSize = 'XXL';
    }

    // Tailor sizing based on shape & brand cut tendencies
    return {
      'Zara': baseSize,
      'Nike': bmi > 25 ? baseSize : (baseSize == 'M' ? 'S/M' : baseSize),
      'H&M': baseSize == 'XL' ? 'L/XL' : baseSize,
      'Adidas': baseSize,
    };
  }

  @override
  Widget build(BuildContext context) {
    final bmi = _calculateBMI();
    final skinTone = _skinTones[_selectedSkinIndex];
    final brandSizes = _brandSizes;

    return Scaffold(
      backgroundColor: const Color(0xFF090A15),
      appBar: AppBar(
        title: const Text(
          'غرفة القياس وبصمة الأناقة 2.0',
          style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 15, color: Colors.white),
        ),
        centerTitle: true,
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white, size: 18),
          onPressed: () => context.pop(),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 1. The Silhouette Simulator Panel (Zero-border glassmorphic box)
              Container(
                width: double.infinity,
                height: 380,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.03),
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: Colors.white12),
                ),
                clipBehavior: Clip.antiAlias,
                child: Row(
                  children: [
                    // Dynamic Custom Painter on the left
                    Expanded(
                      flex: 4,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          Positioned.fill(
                            child: Opacity(
                              opacity: 0.03,
                              child: GridPaper(
                                color: AppColors.teal,
                                divisions: 1,
                                subdivisions: 1,
                                interval: 30,
                              ),
                            ),
                          ),
                          AnimatedBuilder(
                            animation: _scanAnimation,
                            builder: (context, child) {
                              return CustomPaint(
                                size: const Size(140, 310),
                                painter: _BodySilhouettePainter(
                                  height: _height,
                                  weight: _weight,
                                  skinColor: skinTone['color'] as Color,
                                  scanLineY: _scanAnimation.value,
                                  bodyShape: _bodyShape,
                                  gender: _gender,
                                ),
                              );
                            },
                          ),
                          const Positioned(
                            bottom: 12,
                            child: Row(
                              children: [
                                Icon(Icons.center_focus_strong_rounded, color: AppColors.teal, size: 12),
                                SizedBox(width: 4),
                                Text(
                                  'محاكاة تفاعلية ذكية',
                                  style: TextStyle(color: Colors.white38, fontSize: 9, fontFamily: 'Cairo'),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),

                    // DNA Sizing details panel on the right
                    Expanded(
                      flex: 4,
                      child: Container(
                        padding: const EdgeInsets.all(16),
                        color: Colors.white.withValues(alpha: 0.01),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Text(
                              'تحليل البصمة الجسدية',
                              style: TextStyle(color: Colors.white54, fontSize: 10, fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(height: 12),
                            _buildInfoRow('كتلة الجسم BMI', bmi.toStringAsFixed(1), AppColors.teal),
                            _buildInfoRow('عرض الأكتاف', '${_shoulderWidth.toInt()} سم', Colors.white70),
                            _buildInfoRow('محيط الصدر', '${_chestCircum.toInt()} سم', Colors.white70),
                            _buildInfoRow('محيط الخصر', '${_waistCircum.toInt()} سم', Colors.white70),
                            _buildInfoRow('محيط الورك', '${_hipsCircum.toInt()} سم', Colors.white70),
                            _buildInfoRow('مقاس الحذاء', '${_shoeSize.toInt()} EUR', AppColors.orange),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // 2. Expandable Settings Sections (Apple-style Cupertino rows)
              _buildSectionTitle('تخصيص الهوية الجسدية وبصمة الأناقة'),
              const SizedBox(height: 10),

              _buildAccordionCard(
                title: 'المقاييس والخصائص الأساسية',
                icon: Icons.accessibility_new_rounded,
                color: AppColors.teal,
                child: Column(
                  children: [
                    // Gender selector
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('الجنس', style: TextStyle(fontFamily: 'Cairo', color: Colors.white70, fontSize: 12)),
                        Row(
                          children: [
                            _buildChoiceChip('ذكر', _gender == 'male', () {
                              setState(() => _gender = 'male');
                              _recalculateMetrics();
                            }),
                            const SizedBox(width: 8),
                            _buildChoiceChip('أنثى', _gender == 'female', () {
                              setState(() => _gender = 'female');
                              _recalculateMetrics();
                            }),
                          ],
                        ),
                      ],
                    ),
                    const Divider(color: Colors.white10, height: 24),

                    // Height Slider
                    _buildSliderRow('الطول', _height, 140, 210, 'سم', AppColors.teal, (v) {
                      setState(() => _height = v);
                      _recalculateMetrics();
                    }),
                    const Divider(color: Colors.white10, height: 24),

                    // Weight Slider
                    _buildSliderRow('الوزن', _weight, 40, 150, 'كجم', AppColors.orange, (v) {
                      setState(() => _weight = v);
                      _recalculateMetrics();
                    }),
                    const Divider(color: Colors.white10, height: 24),

                    // Age Slider
                    _buildSliderRow('العمر', _age, 15, 80, 'سنة', AppColors.purple, (v) {
                      setState(() => _age = v);
                    }),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              _buildAccordionCard(
                title: 'شكل وتفاصيل الهيكل الجسدي',
                icon: Icons.straighten_rounded,
                color: AppColors.orange,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('شكل الجسم التلقائي', style: TextStyle(fontFamily: 'Cairo', color: Colors.white54, fontSize: 11)),
                    const SizedBox(height: 8),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          _buildShapeChip('مستطيل', 'rectangle'),
                          _buildShapeChip('ساعة رملية', 'hourglass'),
                          _buildShapeChip('مثلث مقلوب', 'invertedTriangle'),
                          _buildShapeChip('كمثرى', 'pear'),
                          _buildShapeChip('بيضاوي', 'oval'),
                        ],
                      ),
                    ),
                    const Divider(color: Colors.white10, height: 24),

                    // Shoe size selector
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('مقاس الحذاء (EUR)', style: TextStyle(fontFamily: 'Cairo', color: Colors.white70, fontSize: 12)),
                        DropdownButton<double>(
                          value: _shoeSize,
                          dropdownColor: const Color(0xFF131729),
                          underline: const SizedBox(),
                          items: List.generate(15, (i) => 35.0 + i).map((size) {
                            return DropdownMenuItem<double>(
                              value: size,
                              child: Text('${size.toInt()}', style: const TextStyle(color: Colors.white, fontFamily: 'Cairo')),
                            );
                          }).toList(),
                          onChanged: (v) {
                            if (v != null) setState(() => _shoeSize = v);
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              _buildAccordionCard(
                title: 'الألوان والملامح البصرية الشخصية',
                icon: Icons.palette_outlined,
                color: AppColors.purple,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('درجة لون البشرة:', style: TextStyle(fontFamily: 'Cairo', color: Colors.white54, fontSize: 11)),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: List.generate(_skinTones.length, (index) {
                        final tone = _skinTones[index];
                        final isSelected = index == _selectedSkinIndex;
                        return GestureDetector(
                          onTap: () {
                            HapticFeedback.lightImpact();
                            setState(() => _selectedSkinIndex = index);
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: isSelected 
                                  ? (tone['color'] as Color).withValues(alpha: 0.2) 
                                  : Colors.white.withValues(alpha: 0.02),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: isSelected ? tone['color'] as Color : Colors.white12,
                                width: 1.5,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                CircleAvatar(radius: 6, backgroundColor: tone['color'] as Color),
                                const SizedBox(width: 6),
                                Text(
                                  tone['name'] as String,
                                  style: TextStyle(
                                    fontSize: 9.5,
                                    color: Colors.white,
                                    fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                                    fontFamily: 'Cairo',
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }),
                    ),
                    const Divider(color: Colors.white10, height: 24),

                    // Hair Color
                    _buildSpinnerRow('لون الشعر', _hairColor, ['black', 'brown', 'blonde', 'grey'], (v) {
                      setState(() => _hairColor = v);
                    }),
                    const Divider(color: Colors.white10, height: 24),

                    // Eye Color
                    _buildSpinnerRow('لون العين', _eyeColor, ['brown', 'black', 'green', 'blue'], (v) {
                      setState(() => _eyeColor = v);
                    }),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              _buildAccordionCard(
                title: 'التفضيلات الذوقية والمالية للملابس',
                icon: Icons.tune_rounded,
                color: Colors.pink,
                child: Column(
                  children: [
                    _buildSpinnerRow('أسلوب اللباس المفضل', _stylePreference, ['casual', 'formal', 'sporty', 'classic'], (v) {
                      setState(() => _stylePreference = v);
                    }),
                    const Divider(color: Colors.white10, height: 24),

                    _buildSpinnerRow('المناسبة المفضلة', _preferredOccasion, ['daily', 'work', 'travel', 'events'], (v) {
                      setState(() => _preferredOccasion = v);
                    }),
                    const Divider(color: Colors.white10, height: 24),

                    _buildSliderRow('حد الميزانية لكل قطعة', _budgetRange, 10, 200, 'د.أ', Colors.pink, (v) {
                      setState(() => _budgetRange = v);
                    }),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // 3. Fashion DNA Card (Aurora Style)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF2C1B4D), Color(0xFF1B2C4D)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppColors.purple.withValues(alpha: 0.3)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.auto_awesome_rounded, color: AppColors.teal, size: 20),
                        SizedBox(width: 8),
                        Text(
                          'بصمة الأناقة الشخصية (Style DNA)',
                          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontFamily: 'Cairo', fontSize: 13),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      skinTone['advice'] as String,
                      style: const TextStyle(color: Color(0xDDFFFFFF), fontSize: 11.5, fontFamily: 'Cairo', height: 1.5),
                    ),
                    const SizedBox(height: 12),
                    const Text('لوحة الألوان المتوافقة بالكامل:', style: TextStyle(color: Colors.white54, fontSize: 10, fontFamily: 'Cairo')),
                    const SizedBox(height: 8),
                    Row(
                      children: (skinTone['palette'] as List<Color>).map((color) {
                        return Container(
                          width: 28,
                          height: 28,
                          margin: const EdgeInsets.only(left: 8),
                          decoration: BoxDecoration(
                            color: color,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white24, width: 1),
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // 4. Cross-Brand Sizing Engine
              _buildSectionTitle('المقاس الذكي عبر الماركات'),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.02),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: Colors.white10),
                ),
                child: GridView.count(
                  crossAxisCount: 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  childAspectRatio: 2.2,
                  children: brandSizes.entries.map((entry) {
                    return Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.02),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(entry.key, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: AppColors.orange.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              entry.value,
                              style: const TextStyle(color: AppColors.orange, fontWeight: FontWeight.w900, fontSize: 13),
                            ),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 20),

              // Save button
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton.icon(
                  onPressed: _saveDNA,
                  icon: const Icon(Icons.check_circle_outline_rounded, color: Colors.white, size: 18),
                  label: const Text('اعتماد وحفظ بصمة الأناقة الذكية 💾', style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.teal,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                ),
              ),
              const SizedBox(height: 24),

              // 5. Recommended Outfits Bundle
              _buildSectionTitle('تنسيقات كاملة مقترحة لك'),
              const SizedBox(height: 12),
              SizedBox(
                height: 180,
                child: ListView.builder(
                  scrollDirection: Axis.horizontal,
                  itemCount: min(3, kStoreProducts.length),
                  itemBuilder: (ctx, index) {
                    final p = kStoreProducts[index];
                    return GestureDetector(
                      onTap: () {
                        HapticFeedback.mediumImpact();
                        context.push('/product/${p.id}');
                      },
                      child: Container(
                        width: 150,
                        margin: const EdgeInsets.only(left: 14),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.02),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: Colors.white10),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Container(
                                decoration: BoxDecoration(
                                  color: p.color.withValues(alpha: 0.08),
                                  borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
                                ),
                                child: Center(
                                  child: Icon(Icons.shopping_bag_rounded, size: 44, color: p.color),
                                ),
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.all(10),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    p.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11, fontFamily: 'Cairo', color: Colors.white70),
                                  ),
                                  const SizedBox(height: 4),
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        '${p.price.toStringAsFixed(1)} د.أ',
                                        style: const TextStyle(color: AppColors.teal, fontWeight: FontWeight.w800, fontSize: 10.5),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2.5),
                                        decoration: BoxDecoration(
                                          color: AppColors.orange.withValues(alpha: 0.1),
                                          borderRadius: BorderRadius.circular(6),
                                        ),
                                        child: Text(
                                          brandSizes['Zara'] ?? 'M',
                                          style: const TextStyle(color: AppColors.orange, fontSize: 8.5, fontWeight: FontWeight.bold),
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
                  },
                ),
              ),
              const SizedBox(height: 30),
            ],
          ),
        ),
      ),
    );
  }

  // --- Helper Widgets Builders ---
  Widget _buildSectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Text(
        title,
        style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w800, fontSize: 13, fontFamily: 'Cairo'),
      ),
    );
  }

  Widget _buildInfoRow(String title, String val, Color valColor) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(title, style: const TextStyle(color: Colors.white38, fontSize: 11, fontFamily: 'Cairo')),
          Text(val, style: TextStyle(color: valColor, fontWeight: FontWeight.bold, fontSize: 12)),
        ],
      ),
    );
  }

  Widget _buildChoiceChip(String label, bool active, VoidCallback onTap) {
    return GestureDetector(
      onTap: () {
        HapticFeedback.lightImpact();
        onTap();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: active ? AppColors.teal.withValues(alpha: 0.2) : Colors.white.withValues(alpha: 0.02),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: active ? AppColors.teal : Colors.white10),
        ),
        child: Text(
          label,
          style: TextStyle(color: active ? AppColors.teal : Colors.white70, fontSize: 11, fontWeight: FontWeight.bold, fontFamily: 'Cairo'),
        ),
      ),
    );
  }

  Widget _buildShapeChip(String label, String shapeKey) {
    final active = _bodyShape == shapeKey;
    return GestureDetector(
      onTap: () {
        HapticFeedback.lightImpact();
        setState(() => _bodyShape = shapeKey);
        _recalculateMetrics();
      },
      child: Container(
        margin: const EdgeInsets.only(left: 8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: active ? AppColors.orange.withValues(alpha: 0.2) : Colors.white.withValues(alpha: 0.02),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: active ? AppColors.orange : Colors.white10),
        ),
        child: Text(
          label,
          style: TextStyle(color: active ? AppColors.orange : Colors.white70, fontSize: 11, fontWeight: FontWeight.bold, fontFamily: 'Cairo'),
        ),
      ),
    );
  }

  Widget _buildSliderRow(String label, double val, double minVal, double maxVal, String suffix, Color color, ValueChanged<double> onChanged) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: const TextStyle(color: Colors.white70, fontSize: 12, fontFamily: 'Cairo')),
            Text('${val.toInt()} $suffix', style: TextStyle(color: color, fontWeight: FontWeight.bold)),
          ],
        ),
        Slider(
          value: val,
          min: minVal,
          max: maxVal,
          activeColor: color,
          inactiveColor: Colors.white12,
          onChanged: onChanged,
        ),
      ],
    );
  }

  Widget _buildSpinnerRow(String label, String value, List<String> options, ValueChanged<String> onChanged) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: const TextStyle(color: Colors.white70, fontSize: 12, fontFamily: 'Cairo')),
        DropdownButton<String>(
          value: value,
          dropdownColor: const Color(0xFF131729),
          underline: const SizedBox(),
          items: options.map((opt) {
            return DropdownMenuItem<String>(
              value: opt,
              child: Text(opt, style: const TextStyle(color: Colors.white, fontFamily: 'Cairo', fontSize: 12)),
            );
          }).toList(),
          onChanged: (v) {
            if (v != null) {
              HapticFeedback.lightImpact();
              onChanged(v);
            }
          },
        ),
      ],
    );
  }

  Widget _buildAccordionCard({required String title, required IconData icon, required Color color, required Widget child}) {
    return Theme(
      data: ThemeData.dark().copyWith(
        dividerColor: Colors.transparent,
      ),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.02),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
        ),
        child: ExpansionTile(
          leading: Icon(icon, color: color, size: 20),
          title: Text(title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12, fontFamily: 'Cairo')),
          childrenPadding: const EdgeInsets.all(16),
          children: [child],
        ),
      ),
    );
  }
}

// Custom Painter to render a realistic, dynamic body silhouette matching user metrics & body shapes
class _BodySilhouettePainter extends CustomPainter {
  final double height;
  final double weight;
  final Color skinColor;
  final double scanLineY;
  final String bodyShape;
  final String gender;

  _BodySilhouettePainter({
    required this.height,
    required this.weight,
    required this.skinColor,
    required this.scanLineY,
    required this.bodyShape,
    required this.gender,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);

    final bmi = weight / ((height / 100) * (height / 100));
    final widthFactor = (bmi / 22.0).clamp(0.7, 1.4); 
    final heightFactor = (height / 175.0).clamp(0.85, 1.15);

    // Custom neon paint setup
    final fillPaint = Paint()
      ..color = skinColor.withValues(alpha: 0.15)
      ..style = PaintingStyle.fill;

    final outlinePaint = Paint()
      ..color = skinColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2;

    final scanGlowPaint = Paint()
      ..color = AppColors.teal.withValues(alpha: 0.8)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5;

    final path = Path();

    // Body segments dimensions scaled dynamically
    final headRadius = (gender == 'male' ? 22.0 : 20.0) * heightFactor;
    final neckHeight = 11.0 * heightFactor;
    final torsoHeight = 72.0 * heightFactor;
    final legHeight = 92.0 * heightFactor;
    final legWidth = (gender == 'male' ? 14.0 : 12.0) * widthFactor;

    // Body Shape customization variables
    double shoulderWidth = 45.0 * widthFactor;
    double waistWidth = 32.0 * widthFactor;
    double hipsWidth = 40.0 * widthFactor;

    switch (bodyShape) {
      case 'hourglass':
        shoulderWidth = 46.0 * widthFactor;
        waistWidth = 24.0 * widthFactor;
        hipsWidth = 46.0 * widthFactor;
        break;
      case 'rectangle':
        shoulderWidth = 42.0 * widthFactor;
        waistWidth = 36.0 * widthFactor;
        hipsWidth = 42.0 * widthFactor;
        break;
      case 'invertedTriangle':
        shoulderWidth = 52.0 * widthFactor;
        waistWidth = 30.0 * widthFactor;
        hipsWidth = 34.0 * widthFactor;
        break;
      case 'pear':
        shoulderWidth = 36.0 * widthFactor;
        waistWidth = 28.0 * widthFactor;
        hipsWidth = 48.0 * widthFactor;
        break;
      case 'oval':
        shoulderWidth = 40.0 * widthFactor;
        waistWidth = 44.0 * widthFactor;
        hipsWidth = 40.0 * widthFactor;
        break;
    }

    // Gender adaptations
    if (gender == 'female' && bodyShape == 'rectangle') {
      // Naturally slightly more hourglass than males
      waistWidth -= 2.0;
      hipsWidth += 2.0;
    }

    // Define points of head
    final headCenter = Offset(center.dx, center.dy - 110 * heightFactor);

    // Head circle path
    path.addOval(Rect.fromCircle(center: headCenter, radius: headRadius));

    // Neck start
    final neckLeft = Offset(center.dx - 8, headCenter.dy + headRadius);
    final neckRight = Offset(center.dx + 8, headCenter.dy + headRadius);
    final shoulderLeft = Offset(center.dx - shoulderWidth, neckLeft.dy + neckHeight);
    final shoulderRight = Offset(center.dx + shoulderWidth, neckRight.dy + neckHeight);

    final waistLeft = Offset(center.dx - waistWidth, shoulderLeft.dy + torsoHeight * 0.6);
    final waistRight = Offset(center.dx + waistWidth, shoulderRight.dy + torsoHeight * 0.6);

    final hipLeft = Offset(center.dx - hipsWidth, shoulderLeft.dy + torsoHeight);
    final hipRight = Offset(center.dx + hipsWidth, shoulderRight.dy + torsoHeight);

    final footLeft = Offset(center.dx - hipsWidth * 0.6, hipLeft.dy + legHeight);
    final footRight = Offset(center.dx + hipsWidth * 0.6, hipRight.dy + legHeight);

    final groin = Offset(center.dx, hipLeft.dy + 15 * heightFactor);

    // Outer contour path compilation
    path.moveTo(neckLeft.dx, neckLeft.dy);
    path.lineTo(shoulderLeft.dx, shoulderLeft.dy); // Shoulder left
    path.quadraticBezierTo(
      center.dx - shoulderWidth * 1.1, shoulderLeft.dy + torsoHeight * 0.3,
      waistLeft.dx, waistLeft.dy, // Waist left
    );
    path.quadraticBezierTo(
      center.dx - hipsWidth * 1.05, hipLeft.dy - torsoHeight * 0.15,
      hipLeft.dx, hipLeft.dy, // Hip left
    );
    path.lineTo(center.dx - legWidth * 1.3, hipLeft.dy + legHeight * 0.5); // Leg outer left
    path.lineTo(footLeft.dx, footLeft.dy); // Foot left
    path.lineTo(center.dx - legWidth * 0.3, footLeft.dy); // Inner ankle left
    path.lineTo(groin.dx, groin.dy); // Groin
    path.lineTo(center.dx + legWidth * 0.3, footRight.dy); // Inner ankle right
    path.lineTo(footRight.dx, footRight.dy); // Foot right
    path.lineTo(center.dx + legWidth * 1.3, hipRight.dy + legHeight * 0.5); // Leg outer right
    path.lineTo(hipRight.dx, hipRight.dy); // Hip right
    path.quadraticBezierTo(
      center.dx + hipsWidth * 1.05, hipRight.dy - torsoHeight * 0.15,
      waistRight.dx, waistRight.dy, // Waist right
    );
    path.quadraticBezierTo(
      center.dx + shoulderWidth * 1.1, shoulderRight.dy + torsoHeight * 0.3,
      shoulderRight.dx, shoulderRight.dy, // Shoulder right
    );
    path.lineTo(neckRight.dx, neckRight.dy);
    path.close();

    // Draw the body silhouette
    canvas.drawPath(path, fillPaint);
    canvas.drawPath(path, outlinePaint);

    // Draw tech scan line overlay
    final scanY = headCenter.dy - headRadius + (size.height * 0.8 * scanLineY);
    canvas.drawLine(
      Offset(center.dx - shoulderWidth * 1.4, scanY),
      Offset(center.dx + shoulderWidth * 1.4, scanY),
      scanGlowPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _BodySilhouettePainter oldDelegate) {
    return oldDelegate.height != height ||
        oldDelegate.weight != weight ||
        oldDelegate.skinColor != skinColor ||
        oldDelegate.scanLineY != scanLineY ||
        oldDelegate.bodyShape != bodyShape ||
        oldDelegate.gender != gender;
  }
}
