import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shoofha/core/theme/app_colors.dart';
import 'package:shoofha/core/api/store_api.dart';
import 'package:shoofha/core/api/api_client.dart';
import 'package:shoofha/features/auth/application/auth_notifier.dart';
import 'package:shoofha/core/localization/app_localizations.dart';

class StoreSetupScreen extends StatefulWidget {
  const StoreSetupScreen({super.key});
  @override
  State<StoreSetupScreen> createState() => _StoreSetupScreenState();
}

class _StoreSetupScreenState extends State<StoreSetupScreen>
    with TickerProviderStateMixin {
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _latCtrl = TextEditingController();
  final _lngCtrl = TextEditingController();
  final _nameFocus = FocusNode();
  final _phoneFocus = FocusNode();
  final _descFocus = FocusNode();

  String? _selectedCategory;
  double? _latitude;
  double? _longitude;
  String? _locationLabel;
  bool _loading = false;
  String? _error;
  int _step = 0; // 0 = info, 1 = category, 2 = location

  late final AnimationController _bgCtrl;
  late final AnimationController _formCtrl;
  late final AnimationController _logoCtrl;
  late final Animation<double> _logoScale, _logoOp;

  static const _categories = <(String, String, IconData, Color)>[
    ('fashion', 'موضة وأزياء', Icons.checkroom_rounded, Color(0xFF880E4F)),
    ('food', 'طعام ومشروبات', Icons.restaurant_rounded, Color(0xFFBF360C)),
    ('tech', 'إلكترونيات', Icons.devices_other_rounded, AppColors.navy),
    ('beauty', 'جمال وعناية', Icons.brush_rounded, AppColors.purple),
    ('furniture', 'أثاث ومفروشات', Icons.chair_rounded, Color(0xFF5D4037)),
    ('gifts', 'هدايا ومناسبات', Icons.card_giftcard_rounded, Color(0xFF3D155F)),
    ('education', 'تعليم وتدريب', Icons.school_rounded, Color(0xFF1565C0)),
    ('health', 'صحة وطب', Icons.local_hospital_rounded, Color(0xFFC62828)),
    ('tourism', 'سياحة وسفر', Icons.flight_rounded, Color(0xFF00838F)),
    ('services', 'خدمات', Icons.build_rounded, Color(0xFF4E342E)),
    ('sports', 'رياضة ولياقة', Icons.fitness_center_rounded, Color(0xFF2E7D32)),
    ('automotive', 'سيارات ومركبات', Icons.directions_car_rounded, Color(0xFF37474F)),
    ('kids', 'أطفال وأمومة', Icons.child_care_rounded, Color(0xFFAD1457)),
    ('realestate', 'عقارات', Icons.apartment_rounded, Color(0xFF455A64)),
    ('pets', 'حيوانات أليفة', Icons.pets_rounded, Color(0xFF6A1B9A)),
    ('digital', 'خدمات رقمية', Icons.computer_rounded, Color(0xFF0277BD)),
    ('books', 'كتب وقرطاسية', Icons.menu_book_rounded, Color(0xFF2E7D32)),
    ('handmade', 'صناعة يدوية وحرف', Icons.gesture_rounded, Color(0xFFE65100)),
    ('appliances', 'أجهزة منزلية', Icons.kitchen_rounded, Color(0xFF558B2F)),
    ('grocery', 'سوبرماركت وبقالة', Icons.local_grocery_store_rounded, Color(0xFF00695C)),
  ];

  bool get _canSubmit =>
      _nameCtrl.text.trim().isNotEmpty &&
      _phoneCtrl.text.trim().isNotEmpty &&
      _selectedCategory != null &&
      !_loading;

  @override
  void initState() {
    super.initState();
    _nameCtrl.addListener(_rebuild);
    _phoneCtrl.addListener(_rebuild);

    _bgCtrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 8),
    )..repeat(reverse: true);

    _logoCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
    _logoScale = Tween<double>(begin: 0.7, end: 1.0).animate(
      CurvedAnimation(parent: _logoCtrl, curve: Curves.easeOutBack),
    );
    _logoOp = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _logoCtrl,
        curve: const Interval(0.0, 0.6, curve: Curves.easeOut),
      ),
    );

    _formCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );

    _startEntrance();
  }

  void _rebuild() => setState(() {});

  Future<void> _startEntrance() async {
    await Future<void>.delayed(const Duration(milliseconds: 200));
    if (!mounted) return;
    _logoCtrl.forward();
    await Future<void>.delayed(const Duration(milliseconds: 400));
    if (!mounted) return;
    _formCtrl.forward();
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _descCtrl.dispose();
    _latCtrl.dispose();
    _lngCtrl.dispose();
    _nameFocus.dispose();
    _phoneFocus.dispose();
    _descFocus.dispose();
    _bgCtrl.dispose();
    _logoCtrl.dispose();
    _formCtrl.dispose();
    super.dispose();
  }

  Future<void> _onSubmit() async {
    if (!_canSubmit) return;
    // Defense in depth: even if a guest somehow lands on this screen
    // (deep link, hot-reload bug, etc.), block the actual submit. Real
    // accounts are required so the resulting store can carry KYC docs,
    // FCM push tokens, and Stripe payout details.
    if (authNotifier.user?.isGuest == true) {
      setState(() => _error = 'يجب تسجيل الدخول بحساب حقيقي أولاً');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      await StoreApi.createStore(
        name: _nameCtrl.text.trim(),
        category: _selectedCategory!,
        description: _descCtrl.text.trim().isNotEmpty ? _descCtrl.text.trim() : null,
        phone: _phoneCtrl.text.trim(),
        latitude: _latitude,
        longitude: _longitude,
      );

      // The backend promotes the owner user → merchant on store creation.
      // Pull the authoritative role so the app (router + shell tabs) reflects
      // merchant status immediately instead of waiting for the next restart.
      await authNotifier.refreshFromBackend();
      authNotifier.completeStoreSetup();
      HapticFeedback.heavyImpact();
      // Send the user to the verification wizard so they can upload KYC
      // docs right away while motivation is high. The user is now a
      // merchant (role promoted on store creation); the store's own
      // verification_status stays "draft" until KYC is submitted and an
      // admin approves it before it can appear publicly / take orders.
      if (mounted) context.go('/store-verification');
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
      HapticFeedback.mediumImpact();
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'حدث خطأ في الاتصال');
      HapticFeedback.mediumImpact();
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _nextStep() {
    if (_step == 0) {
      if (_nameCtrl.text.trim().isEmpty || _phoneCtrl.text.trim().isEmpty) {
        setState(() => _error = 'أدخل اسم المتجر ورقم الهاتف');
        return;
      }
      setState(() {
        _error = null;
        _step = 1;
      });
      _formCtrl.forward(from: 0.0);
      HapticFeedback.selectionClick();
    } else if (_step == 1) {
      if (_selectedCategory == null) {
        setState(() => _error = 'اختر تصنيف متجرك');
        return;
      }
      setState(() {
        _error = null;
        _step = 2;
      });
      _formCtrl.forward(from: 0.0);
      HapticFeedback.selectionClick();
    }
  }

  void _prevStep() {
    if (_step > 0) {
      setState(() {
        _step -= 1;
        _error = null;
      });
      _formCtrl.forward(from: 0.0);
      HapticFeedback.selectionClick();
    }
  }

  Animation<double> _staggerOp(int i, int total) {
    final s = (i / total) * 0.5;
    final e = (s + 0.5).clamp(0.0, 1.0);
    return Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _formCtrl, curve: Interval(s, e, curve: Curves.easeOut)),
    );
  }

  Animation<Offset> _staggerSlide(int i, int total) {
    final s = (i / total) * 0.5;
    final e = (s + 0.5).clamp(0.0, 1.0);
    return Tween<Offset>(begin: const Offset(0, 0.06), end: Offset.zero).animate(
      CurvedAnimation(parent: _formCtrl, curve: Interval(s, e, curve: Curves.easeOutCubic)),
    );
  }

  Widget _stag(int i, int t, {required Widget child}) => AnimatedBuilder(
    animation: _formCtrl,
    builder: (_, _) => SlideTransition(
      position: _staggerSlide(i, t),
      child: FadeTransition(opacity: _staggerOp(i, t), child: child),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isLight = theme.brightness == Brightness.light;
    final size = MediaQuery.sizeOf(context);
    final w = size.width;
    final h = size.height;

    return Directionality(
      textDirection: AppLocalizations.of(context).isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        // Transparent AppBar gives the user a way out (back arrow) if they
        // opened this by mistake from Profile → "افتح متجرك". Without it
        // the only way out was hardware back, which doesn't work on iOS.
        // extendBodyBehindAppBar=true keeps the animated background visible.
        extendBodyBehindAppBar: true,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          surfaceTintColor: Colors.transparent,
          systemOverlayStyle: theme.brightness == Brightness.dark
              ? SystemUiOverlayStyle.light
              : SystemUiOverlayStyle.dark,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_rounded),
            tooltip: 'رجوع',
            onPressed: () {
              if (context.canPop()) {
                context.pop();
              } else {
                context.go('/app');
              }
            },
          ),
        ),
        body: Stack(
          children: [
            Positioned.fill(
              child: AnimatedBuilder(
                animation: _bgCtrl,
                builder: (_, _) => CustomPaint(
                  painter: _SetupBgPainter(
                    progress: _bgCtrl.value,
                    brightness: theme.brightness,
                  ),
                ),
              ),
            ),
            SafeArea(
              child: Column(
                children: [
                  // Step indicator
                  Padding(
                    padding: EdgeInsets.fromLTRB(w * 0.07, h * 0.02, w * 0.07, 0),
                    child: _stag(0, 6, child: _StepIndicator(step: _step, w: w, h: h)),
                  ),

                  Expanded(
                    child: SingleChildScrollView(
                      padding: EdgeInsets.symmetric(horizontal: w * 0.07),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(height: h * 0.03),

                          // Logo
                          Center(
                            child: FadeTransition(
                              opacity: _logoOp,
                              child: ScaleTransition(
                                scale: _logoScale,
                                child: Container(
                                  width: h * 0.085,
                                  height: h * 0.085,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: isLight ? Colors.white : cs.surface,
                                    boxShadow: [
                                      BoxShadow(
                                        color: AppColors.navy.withValues(alpha: isLight ? 0.12 : 0.4),
                                        blurRadius: h * 0.04,
                                        offset: Offset(0, h * 0.015),
                                      ),
                                    ],
                                  ),
                                  child: Icon(
                                    Icons.store_rounded,
                                    color: AppColors.teal,
                                    size: h * 0.04,
                                  ),
                                ),
                              ),
                            ),
                          ),

                          SizedBox(height: h * 0.025),

                          _stag(1, 6, child: Text(
                            _step == 0 ? 'بيانات متجرك' : _step == 1 ? 'تصنيف متجرك' : 'موقع متجرك',
                            style: theme.textTheme.headlineMedium?.copyWith(
                              fontWeight: FontWeight.w900,
                              letterSpacing: -0.5,
                            ),
                          )),
                          SizedBox(height: h * 0.006),
                          _stag(1, 6, child: Text(
                            _step == 0
                                ? 'أدخل معلومات متجرك الأساسية'
                                : _step == 1
                                    ? 'اختر التصنيف المناسب لمتجرك'
                                    : 'حدد موقع متجرك على الخريطة (اختياري)',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: cs.onSurface.withValues(alpha: 0.5),
                            ),
                          )),

                          SizedBox(height: h * 0.03),

                          // Step content
                          if (_step == 0) ..._buildInfoStep(theme, cs, isLight, w, h),
                          if (_step == 1) ..._buildCategoryStep(theme, cs, isLight, w, h),
                          if (_step == 2) ..._buildLocationStep(theme, cs, isLight, w, h),

                          // Error
                          if (_error != null) ...[
                            SizedBox(height: h * 0.015),
                            _stag(5, 6, child: Container(
                              width: double.infinity,
                              padding: EdgeInsets.symmetric(horizontal: w * 0.04, vertical: h * 0.012),
                              decoration: BoxDecoration(
                                color: cs.error.withValues(alpha: 0.08),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: cs.error.withValues(alpha: 0.2)),
                              ),
                              child: Row(
                                children: [
                                  Icon(Icons.error_outline, color: cs.error, size: h * 0.022),
                                  SizedBox(width: w * 0.02),
                                  Expanded(child: Text(_error!, style: theme.textTheme.bodySmall?.copyWith(
                                    color: cs.error, fontWeight: FontWeight.w600,
                                  ))),
                                ],
                              ),
                            )),
                          ],

                          SizedBox(height: h * 0.04),
                        ],
                      ),
                    ),
                  ),

                  // Bottom buttons
                  Padding(
                    padding: EdgeInsets.fromLTRB(w * 0.07, 0, w * 0.07, h * 0.025),
                    child: Row(
                      children: [
                        if (_step > 0)
                          Expanded(
                            flex: 1,
                            child: GestureDetector(
                              onTap: _prevStep,
                              child: Container(
                                height: h * 0.06,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(h * 0.016),
                                  border: Border.all(color: AppColors.navy.withValues(alpha: 0.2)),
                                ),
                                child: Center(child: Text(
                                  'رجوع',
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    color: AppColors.navy,
                                    fontWeight: FontWeight.w700,
                                  ),
                                )),
                              ),
                            ),
                          ),
                        if (_step > 0) SizedBox(width: w * 0.03),
                        Expanded(
                          flex: 2,
                          child: GestureDetector(
                            onTap: _step < 2 ? _nextStep : _onSubmit,
                            child: AnimatedOpacity(
                              duration: const Duration(milliseconds: 200),
                              opacity: _step < 2 ? 1.0 : (_canSubmit ? 1.0 : 0.5),
                              child: Container(
                                height: h * 0.06,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(h * 0.016),
                                  gradient: const LinearGradient(
                                    colors: [AppColors.navy, AppColors.purple],
                                    begin: Alignment.centerRight,
                                    end: Alignment.centerLeft,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: AppColors.navy.withValues(alpha: 0.3),
                                      blurRadius: h * 0.02,
                                      offset: Offset(0, h * 0.008),
                                    ),
                                  ],
                                ),
                                child: Center(
                                  child: _loading
                                      ? SizedBox(
                                          width: h * 0.025,
                                          height: h * 0.025,
                                          child: const CircularProgressIndicator(
                                            color: Colors.white,
                                            strokeWidth: 2.5,
                                          ),
                                        )
                                      : Text(
                                          _step < 2 ? 'التالي' : 'إنشاء المتجر',
                                          style: theme.textTheme.titleSmall?.copyWith(
                                            color: Colors.white,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildInfoStep(ThemeData theme, ColorScheme cs, bool isLight, double w, double h) {
    return [
      _stag(2, 6, child: _buildField(
        controller: _nameCtrl,
        focusNode: _nameFocus,
        label: 'اسم المتجر',
        icon: Icons.store_rounded,
        onSubmit: () => _phoneFocus.requestFocus(),
      )),
      SizedBox(height: h * 0.018),
      _stag(3, 6, child: _buildField(
        controller: _phoneCtrl,
        focusNode: _phoneFocus,
        label: 'رقم الهاتف',
        icon: Icons.phone_rounded,
        keyboard: TextInputType.phone,
        onSubmit: () => _descFocus.requestFocus(),
      )),
      SizedBox(height: h * 0.018),
      _stag(4, 6, child: _buildField(
        controller: _descCtrl,
        focusNode: _descFocus,
        label: 'وصف المتجر (اختياري)',
        icon: Icons.description_rounded,
        maxLines: 3,
      )),
    ];
  }

  List<Widget> _buildCategoryStep(ThemeData theme, ColorScheme cs, bool isLight, double w, double h) {
    return [
      _stag(2, 6, child: GridView.count(
        crossAxisCount: 2,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        crossAxisSpacing: w * 0.03,
        mainAxisSpacing: h * 0.012,
        childAspectRatio: 1.6,
        children: _categories.map((cat) {
          final selected = _selectedCategory == cat.$1;
          return GestureDetector(
            onTap: () {
              HapticFeedback.selectionClick();
              setState(() => _selectedCategory = cat.$1);
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              decoration: BoxDecoration(
                color: selected ? cat.$4.withValues(alpha: 0.12) : (isLight
                    ? cs.surfaceContainerHighest.withValues(alpha: 0.35)
                    : cs.surfaceContainerHighest.withValues(alpha: 0.12)),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: selected ? cat.$4 : cs.outline.withValues(alpha: 0.1),
                  width: selected ? 2 : 1,
                ),
              ),
              padding: EdgeInsets.all(w * 0.035),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    cat.$3,
                    color: selected ? cat.$4 : cs.onSurface.withValues(alpha: 0.5),
                    size: h * 0.032,
                  ),
                  SizedBox(height: h * 0.008),
                  Text(
                    cat.$2,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: selected ? cat.$4 : cs.onSurface.withValues(alpha: 0.7),
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          );
        }).toList(),
      )),
    ];
  }

  List<Widget> _buildLocationStep(ThemeData theme, ColorScheme cs, bool isLight, double w, double h) {
    return [
      // Map placeholder with tap to set location
      _stag(2, 6, child: GestureDetector(
        onTap: () => _openLocationPicker(context),
        child: Container(
          width: double.infinity,
          height: h * 0.28,
          decoration: BoxDecoration(
            color: isLight
                ? cs.surfaceContainerHighest.withValues(alpha: 0.35)
                : cs.surfaceContainerHighest.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: cs.outline.withValues(alpha: 0.1)),
          ),
          child: _latitude != null
              ? ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Image.network(
                        'https://static-maps.yandex.ru/1.x/?ll=$_longitude,$_latitude&z=14&l=map&size=650,250&pt=$_longitude,$_latitude,pm2rdm',
                        fit: BoxFit.cover,
                        loadingBuilder: (context, child, progress) {
                          if (progress == null) return child;
                          return const Center(child: CircularProgressIndicator(color: AppColors.teal));
                        },
                        errorBuilder: (context, error, stackTrace) => const Center(child: Icon(Icons.map)),
                      ),
                      Container(
                        color: Colors.black.withValues(alpha: 0.15),
                      ),
                      Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.7),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                _locationLabel ?? '${_latitude!.toStringAsFixed(4)}, ${_longitude!.toStringAsFixed(4)}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: AppColors.teal,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: const Text(
                                'اضغط لتغيير الموقع',
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  color: Colors.white,
                                  fontSize: 11,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Positioned(
                        top: h * 0.01,
                        left: w * 0.03,
                        child: GestureDetector(
                          onTap: () => setState(() {
                            _latitude = null;
                            _longitude = null;
                            _locationLabel = null;
                          }),
                          child: Container(
                            padding: const EdgeInsets.all(4),
                            decoration: const BoxDecoration(
                              color: Colors.redAccent,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.close_rounded, color: Colors.white, size: 16),
                          ),
                        ),
                      ),
                    ],
                  ),
                )
              : Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      padding: EdgeInsets.all(w * 0.04),
                      decoration: BoxDecoration(
                        color: AppColors.teal.withValues(alpha: 0.1),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(Icons.map_rounded, color: AppColors.teal, size: h * 0.04),
                    ),
                    SizedBox(height: h * 0.015),
                    Text(
                      'اضغط لتحديد موقع متجرك',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: AppColors.navy,
                      ),
                    ),
                    SizedBox(height: h * 0.005),
                    Text(
                      'يمكنك تخطي هذه الخطوة',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.greyText,
                      ),
                    ),
                  ],
                ),
        ),
      )),
      SizedBox(height: h * 0.02),

      // Summary
      _stag(3, 6, child: Container(
        width: double.infinity,
        padding: EdgeInsets.all(w * 0.04),
        decoration: BoxDecoration(
          color: AppColors.navy.withValues(alpha: 0.04),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.navy.withValues(alpha: 0.08)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('ملخص المتجر', style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w800, color: AppColors.navy,
            )),
            SizedBox(height: h * 0.01),
            _summaryRow(Icons.store_rounded, 'الاسم', _nameCtrl.text, h),
            _summaryRow(Icons.phone_rounded, 'الهاتف', _phoneCtrl.text, h),
            _summaryRow(Icons.category_rounded, 'التصنيف',
                _categories.where((c) => c.$1 == _selectedCategory).firstOrNull?.$2 ?? '', h),
            if (_latitude != null)
              _summaryRow(Icons.location_on_rounded, 'الموقع', _locationLabel ?? 'تم التحديد', h),
          ],
        ),
      )),
    ];
  }

  Widget _summaryRow(IconData icon, String label, String value, double h) {
    return Padding(
      padding: EdgeInsets.only(bottom: h * 0.006),
      child: Row(
        children: [
          Icon(icon, size: h * 0.018, color: AppColors.teal),
          SizedBox(width: h * 0.008),
          Text('$label: ', style: TextStyle(
            fontSize: h * 0.014, color: AppColors.greyText, fontWeight: FontWeight.w500,
          )),
          Expanded(child: Text(value, style: TextStyle(
            fontSize: h * 0.014, color: AppColors.navy, fontWeight: FontWeight.w600,
          ))),
        ],
      ),
    );
  }

  Future<void> _getCurrentLocation(StateSetter setSheetState, Function(double, double) onUpdate) async {
    bool serviceEnabled;
    LocationPermission permission;

    serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('خدمة الموقع غير مفعلة، يرجى تفعيلها من إعدادات الهاتف')),
        );
      }
      return;
    }

    permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('لم يتم السماح بالوصول لموقع الهاتف الحالي')),
          );
        }
        return;
      }
    }
    
    if (permission == LocationPermission.deniedForever) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('صلاحيات الموقع مرفوضة دائماً، يرجى السماح بها من إعدادات التطبيق')),
        );
      }
      return;
    }

    try {
      Position position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      );
      setSheetState(() {
        _latCtrl.text = position.latitude.toStringAsFixed(6);
        _lngCtrl.text = position.longitude.toStringAsFixed(6);
        onUpdate(position.latitude, position.longitude);
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('فشل تحديد الموقع تلقائياً: $e')),
        );
      }
    }
  }

  void _openLocationPicker(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final h = MediaQuery.sizeOf(context).height;
    final w = MediaQuery.sizeOf(context).width;

    double lat = _latitude ?? 31.9454;
    double lng = _longitude ?? 35.9284;

    _latCtrl.text = lat.toStringAsFixed(6);
    _lngCtrl.text = lng.toStringAsFixed(6);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return StatefulBuilder(builder: (ctx, setSheetState) {
          return Container(
            height: h * 0.75,
            decoration: BoxDecoration(
              color: cs.surface,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            ),
            child: Column(
              children: [
                SizedBox(height: h * 0.01),
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: cs.outline.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                SizedBox(height: h * 0.02),
                Text('حدد موقع متجرك', style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800, color: AppColors.navy,
                )),
                SizedBox(height: h * 0.015),

                // Button to get current location
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: w * 0.06),
                  child: SizedBox(
                    width: double.infinity,
                    height: h * 0.05,
                    child: OutlinedButton.icon(
                      onPressed: () => _getCurrentLocation(setSheetState, (newLat, newLng) {
                        lat = newLat;
                        lng = newLng;
                      }),
                      icon: const Icon(Icons.my_location_rounded, color: AppColors.teal),
                      label: const Text(
                        'استخدم موقعي الحالي',
                        style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.teal),
                      ),
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: AppColors.teal),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                  ),
                ),
                SizedBox(height: h * 0.015),

                // Lat/Lng inputs
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: w * 0.06),
                  child: Row(
                    children: [
                      Expanded(child: TextField(
                        keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                        textDirection: TextDirection.ltr,
                        decoration: InputDecoration(
                          labelText: 'خط العرض',
                          labelStyle: TextStyle(fontSize: h * 0.014),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                          contentPadding: EdgeInsets.symmetric(horizontal: w * 0.03, vertical: h * 0.012),
                        ),
                        controller: _latCtrl,
                        onChanged: (v) {
                          final parsed = double.tryParse(v);
                          if (parsed != null) {
                            setSheetState(() => lat = parsed);
                          }
                        },
                      )),
                      SizedBox(width: w * 0.03),
                      Expanded(child: TextField(
                        keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                        textDirection: TextDirection.ltr,
                        decoration: InputDecoration(
                          labelText: 'خط الطول',
                          labelStyle: TextStyle(fontSize: h * 0.014),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                          contentPadding: EdgeInsets.symmetric(horizontal: w * 0.03, vertical: h * 0.012),
                        ),
                        controller: _lngCtrl,
                        onChanged: (v) {
                          final parsed = double.tryParse(v);
                          if (parsed != null) {
                            setSheetState(() => lng = parsed);
                          }
                        },
                      )),
                    ],
                  ),
                ),
                SizedBox(height: h * 0.015),

                // Map preview placeholder
                Expanded(
                  child: Container(
                    margin: EdgeInsets.symmetric(horizontal: w * 0.06),
                    decoration: BoxDecoration(
                      color: AppColors.navy.withValues(alpha: 0.05),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppColors.navy.withValues(alpha: 0.1)),
                    ),
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(16),
                          child: Image.network(
                            'https://static-maps.yandex.ru/1.x/?ll=$lng,$lat&z=15&l=map&size=650,450&pt=$lng,$lat,pm2rdm',
                            fit: BoxFit.cover,
                            width: double.infinity,
                            height: double.infinity,
                            loadingBuilder: (context, child, progress) {
                              if (progress == null) return child;
                              return const Center(
                                child: CircularProgressIndicator(color: AppColors.teal),
                              );
                            },
                            errorBuilder: (context, error, stackTrace) {
                              return Center(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(Icons.map_outlined, color: AppColors.navy.withValues(alpha: 0.3), size: 48),
                                    const SizedBox(height: 8),
                                    const Text(
                                      'تعذر تحميل الخريطة',
                                      style: TextStyle(color: AppColors.greyText, fontSize: 13),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                        ),
                        Positioned(
                          bottom: 12,
                          child: Container(
                            padding: EdgeInsets.symmetric(horizontal: w * 0.04, vertical: h * 0.008),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.75),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              '${lat.toStringAsFixed(6)}, ${lng.toStringAsFixed(6)}',
                              style: TextStyle(
                                fontSize: h * 0.014,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                SizedBox(height: h * 0.015),
                Padding(
                  padding: EdgeInsets.fromLTRB(w * 0.06, 0, w * 0.06, h * 0.025),
                  child: SizedBox(
                    width: double.infinity,
                    height: h * 0.055,
                    child: FilledButton.icon(
                      onPressed: () {
                        setState(() {
                          _latitude = lat;
                          _longitude = lng;
                          _locationLabel = '${lat.toStringAsFixed(6)}, ${lng.toStringAsFixed(6)}';
                        });
                        Navigator.of(ctx).pop();
                      },
                      icon: const Icon(Icons.check_rounded),
                      label: const Text('تأكيد الموقع', style: TextStyle(fontWeight: FontWeight.w700)),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.teal,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        });
      },
    );
  }

  Widget _buildField({
    required TextEditingController controller,
    required FocusNode focusNode,
    required String label,
    required IconData icon,
    TextInputType keyboard = TextInputType.text,
    VoidCallback? onSubmit,
    int maxLines = 1,
  }) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isLight = theme.brightness == Brightness.light;
    final h = MediaQuery.sizeOf(context).height;

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(h * 0.018),
        color: isLight
            ? cs.surfaceContainerHighest.withValues(alpha: 0.35)
            : cs.surfaceContainerHighest.withValues(alpha: 0.12),
        border: Border.all(color: cs.outline.withValues(alpha: 0.1)),
      ),
      child: TextField(
        controller: controller,
        focusNode: focusNode,
        keyboardType: keyboard,
        maxLines: maxLines,
        textDirection: keyboard == TextInputType.phone ? TextDirection.ltr : AppLocalizations.of(context).isArabic ? TextDirection.rtl : TextDirection.ltr,
        textAlign: keyboard == TextInputType.phone ? TextAlign.left : TextAlign.right,
        style: theme.textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w600),
        decoration: InputDecoration(
          hintText: label,
          hintStyle: theme.textTheme.bodyLarge?.copyWith(
            color: cs.onSurface.withValues(alpha: 0.35),
            fontWeight: FontWeight.w500,
          ),
          prefixIcon: Icon(icon, color: cs.onSurface.withValues(alpha: 0.4), size: h * 0.024),
          border: InputBorder.none,
          contentPadding: EdgeInsets.symmetric(horizontal: h * 0.02, vertical: h * 0.02),
        ),
        onSubmitted: (_) => onSubmit?.call(),
      ),
    );
  }
}

class _StepIndicator extends StatelessWidget {
  final int step;
  final double w, h;
  const _StepIndicator({required this.step, required this.w, required this.h});

  @override
  Widget build(BuildContext context) {
    final labels = ['البيانات', 'التصنيف', 'الموقع'];
    return Row(
      children: List.generate(3, (i) {
        final active = i <= step;
        final current = i == step;
        return Expanded(
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: w * 0.01),
            child: Column(
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  height: 4,
                  decoration: BoxDecoration(
                    color: active ? AppColors.teal : AppColors.navy.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                SizedBox(height: h * 0.006),
                Text(
                  labels[i],
                  style: TextStyle(
                    fontSize: h * 0.012,
                    fontWeight: current ? FontWeight.w700 : FontWeight.w500,
                    color: active ? AppColors.teal : AppColors.greyText,
                  ),
                ),
              ],
            ),
          ),
        );
      }),
    );
  }
}

class _SetupBgPainter extends CustomPainter {
  final double progress;
  final Brightness brightness;
  _SetupBgPainter({required this.progress, required this.brightness});

  @override
  void paint(Canvas canvas, Size size) {
    final isLight = brightness == Brightness.light;
    final w = size.width;
    final h = size.height;
    canvas.drawRect(
      Rect.fromLTWH(0, 0, w, h),
      Paint()..color = isLight ? Colors.white : const Color(0xFF050816),
    );
    final bx = w * (0.8 + sin(progress * pi) * 0.06);
    final by = h * (0.08 + sin(progress * pi * 0.7) * 0.04);
    canvas.drawCircle(
      Offset(bx, by),
      w * 0.4,
      Paint()
        ..shader = RadialGradient(colors: [
          AppColors.teal.withValues(alpha: isLight ? 0.05 : 0.08),
          Colors.transparent,
        ]).createShader(Rect.fromCircle(center: Offset(bx, by), radius: w * 0.4)),
    );
    final b2x = w * (0.15 + cos(progress * pi * 0.5) * 0.05);
    final b2y = h * (0.55 + sin(progress * pi * 0.3) * 0.04);
    canvas.drawCircle(
      Offset(b2x, b2y),
      w * 0.35,
      Paint()
        ..shader = RadialGradient(colors: [
          AppColors.navy.withValues(alpha: isLight ? 0.04 : 0.06),
          Colors.transparent,
        ]).createShader(Rect.fromCircle(center: Offset(b2x, b2y), radius: w * 0.35)),
    );
  }

  @override
  bool shouldRepaint(covariant _SetupBgPainter o) =>
      o.progress != progress || o.brightness != brightness;
}

