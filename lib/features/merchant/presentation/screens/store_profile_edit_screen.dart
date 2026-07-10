import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:shoofha/core/theme/app_colors.dart';
import 'package:shoofha/core/api/store_api.dart';
import 'package:shoofha/core/widgets/premium_snackbar.dart';
import 'package:shoofha/core/localization/app_localizations.dart';

class StoreProfileEditScreen extends StatefulWidget {
  const StoreProfileEditScreen({super.key});

  @override
  State<StoreProfileEditScreen> createState() => _StoreProfileEditScreenState();
}

class _StoreProfileEditScreenState extends State<StoreProfileEditScreen>
    with TickerProviderStateMixin {
  late final AnimationController _headerController;
  late final Animation<double> _headerOpacity;

  late final AnimationController _bodyController;
  late final Animation<double> _bodyOpacity;
  late final Animation<Offset> _bodySlide;

  final _nameController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _phoneController = TextEditingController();
  final _locationController = TextEditingController();
  String _selectedCategory = '';
  Set<String> _selectedTags = {};

  bool _isLoading = true;
  bool _isSaving = false;
  String? _error;
  String? _storeId;

  static const _categoriesMap = {
    'fashion': 'موضة وأزياء',
    'food': 'طعام ومشروبات',
    'tech': 'إلكترونيات',
    'beauty': 'جمال وعناية',
    'furniture': 'أثاث ومفروشات',
    'gifts': 'هدايا ومناسبات',
    'education': 'تعليم وتدريب',
    'health': 'صحة وطب',
    'tourism': 'سياحة وسفر',
    'services': 'خدمات',
    'sports': 'رياضة ولياقة',
    'automotive': 'سيارات ومركبات',
    'kids': 'أطفال وأمومة',
    'realestate': 'عقارات',
    'pets': 'حيوانات أليفة',
    'digital': 'خدمات رقمية',
    'books': 'كتب وقرطاسية',
    'handmade': 'صناعة يدوية وحرف',
    'appliances': 'أجهزة منزلية',
    'grocery': 'سوبرماركت وبقالة',
  };

  @override
  void initState() {
    super.initState();

    _headerController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _headerOpacity = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _headerController, curve: Curves.easeOut),
    );

    _bodyController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _bodyOpacity = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _bodyController, curve: Curves.easeOut),
    );
    _bodySlide = Tween<Offset>(begin: const Offset(0, 0.04), end: Offset.zero)
        .animate(
      CurvedAnimation(parent: _bodyController, curve: Curves.easeOutCubic),
    );

    _fetchStoreData();
    _startEntrance();
  }

  Future<void> _fetchStoreData() async {
    try {
      setState(() {
        _isLoading = true;
        _error = null;
      });

      final response = await StoreApi.getMyStore();
      final data = response['data'] as Map<String, dynamic>? ?? response;
      final storeId = data['id']?.toString();
      if (storeId == null || storeId.isEmpty) {
        setState(() {
          _isLoading = false;
          _error = 'لم يتم العثور على المتجر';
        });
        return;
      }
      _storeId = storeId;

      if (!mounted) return;
      setState(() {
        _nameController.text = data['name']?.toString() ?? '';
        _descriptionController.text = data['description']?.toString() ?? '';
        _phoneController.text = data['phone']?.toString() ?? '';
        _selectedCategory = data['category']?.toString() ?? _categoriesMap.keys.first;
        final rawTags = data['tags'] as List<dynamic>? ?? [];
        _selectedTags = rawTags.map((e) => e.toString()).toSet();
        final lat = data['latitude'];
        final lng = data['longitude'];
        if (lat != null && lng != null) {
          _locationController.text = '$lat, $lng';
        }
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _error = e.toString();
      });
    }
  }

  Future<void> _saveStore() async {
    if (_storeId == null) return;
    if (_nameController.text.trim().isEmpty) {
      PremiumSnackBar.show(
        context,
        message: 'اسم المتجر مطلوب',
        type: SnackBarType.error,
      );
      return;
    }

    setState(() => _isSaving = true);

    try {
      final body = <String, dynamic>{
        'name': _nameController.text.trim(),
        'category': _selectedCategory,
        if (_descriptionController.text.trim().isNotEmpty)
          'description': _descriptionController.text.trim(),
        if (_phoneController.text.trim().isNotEmpty)
          'phone': _phoneController.text.trim(),
        'tags': _selectedTags.toList(),
      };

      // Parse location if provided
      final loc = _locationController.text.trim();
      if (loc.isNotEmpty && loc.contains(',')) {
        final parts = loc.split(',');
        final lat = double.tryParse(parts[0].trim());
        final lng = double.tryParse(parts[1].trim());
        if (lat != null && lng != null) {
          body['latitude'] = lat;
          body['longitude'] = lng;
        }
      }

      await StoreApi.updateStore(_storeId!, body);

      if (!mounted) return;
      HapticFeedback.heavyImpact();
      PremiumSnackBar.show(
        context,
        message: 'تم حفظ بيانات المتجر بنجاح ✅',
        type: SnackBarType.success,
      );
      // Pop with `true` so the dashboard knows to re-fetch its store data —
      // category/name changes show up immediately instead of needing a
      // manual pull-to-refresh.
      Future<void>.delayed(const Duration(milliseconds: 600), () {
        if (mounted && context.mounted && Navigator.of(context).canPop()) {
          Navigator.of(context).pop(true);
        }
      });
    } catch (e) {
      if (!mounted) return;
      PremiumSnackBar.show(
        context,
        message: 'حدث خطأ: $e',
        type: SnackBarType.error,
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _startEntrance() async {
    await Future<void>.delayed(const Duration(milliseconds: 100));
    if (!mounted) return;
    _headerController.forward();
    await Future<void>.delayed(const Duration(milliseconds: 250));
    if (!mounted) return;
    _bodyController.forward();
  }

  @override
  void dispose() {
    _headerController.dispose();
    _bodyController.dispose();
    _nameController.dispose();
    _descriptionController.dispose();
    _phoneController.dispose();
    _locationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final size = MediaQuery.sizeOf(context);
    final w = size.width;
    final h = size.height;
    final px = w * 0.05;

    return Directionality(
      textDirection: AppLocalizations.of(context).isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        backgroundColor: cs.surface,
        body: SafeArea(
          child: Column(
            children: [
              // ====== Header ======
              FadeTransition(
                opacity: _headerOpacity,
                child: Container(
                  width: double.infinity,
                  padding: EdgeInsets.fromLTRB(px, h * 0.015, px, h * 0.025),
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      colors: [AppColors.navy, AppColors.teal, AppColors.purple],
                      begin: Alignment.topRight,
                      end: Alignment.bottomLeft,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          GestureDetector(
                            onTap: () => Navigator.of(context).maybePop(),
                            child: Container(
                              padding: EdgeInsets.all(h * 0.01),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.12),
                                borderRadius:
                                    BorderRadius.circular(h * 0.012),
                              ),
                              child: Icon(
                                Icons.arrow_back_ios_new_rounded,
                                color: Colors.white,
                                size: h * 0.022,
                              ),
                            ),
                          ),
                          const Spacer(),
                          Icon(
                            Icons.store_rounded,
                            color: Colors.white.withValues(alpha: 0.8),
                            size: h * 0.026,
                          ),
                        ],
                      ),
                      SizedBox(height: h * 0.02),
                      Text(
                        'متجري',
                        style: theme.textTheme.titleLarge?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      SizedBox(height: h * 0.005),
                      Text(
                        'عدّل معلومات متجرك كما يراها العملاء',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: Colors.white.withValues(alpha: 0.7),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // ====== Body ======
              Expanded(
                child: _isLoading
                    ? const Center(child: CircularProgressIndicator())
                    : _error != null
                        ? Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.error_outline,
                                    size: h * 0.06, color: cs.error),
                                SizedBox(height: h * 0.015),
                                Text(
                                  'حدث خطأ في تحميل بيانات المتجر',
                                  style: theme.textTheme.bodyLarge?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                SizedBox(height: h * 0.02),
                                FilledButton.icon(
                                  onPressed: _fetchStoreData,
                                  icon: const Icon(Icons.refresh_rounded),
                                  label: const Text('إعادة المحاولة'),
                                  style: FilledButton.styleFrom(
                                    backgroundColor: AppColors.teal,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          )
                        : SlideTransition(
                            position: _bodySlide,
                            child: FadeTransition(
                              opacity: _bodyOpacity,
                              child: ListView(
                                padding: EdgeInsets.fromLTRB(
                                  px, h * 0.02, px, h * 0.03,
                                ),
                                children: [
                                  _buildCard(
                                    context,
                                    title: 'المعلومات الأساسية',
                                    icon: Icons.info_outline,
                                    children: [
                                      _buildTextField(
                                        context,
                                        controller: _nameController,
                                        label: 'اسم المتجر',
                                        icon: Icons.store_outlined,
                                      ),
                                      SizedBox(height: h * 0.015),
                                      _buildTextField(
                                        context,
                                        controller: _descriptionController,
                                        label: 'الوصف / البايو',
                                        icon: Icons.description_outlined,
                                        maxLines: 3,
                                      ),
                                    ],
                                  ),
                                  SizedBox(height: h * 0.015),
                                  _buildCard(
                                    context,
                                    title: 'التصنيف',
                                    icon: Icons.category_outlined,
                                    children: [
                                      _buildCategoryDropdown(context),
                                    ],
                                  ),
                                  SizedBox(height: h * 0.015),
                                  _buildCard(
                                    context,
                                    title: 'التواصل والموقع',
                                    icon: Icons.contact_phone_outlined,
                                    children: [
                                      _buildTextField(
                                        context,
                                        controller: _phoneController,
                                        label: 'رقم الهاتف',
                                        icon: Icons.phone_outlined,
                                        keyboardType: TextInputType.phone,
                                      ),
                                      SizedBox(height: h * 0.015),
                                       _buildLocationField(context, h, w),
                                    ],
                                  ),
                                  SizedBox(height: h * 0.015),
                                  _buildCard(
                                    context,
                                    title: 'خدمات ومميزات المتجر',
                                    icon: Icons.featured_play_list_outlined,
                                    children: [
                                      _buildAmenityToggle('wifi_free', 'WiFi مجاني', Icons.wifi, h, w),
                                      const Divider(height: 1),
                                      _buildAmenityToggle('parking', 'مواقف سيارات', Icons.local_parking, h, w),
                                      const Divider(height: 1),
                                      _buildAmenityToggle('outdoor_seating', 'جلسات خارجية', Icons.deck, h, w),
                                      const Divider(height: 1),
                                      _buildAmenityToggle('card_payment', 'دفع إلكتروني', Icons.credit_card, h, w),
                                      const Divider(height: 1),
                                      _buildAmenityToggle('delivery', 'توصيل متوفر', Icons.delivery_dining, h, w),
                                      const Divider(height: 1),
                                      _buildAmenityToggle('family_friendly', 'مناسب للعائلات', Icons.family_restroom, h, w),
                                    ],
                                  ),
                                  SizedBox(height: h * 0.025),
                                  SizedBox(
                                    width: double.infinity,
                                    height: h * 0.06,
                                    child: FilledButton.icon(
                                      onPressed: _isSaving ? null : _saveStore,
                                      icon: _isSaving
                                          ? SizedBox(
                                              width: h * 0.022,
                                              height: h * 0.022,
                                              child:
                                                  const CircularProgressIndicator(
                                                strokeWidth: 2,
                                                color: Colors.white,
                                              ),
                                            )
                                          : Icon(Icons.save_rounded,
                                              size: h * 0.024),
                                      label: Text(
                                        _isSaving ? 'جاري الحفظ...' : 'حفظ التعديلات',
                                        style: TextStyle(
                                          fontSize: h * 0.018,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      style: FilledButton.styleFrom(
                                        backgroundColor: AppColors.teal,
                                        disabledBackgroundColor:
                                            AppColors.teal.withValues(alpha: 0.4),
                                        shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(h * 0.016),
                                        ),
                                      ),
                                    ),
                                  ),
                                  SizedBox(height: h * 0.02),
                                ],
                              ),
                            ),
                          ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCard(
    BuildContext context, {
    required String title,
    required IconData icon,
    required List<Widget> children,
  }) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isLight = theme.brightness == Brightness.light;
    final h = MediaQuery.sizeOf(context).height;
    final w = MediaQuery.sizeOf(context).width;

    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(w * 0.04),
      decoration: BoxDecoration(
        color: isLight
            ? theme.cardColor
            : cs.surfaceContainerHighest.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(h * 0.018),
        border: Border.all(color: cs.outline.withValues(alpha: 0.08)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: EdgeInsets.all(h * 0.008),
                decoration: BoxDecoration(
                  color: AppColors.teal.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(h * 0.01),
                ),
                child: Icon(icon, size: h * 0.02, color: AppColors.teal),
              ),
              SizedBox(width: w * 0.025),
              Text(
                title,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          SizedBox(height: h * 0.015),
          ...children,
        ],
      ),
    );
  }

  Widget _buildTextField(
    BuildContext context, {
    required TextEditingController controller,
    required String label,
    required IconData icon,
    int maxLines = 1,
    TextInputType keyboardType = TextInputType.text,
  }) {
    final theme = Theme.of(context);
    final h = MediaQuery.sizeOf(context).height;
    final w = MediaQuery.sizeOf(context).width;

    return TextField(
      controller: controller,
      textDirection: AppLocalizations.of(context).isArabic ? TextDirection.rtl : TextDirection.ltr,
      maxLines: maxLines,
      keyboardType: keyboardType,
      style: theme.textTheme.bodyMedium,
      decoration: InputDecoration(
        labelText: label,
        labelStyle: TextStyle(
          color: AppColors.greyText.withValues(alpha: 0.7),
          fontSize: h * 0.015,
        ),
        prefixIcon: Icon(
          icon,
          color: AppColors.navy.withValues(alpha: 0.5),
          size: h * 0.022,
        ),
        filled: true,
        fillColor: AppColors.navy.withValues(alpha: 0.03),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(h * 0.014),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(h * 0.014),
          borderSide: BorderSide(color: AppColors.teal.withValues(alpha: 0.4)),
        ),
        contentPadding: EdgeInsets.symmetric(
          horizontal: w * 0.04,
          vertical: h * 0.016,
        ),
      ),
    );
  }

  Widget _buildCategoryDropdown(BuildContext context) {
    final theme = Theme.of(context);
    final h = MediaQuery.sizeOf(context).height;
    final w = MediaQuery.sizeOf(context).width;

    // Ensure selected category is valid
    if (!_categoriesMap.containsKey(_selectedCategory)) {
      _selectedCategory = _categoriesMap.keys.first;
    }

    return Container(
      padding: EdgeInsets.symmetric(horizontal: w * 0.04),
      decoration: BoxDecoration(
        color: AppColors.navy.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(h * 0.014),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: _selectedCategory,
          isExpanded: true,
          icon: Icon(
            Icons.keyboard_arrow_down_rounded,
            color: AppColors.navy.withValues(alpha: 0.5),
          ),
          style: theme.textTheme.bodyMedium,
          items: _categoriesMap.entries.map((entry) {
            return DropdownMenuItem<String>(
              value: entry.key,
              child: Text(
                entry.value,
                textDirection: AppLocalizations.of(context).isArabic ? TextDirection.rtl : TextDirection.ltr,
              ),
            );
          }).toList(),
          onChanged: (value) {
            if (value != null) {
              HapticFeedback.selectionClick();
              setState(() => _selectedCategory = value);
            }
          },
        ),
      ),
    );
  }

  Widget _buildAmenityToggle(String key, String label, IconData icon, double h, double w) {
    final theme = Theme.of(context);
    final isSelected = _selectedTags.contains(key);

    return SwitchListTile(
      value: isSelected,
      title: Row(
        children: [
          Icon(icon, color: isSelected ? AppColors.teal : AppColors.navy.withValues(alpha: 0.5), size: h * 0.022),
          SizedBox(width: w * 0.03),
          Text(label, style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
          )),
        ],
      ),
      activeThumbColor: AppColors.teal,
      onChanged: (val) {
        HapticFeedback.lightImpact();
        setState(() {
          if (val) {
            _selectedTags.add(key);
          } else {
            _selectedTags.remove(key);
          }
        });
      },
      contentPadding: EdgeInsets.zero,
    );
  }

  Widget _buildLocationField(BuildContext context, double h, double w) {
    final theme = Theme.of(context);
    double lat = 31.9454;
    double lng = 35.9284;
    final loc = _locationController.text.trim();
    if (loc.isNotEmpty && loc.contains(',')) {
      final parts = loc.split(',');
      lat = double.tryParse(parts[0].trim()) ?? 31.9454;
      lng = double.tryParse(parts[1].trim()) ?? 35.9284;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'موقع المتجر على الخريطة',
          style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.w700,
            color: AppColors.navy,
          ),
        ),
        SizedBox(height: h * 0.008),
        InkWell(
          onTap: () => _openLocationPicker(context),
          borderRadius: BorderRadius.circular(h * 0.016),
          child: Container(
            height: h * 0.18,
            width: double.infinity,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(h * 0.016),
              border: Border.all(color: AppColors.navy.withValues(alpha: 0.1)),
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(h * 0.016 - 1),
                  child: Image.network(
                    'https://static-maps.yandex.ru/1.x/?ll=$lng,$lat&z=14&l=map&size=650,250&pt=$lng,$lat,pm2rdm',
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
                            Icon(Icons.map_outlined, color: AppColors.navy.withValues(alpha: 0.3), size: 36),
                            const SizedBox(height: 8),
                            const Text(
                              'تعذر تحميل الخريطة - اضغط للتعديل',
                              style: TextStyle(color: AppColors.greyText, fontSize: 12),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
                Positioned(
                  bottom: 8,
                  right: 8,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.65),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.edit_location_alt_rounded, color: Colors.white, size: 14),
                        const SizedBox(width: 4),
                        Text(
                          'تعديل الموقع',
                          style: TextStyle(color: Colors.white, fontSize: h * 0.012, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  void _openLocationPicker(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final h = MediaQuery.sizeOf(context).height;
    final w = MediaQuery.sizeOf(context).width;

    double lat = 31.9454;
    double lng = 35.9284;
    
    final loc = _locationController.text.trim();
    if (loc.isNotEmpty && loc.contains(',')) {
      final parts = loc.split(',');
      lat = double.tryParse(parts[0].trim()) ?? 31.9454;
      lng = double.tryParse(parts[1].trim()) ?? 35.9284;
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return StatefulBuilder(builder: (ctx, setSheetState) {
          return Container(
            height: h * 0.7,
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
                  fontFamily: 'Cairo',
                )),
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
                        controller: TextEditingController(text: lat.toStringAsFixed(4)),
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
                        controller: TextEditingController(text: lng.toStringAsFixed(4)),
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
                          _locationController.text = '$lat, $lng';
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
}
