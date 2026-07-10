import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:shoofha/core/api/store_api.dart';
import 'package:shoofha/core/api/product_api.dart';
import 'package:shoofha/core/api/live_api.dart';
import 'package:shoofha/core/localization/app_localizations.dart';
import 'package:shoofha/core/theme/app_colors.dart';
import 'package:shoofha/core/widgets/premium_snackbar.dart';

class MerchantStartLiveScreen extends StatefulWidget {
  const MerchantStartLiveScreen({super.key});

  @override
  State<MerchantStartLiveScreen> createState() => _MerchantStartLiveScreenState();
}

class _MerchantStartLiveScreenState extends State<MerchantStartLiveScreen> {
  final _formKey = GlobalKey<FormState>();
  final _titleCtrl = TextEditingController();
  
  List<dynamic> _products = [];
  bool _loading = true;
  bool _starting = false;
  
  // Track selected products: productId -> liveDiscountPrice (can be null for no discount)
  final Map<String, double?> _selectedProducts = {};
  final Map<String, TextEditingController> _discountCtrls = {};

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    try {
      final store = await StoreApi.getMyStore();
      final storeId = store['id']?.toString();
      if (storeId != null) {
        final res = await ProductApi.listProducts(storeId: storeId, perPage: 50);
        setState(() {
          _products = (res['products'] as List<dynamic>?) ?? [];
          _loading = false;
        });
      } else {
        setState(() => _loading = false);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    for (final ctrl in _discountCtrls.values) {
      ctrl.dispose();
    }
    super.dispose();
  }

  Future<void> _startLive() async {
    if (!_formKey.currentState!.validate()) return;
    if (_selectedProducts.isEmpty) {
      PremiumSnackBar.show(
        context,
        message: 'الرجاء اختيار منتج واحد على الأقل لعرضه بالبث',
        type: SnackBarType.error,
      );
      return;
    }

    setState(() => _starting = true);
    try {
      final productsPayload = _selectedProducts.entries.map((e) {
        return {
          'product_id': e.key,
          'live_discount_price': e.value,
        };
      }).toList();

      final response = await LiveApi.startLiveStream(
        title: _titleCtrl.text.trim(),
        products: productsPayload,
      );

      if (!mounted) return;
      setState(() => _starting = false);
      HapticFeedback.heavyImpact();
      
      // Go to broadcast screen
      context.pushReplacement('/merchant/live/broadcast/${response['id']}', extra: response);
    } catch (e) {
      if (!mounted) return;
      setState(() => _starting = false);
      PremiumSnackBar.show(
        context,
        message: 'فشل بدء البث المباشر: ${e.toString()}',
        type: SnackBarType.error,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final h = MediaQuery.sizeOf(context).height;
    final w = MediaQuery.sizeOf(context).width;
    final isRtl = AppLocalizations.of(context).isArabic;

    return Directionality(
      textDirection: isRtl ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        backgroundColor: const Color(0xFFF7F8FA),
        appBar: AppBar(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.white,
          elevation: 0,
          centerTitle: true,
          foregroundColor: AppColors.navy,
          title: const Text(
            'تجهيز البث المباشر',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 17,
              color: AppColors.navy,
              fontFamily: 'Cairo',
            ),
          ),
          shape: Border(
            bottom: BorderSide(color: AppColors.navy.withValues(alpha: 0.06)),
          ),
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator(color: AppColors.teal))
            : Form(
                key: _formKey,
                child: ListView(
                  padding: EdgeInsets.fromLTRB(w * 0.05, h * 0.02, w * 0.05, h * 0.14),
                  children: [
                    // Title section
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: AppColors.navy.withValues(alpha: 0.06)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Row(
                            children: [
                              Icon(Icons.video_call_rounded, color: AppColors.teal),
                              SizedBox(width: 8),
                              Text(
                                'عنوان البث المباشر',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.navy,
                                  fontFamily: 'Cairo',
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          TextFormField(
                            controller: _titleCtrl,
                            validator: (v) =>
                                (v == null || v.trim().isEmpty) ? 'الرجاء إدخال عنوان البث' : null,
                            style: const TextStyle(fontSize: 14.5, color: AppColors.navy),
                            decoration: InputDecoration(
                              labelText: 'مثال: عرض المنتجات الجديدة مع خصم البث الحصري!',
                              labelStyle: TextStyle(
                                color: AppColors.navy.withValues(alpha: 0.4),
                                fontSize: 12,
                                fontFamily: 'Cairo',
                              ),
                              filled: true,
                              fillColor: const Color(0xFFF7F8FA),
                              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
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
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),

                    // Products Selection Section
                    const Text(
                      'اختر المنتجات لعرضها بالبث',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: AppColors.navy,
                        fontFamily: 'Cairo',
                      ),
                    ),
                    const SizedBox(height: 10),

                    if (_products.isEmpty)
                      Container(
                        padding: const EdgeInsets.all(24),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: const Center(
                          child: Text(
                            'لا يوجد منتجات في متجرك حالياً. يرجى إضافة منتجات أولاً.',
                            style: TextStyle(color: AppColors.greyText, fontFamily: 'Cairo'),
                            textAlign: TextAlign.center,
                          ),
                        ),
                      )
                    else
                      ..._products.map((p) {
                        final productId = p['id'].toString();
                        final isSelected = _selectedProducts.containsKey(productId);
                        final originalPrice = (p['price'] as num).toDouble();
                        
                        _discountCtrls.putIfAbsent(productId, () => TextEditingController());
                        final discountCtrl = _discountCtrls[productId]!;

                        return Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: isSelected
                                  ? AppColors.teal
                                  : AppColors.navy.withValues(alpha: 0.06),
                              width: isSelected ? 1.5 : 1.0,
                            ),
                          ),
                          child: Column(
                            children: [
                              CheckboxListTile(
                                contentPadding: EdgeInsets.zero,
                                activeColor: AppColors.teal,
                                title: Text(
                                  p['name'].toString(),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.navy,
                                    fontSize: 14,
                                  ),
                                ),
                                subtitle: Text(
                                  'السعر الأصلي: $originalPrice د.أ',
                                  style: const TextStyle(color: AppColors.greyText, fontSize: 12),
                                ),
                                value: isSelected,
                                onChanged: (val) {
                                  setState(() {
                                    if (val == true) {
                                      _selectedProducts[productId] = null;
                                    } else {
                                      _selectedProducts.remove(productId);
                                      discountCtrl.clear();
                                    }
                                  });
                                },
                              ),
                              if (isSelected) ...[
                                const Divider(height: 16),
                                Row(
                                  children: [
                                    const Icon(Icons.local_offer_outlined, color: AppColors.teal, size: 18),
                                    const SizedBox(width: 8),
                                    const Text(
                                      'سعر خصم البث الحصري (اختياري):',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.navy,
                                        fontFamily: 'Cairo',
                                      ),
                                    ),
                                    const Spacer(),
                                    SizedBox(
                                      width: 100,
                                      height: 38,
                                      child: TextField(
                                        controller: discountCtrl,
                                        keyboardType: TextInputType.number,
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                                        decoration: InputDecoration(
                                          hintText: '$originalPrice',
                                          hintStyle: const TextStyle(color: Colors.grey),
                                          contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                                          filled: true,
                                          fillColor: const Color(0xFFF7F8FA),
                                          border: OutlineInputBorder(
                                            borderRadius: BorderRadius.circular(8),
                                            borderSide: BorderSide.none,
                                          ),
                                        ),
                                        onChanged: (val) {
                                          final parsed = double.tryParse(val);
                                          if (parsed != null && parsed > 0 && parsed < originalPrice) {
                                            _selectedProducts[productId] = parsed;
                                          } else {
                                            _selectedProducts[productId] = null;
                                          }
                                        },
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    const Text('د.أ', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        );
                      }),
                  ],
                ),
              ),
        bottomNavigationBar: SafeArea(
          top: false,
          child: Container(
            padding: EdgeInsets.fromLTRB(w * 0.05, h * 0.014, w * 0.05, h * 0.014),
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
                onPressed: _starting || _loading || _products.isEmpty ? null : _startLive,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.teal,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  elevation: 0,
                ),
                child: _starting
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.4,
                          color: Colors.white,
                        ),
                      )
                    : const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.play_circle_fill_rounded, color: Colors.white, size: 20),
                          SizedBox(width: 8),
                          Text(
                            'ابدأ البث المباشر الآن',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                              fontFamily: 'Cairo',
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
}
