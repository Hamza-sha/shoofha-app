import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shoofha/core/api/product_api.dart';
import 'package:shoofha/core/localization/app_localizations.dart';
import 'package:shoofha/core/api/upload_api.dart';
import 'package:shoofha/core/theme/app_colors.dart';
import 'package:shoofha/core/widgets/premium_snackbar.dart';

/// "Add Product" screen, redesigned to match the rest of the app:
/// - White scaffold with a thin-bordered light AppBar (no dark slab).
/// - Chip-based category + subcategory pickers (much friendlier than the
///   old long Arabic dropdown that buried 16 options inside a tiny menu).
/// - Sticky Save bar at the bottom — always visible, big tap target.
/// - Section cards with subtle borders to give the form rhythm.
class AddProductScreen extends StatefulWidget {
  const AddProductScreen({super.key});

  @override
  State<AddProductScreen> createState() => _AddProductScreenState();
}

class _AddProductScreenState extends State<AddProductScreen>
    with TickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _priceCtrl = TextEditingController();
  final _discountCtrl = TextEditingController();
  final _stockCtrl = TextEditingController();

  String? _category;
  String? _subcategory;
  bool _saving = false;
  XFile? _pickedImage;

  late final AnimationController _fadeCtrl;
  late final Animation<double> _fadeAnim;

  // ─── Categories ────────────────────────────────────────────────
  // Each tuple is (slug-equivalent-arabic, IconData) so chips can render
  // an icon next to the label. The slug is the same Arabic string we
  // already store in the backend — keeping it intact preserves backward
  // compatibility with existing products.

  static const _categoryIcons = <String, IconData>{
    'موضة وأزياء': Icons.checkroom_rounded,
    'طعام ومشروبات': Icons.restaurant_rounded,
    'إلكترونيات': Icons.devices_other_rounded,
    'جمال وعناية': Icons.brush_rounded,
    'أثاث ومفروشات': Icons.chair_rounded,
    'هدايا ومناسبات': Icons.card_giftcard_rounded,
    'تعليم وتدريب': Icons.school_rounded,
    'صحة وطب': Icons.local_hospital_rounded,
    'سياحة وسفر': Icons.flight_rounded,
    'خدمات': Icons.build_rounded,
    'رياضة ولياقة': Icons.fitness_center_rounded,
    'سيارات ومركبات': Icons.directions_car_rounded,
    'أطفال وأمومة': Icons.child_care_rounded,
    'عقارات': Icons.apartment_rounded,
    'حيوانات أليفة': Icons.pets_rounded,
    'خدمات رقمية': Icons.computer_rounded,
    'كتب وقرطاسية': Icons.menu_book_rounded,
    'صناعة يدوية وحرف': Icons.gesture_rounded,
    'أجهزة منزلية': Icons.kitchen_rounded,
    'سوبرماركت وبقالة': Icons.local_grocery_store_rounded,
  };

  List<String> get _categories => _categoryIcons.keys.toList();

  static const _subcategoriesMap = <String, List<String>>{
    'موضة وأزياء': ['رجالي', 'نسائي', 'أطفال', 'أحذية', 'إكسسوارات'],
    'طعام ومشروبات': ['مطاعم', 'كافيهات', 'حلويات', 'توصيل'],
    'إلكترونيات': ['موبايلات', 'لابتوبات', 'إكسسوارات', 'ألعاب'],
    'جمال وعناية': ['مكياج', 'عطور', 'شعر', 'بشرة'],
    'أثاث ومفروشات': ['كنب', 'طاولات', 'إضاءة', 'ديكور'],
    'هدايا ومناسبات': ['أعراس', 'أعياد ميلاد', 'مناسبات', 'تغليف'],
    'تعليم وتدريب': ['دورات', 'كتب', 'تعليم أونلاين', 'لغات', 'تدريب مهني'],
    'صحة وطب': ['عيادات', 'صيدليات', 'مستلزمات طبية', 'رعاية منزلية', 'تغذية'],
    'سياحة وسفر': ['فنادق', 'رحلات', 'تذاكر طيران', 'سيارات', 'جولات سياحية'],
    'خدمات': ['صيانة', 'تنظيف', 'نقل', 'توصيل', 'تصميم'],
    'رياضة ولياقة': ['أندية', 'معدات رياضية', 'ملابس رياضية', 'مكملات', 'يوغا'],
    'سيارات ومركبات': ['قطع غيار', 'صيانة', 'إكسسوارات سيارات', 'تأمين', 'غسيل'],
    'أطفال وأمومة': ['ألعاب', 'ملابس أطفال', 'مستلزمات أطفال', 'حضانات', 'تعليم أطفال'],
    'عقارات': ['شقق', 'فلل', 'أراضي', 'إيجار', 'استثمار'],
    'حيوانات أليفة': ['طعام حيوانات', 'إكسسوارات', 'بيطري', 'تبني', 'تدريب'],
    'خدمات رقمية': ['برمجة', 'تصميم جرافيك', 'تسويق رقمي', 'استشارات', 'محتوى'],
    'كتب وقرطاسية': ['روايات وقصص', 'كتب تعليمية', 'مستلزمات مكتبية', 'قرطاسية مدرسية', 'دفاتر وتخطيط'],
    'صناعة يدوية وحرف': ['كروشيه وحياكة', 'أعمال خشبية', 'خزف وفخار', 'مجوهرات يدوية', 'لوحات وفنون'],
    'أجهزة منزلية': ['أجهزة مطبخ', 'مكنسة كهربائية', 'مكيفات', 'غسالات', 'أجهزة ذكية'],
    'سوبرماركت وبقالة': ['فواكه وخضار', 'ألبان وأجبان', 'سناكس وحلويات', 'مشروبات', 'معلبات'],
  };

  @override
  void initState() {
    super.initState();
    _fadeCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
    );
    _fadeAnim = CurvedAnimation(parent: _fadeCtrl, curve: Curves.easeOut);
    _fadeCtrl.forward();
  }

  @override
  void dispose() {
    _fadeCtrl.dispose();
    _nameCtrl.dispose();
    _descCtrl.dispose();
    _priceCtrl.dispose();
    _discountCtrl.dispose();
    _stockCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    HapticFeedback.lightImpact();
    final picker = ImagePicker();
    final image = await picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 1200,
      maxHeight: 1200,
      imageQuality: 85,
    );
    if (image != null) setState(() => _pickedImage = image);
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    if (_category == null) {
      _showSnack(AppLocalizations.of(context).tr('select_category_first'), isError: true);
      return;
    }

    setState(() => _saving = true);
    try {
      String? imageUrl;
      if (_pickedImage != null) {
        imageUrl = await UploadApi.uploadImage(
          File(_pickedImage!.path),
          purpose: UploadPurpose.productImage,
        );
      }

      await ProductApi.createProduct(
        name: _nameCtrl.text.trim(),
        price: double.parse(_priceCtrl.text.trim()),
        category: _category!,
        description: _descCtrl.text.trim().isEmpty ? null : _descCtrl.text.trim(),
        subcategory: _subcategory,
        discountPrice: _discountCtrl.text.trim().isEmpty
            ? null
            : double.tryParse(_discountCtrl.text.trim()),
        stock: _stockCtrl.text.trim().isEmpty
            ? 0
            : int.tryParse(_stockCtrl.text.trim()) ?? 0,
        imageUrl: imageUrl,
      );

      if (!mounted) return;
      setState(() => _saving = false);
      HapticFeedback.heavyImpact();
      await _showSuccessDialog();
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      _showSnack(AppLocalizations.of(context).tr('error_occurred'), isError: true);
    }
  }

  void _showSnack(String msg, {bool isError = false}) {
    PremiumSnackBar.show(
      context,
      message: msg,
      type: isError ? SnackBarType.error : SnackBarType.success,
    );
  }

  Future<void> _showSuccessDialog() async {
    showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: AppLocalizations.of(context).tr('close'),
      barrierColor: Colors.black54,
      transitionDuration: const Duration(milliseconds: 350),
      pageBuilder: (dialogContext, anim, _) {
        final nav = Navigator.of(dialogContext);
        Future.delayed(const Duration(milliseconds: 1200), () {
          if (nav.mounted && nav.canPop()) nav.pop();
        });
        return FadeTransition(
          opacity: CurvedAnimation(parent: anim, curve: Curves.easeOut),
          child: ScaleTransition(
            scale: CurvedAnimation(parent: anim, curve: Curves.easeOutBack),
            child: Center(
              child: Material(
                color: Colors.transparent,
                child: Container(
                  padding: const EdgeInsets.all(28),
                  margin: const EdgeInsets.symmetric(horizontal: 40),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 70, height: 70,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(
                            colors: [AppColors.teal, Color(0xFF2DA39B)],
                          ),
                        ),
                        child: const Icon(Icons.check_rounded,
                            color: Colors.white, size: 38),
                      ),
                      const SizedBox(height: 18),
                      Text(AppLocalizations.of(context).tr('success'),
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            color: AppColors.navy,
                          )),
                      const SizedBox(height: 6),
                      Text(
                        AppLocalizations.of(context).tr('product_added_to_store'),
                        style: const TextStyle(
                            fontSize: 14, color: AppColors.greyText),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
    await Future<void>.delayed(const Duration(milliseconds: 1300));
  }

  @override
  Widget build(BuildContext context) {
    final h = MediaQuery.sizeOf(context).height;
    final w = MediaQuery.sizeOf(context).width;
    final theme = Theme.of(context);

    return Directionality(
      textDirection: AppLocalizations.of(context).isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        backgroundColor: const Color(0xFFF7F8FA),
        appBar: AppBar(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.white,
          elevation: 0,
          centerTitle: true,
          foregroundColor: AppColors.navy,
          title: Text(
            AppLocalizations.of(context).tr('add_new_product'),
            style: const TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 17,
              color: AppColors.navy,
            ),
          ),
          shape: Border(
            bottom: BorderSide(color: AppColors.navy.withValues(alpha: 0.06)),
          ),
        ),
        body: FadeTransition(
          opacity: _fadeAnim,
          child: Form(
            key: _formKey,
            child: ListView(
              padding: EdgeInsets.fromLTRB(
                w * 0.05, h * 0.02, w * 0.05, h * 0.18, // bottom space for sticky bar
              ),
              children: [
                _buildImagePicker(h, w),
                SizedBox(height: h * 0.025),

                _SectionCard(
                  title: AppLocalizations.of(context).tr('product_info'),
                  icon: Icons.label_rounded,
                  children: [
                    _field(
                      label: AppLocalizations.of(context).tr('product_name'),
                      controller: _nameCtrl,
                      icon: Icons.shopping_bag_outlined,
                      validator: (v) =>
                          (v == null || v.trim().isEmpty) ? AppLocalizations.of(context).tr('required') : null,
                    ),
                    SizedBox(height: h * 0.014),
                    _field(
                      label: AppLocalizations.of(context).tr('description_optional'),
                      controller: _descCtrl,
                      icon: Icons.description_outlined,
                      maxLines: 3,
                    ),
                  ],
                ),
                SizedBox(height: h * 0.018),

                _SectionCard(
                  title: AppLocalizations.of(context).tr('pricing'),
                  icon: Icons.attach_money_rounded,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: _field(
                            label: AppLocalizations.of(context).tr('price_jd'),
                            controller: _priceCtrl,
                            icon: Icons.payments_outlined,
                            keyboard: TextInputType.number,
                            validator: (v) {
                              if (v == null || v.trim().isEmpty) return AppLocalizations.of(context).tr('required');
                              final n = double.tryParse(v);
                              if (n == null || n <= 0) return AppLocalizations.of(context).tr('invalid_price');
                              return null;
                            },
                          ),
                        ),
                        SizedBox(width: w * 0.025),
                        Expanded(
                          child: _field(
                            label: AppLocalizations.of(context).tr('discount_price'),
                            controller: _discountCtrl,
                            icon: Icons.local_offer_outlined,
                            keyboard: TextInputType.number,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                SizedBox(height: h * 0.018),

                // Category — chip selector instead of an Arabic dropdown.
                _SectionCard(
                  title: AppLocalizations.of(context).tr('category'),
                  icon: Icons.category_rounded,
                  children: [
                    _CategoryChips(
                      categories: _categories,
                      icons: _categoryIcons,
                      selected: _category,
                      onChanged: (v) => setState(() {
                        _category = v;
                        _subcategory = null;
                      }),
                    ),
                    if (_category != null) ...[
                      SizedBox(height: h * 0.012),
                      Divider(
                        color: AppColors.navy.withValues(alpha: 0.06),
                        height: 1,
                      ),
                      SizedBox(height: h * 0.012),
                      Text(
                        AppLocalizations.of(context).tr('subcategory'),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppColors.greyText,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      SizedBox(height: h * 0.008),
                      _SubcategoryChips(
                        items: _subcategoriesMap[_category] ?? const [],
                        selected: _subcategory,
                        onChanged: (v) => setState(() => _subcategory = v),
                      ),
                    ],
                  ],
                ),
                SizedBox(height: h * 0.018),

                _SectionCard(
                  title: AppLocalizations.of(context).tr('stock'),
                  icon: Icons.inventory_2_rounded,
                  children: [
                    _field(
                      label: AppLocalizations.of(context).tr('available_qty'),
                      controller: _stockCtrl,
                      icon: Icons.shopping_cart_outlined,
                      keyboard: TextInputType.number,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        bottomNavigationBar: SafeArea(
          top: false,
          child: Container(
            padding: EdgeInsets.fromLTRB(
              w * 0.05, h * 0.014, w * 0.05, h * 0.014,
            ),
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border(
                top: BorderSide(color: AppColors.navy.withValues(alpha: 0.06)),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.04),
                  blurRadius: 12,
                  offset: const Offset(0, -4),
                ),
              ],
            ),
            child: SizedBox(
              height: h * 0.062,
              width: double.infinity,
              child: FilledButton(
                onPressed: _saving ? null : _save,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.teal,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  elevation: 0,
                ),
                child: _saving
                    ? const SizedBox(
                        width: 22, height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.4, color: Colors.white,
                        ),
                      )
                    : Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.check_rounded,
                              color: Colors.white, size: 20),
                          SizedBox(width: w * 0.025),
                          Text(
                            AppLocalizations.of(context).tr('save_product'),
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildImagePicker(double h, double w) {
    final hasImage = _pickedImage != null;
    return GestureDetector(
      onTap: _pickImage,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: double.infinity,
        height: h * 0.24,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: hasImage
                ? AppColors.teal.withValues(alpha: 0.5)
                : AppColors.navy.withValues(alpha: 0.08),
            width: hasImage ? 2 : 1,
          ),
        ),
        child: hasImage
            ? ClipRRect(
                borderRadius: BorderRadius.circular(17),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Image.file(File(_pickedImage!.path), fit: BoxFit.cover),
                    // Bottom gradient overlay for legibility
                    Positioned.fill(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.bottomCenter,
                            end: Alignment.center,
                            colors: [
                              Colors.black.withValues(alpha: 0.45),
                              Colors.transparent,
                            ],
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      bottom: 12, right: 12,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(18),
                        ),
                         child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.edit_rounded,
                                color: AppColors.navy, size: 14),
                            const SizedBox(width: 6),
                            Text(AppLocalizations.of(context).tr('change_image'),
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.navy,
                                )),
                          ],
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
                    width: 56, height: 56,
                    decoration: BoxDecoration(
                      color: AppColors.teal.withValues(alpha: 0.1),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.add_photo_alternate_rounded,
                      color: AppColors.teal,
                      size: 28,
                    ),
                  ),
                  SizedBox(height: h * 0.012),
                  Text(
                    AppLocalizations.of(context).tr('add_product_image'),
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: AppColors.navy,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    AppLocalizations.of(context).tr('image_format_hint'),
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.greyText.withValues(alpha: 0.8),
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _field({
    required String label,
    required TextEditingController controller,
    required IconData icon,
    int maxLines = 1,
    TextInputType keyboard = TextInputType.text,
    String? Function(String?)? validator,
  }) {
    return TextFormField(
      controller: controller,
      maxLines: maxLines,
      keyboardType: keyboard,
      validator: validator,
      style: const TextStyle(fontSize: 14.5, color: AppColors.navy),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: TextStyle(
          color: AppColors.navy.withValues(alpha: 0.6),
          fontSize: 13,
        ),
        prefixIcon: Icon(icon, color: AppColors.navy.withValues(alpha: 0.5), size: 20),
        filled: true,
        fillColor: const Color(0xFFF7F8FA),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: AppColors.navy.withValues(alpha: 0.08)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.teal, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Colors.red.shade400),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Colors.red.shade400, width: 1.5),
        ),
      ),
    );
  }
}

// ─── Section card ──────────────────────────────────────────────────
// White-bg card with a soft border + a small accent strip + section icon.
// Replaces the old "vertical bar + label" header which felt unfinished.

class _SectionCard extends StatelessWidget {
  final String title;
  final IconData icon;
  final List<Widget> children;
  const _SectionCard({
    required this.title,
    required this.icon,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.navy.withValues(alpha: 0.06)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: AppColors.teal.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 16, color: AppColors.teal),
              ),
              const SizedBox(width: 10),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: AppColors.navy,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ...children,
        ],
      ),
    );
  }
}

// ─── Category chip selector ────────────────────────────────────────
// Wraps in a flexible Wrap so all 16 categories fit nicely without a
// horizontal scroll. Each chip shows an icon + Arabic label.

class _CategoryChips extends StatelessWidget {
  final List<String> categories;
  final Map<String, IconData> icons;
  final String? selected;
  final ValueChanged<String> onChanged;

  const _CategoryChips({
    required this.categories,
    required this.icons,
    required this.selected,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: categories.map((c) {
        final isSelected = selected == c;
        return GestureDetector(
          onTap: () {
            HapticFeedback.selectionClick();
            onChanged(c);
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: isSelected
                  ? AppColors.teal
                  : AppColors.navy.withValues(alpha: 0.04),
              borderRadius: BorderRadius.circular(11),
              border: Border.all(
                color: isSelected
                    ? AppColors.teal
                    : AppColors.navy.withValues(alpha: 0.08),
                width: 1,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  icons[c] ?? Icons.label_rounded,
                  size: 14,
                  color: isSelected ? Colors.white : AppColors.navy,
                ),
                const SizedBox(width: 6),
                Text(
                  c,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: isSelected ? Colors.white : AppColors.navy,
                  ),
                ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }
}

class _SubcategoryChips extends StatelessWidget {
  final List<String> items;
  final String? selected;
  final ValueChanged<String> onChanged;
  const _SubcategoryChips({
    required this.items,
    required this.selected,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: items.map((s) {
        final isSelected = selected == s;
        return GestureDetector(
          onTap: () {
            HapticFeedback.selectionClick();
            onChanged(s);
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: isSelected
                  ? AppColors.purple.withValues(alpha: 0.12)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: isSelected
                    ? AppColors.purple
                    : AppColors.navy.withValues(alpha: 0.12),
                width: 1,
              ),
            ),
            child: Text(
              s,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: isSelected ? AppColors.purple : AppColors.navy,
              ),
            ),
          ),
        );
      }).toList(),
    );
  }
}
