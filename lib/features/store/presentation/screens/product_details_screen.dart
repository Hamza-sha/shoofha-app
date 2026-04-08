import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:shoofha/core/responsive/responsive.dart';
import 'package:shoofha/core/auth/guest_guard.dart';
import 'package:shoofha/features/store/domain/store_models.dart';
import 'package:shoofha/features/cart/application/cart_controller.dart';

class ProductDetailsScreen extends ConsumerStatefulWidget {
  final String productId;

  const ProductDetailsScreen({super.key, required this.productId});

  @override
  ConsumerState<ProductDetailsScreen> createState() =>
      _ProductDetailsScreenState();
}

class _ProductDetailsScreenState extends ConsumerState<ProductDetailsScreen> {
  late StoreProduct product;
  int _quantity = 1;

  @override
  void initState() {
    super.initState();

    StoreProduct? p;
    try {
      p = kStoreProducts.firstWhere((prod) => prod.id == widget.productId);
    } catch (_) {
      p = null;
    }

    product =
        p ??
        const StoreProduct(
          id: 'not-found',
          storeId: 'unknown',
          name: 'منتج غير متوفر',
          description: 'هذا المنتج غير متوفر حالياً.',
          price: 0,
          color: Colors.grey,
        );
  }

  void _inc() => setState(() => _quantity++);
  void _dec() {
    if (_quantity <= 1) return;
    setState(() => _quantity--);
  }

  Future<void> _addToCart(BuildContext context) async {
    final ok = await requireLogin(context);
    if (!ok) return;
    if (!mounted) return;

    ref
        .read(cartControllerProvider.notifier)
        .addItem(product, quantity: _quantity);

    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('تم إضافة $_quantity × ${product.name} إلى السلة'),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(milliseconds: 900),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final w = Responsive.width(context);
    final h = Responsive.height(context);
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    final priceTotal = product.price * _quantity;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: Text(product.name), centerTitle: true),
        bottomNavigationBar: SafeArea(
          top: false,
          child: Container(
            padding: EdgeInsets.symmetric(
              horizontal: w * 0.05,
              vertical: h * 0.012,
            ),
            decoration: BoxDecoration(
              color: cs.surface,
              border: Border(
                top: BorderSide(color: cs.outline.withOpacity(0.15)),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(
                    theme.brightness == Brightness.light ? 0.06 : 0.22,
                  ),
                  blurRadius: 18,
                  offset: const Offset(0, -6),
                ),
              ],
            ),
            child: Row(
              children: [
                // quantity
                Container(
                  padding: EdgeInsets.symmetric(horizontal: w * 0.02),
                  decoration: BoxDecoration(
                    color: cs.surfaceContainerHighest.withOpacity(
                      theme.brightness == Brightness.light ? 0.55 : 0.16,
                    ),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: cs.outline.withOpacity(0.18)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        onPressed: _dec,
                        icon: const Icon(Icons.remove_circle_outline),
                        visualDensity: VisualDensity.compact,
                      ),
                      Text(
                        '$_quantity',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      IconButton(
                        onPressed: _inc,
                        icon: const Icon(Icons.add_circle_outline),
                        visualDensity: VisualDensity.compact,
                      ),
                    ],
                  ),
                ),

                SizedBox(width: w * 0.03),

                // add to cart
                Expanded(
                  child: SizedBox(
                    height: h * 0.055,
                    child: FilledButton(
                      onPressed: product.id == 'not-found'
                          ? null
                          : () => _addToCart(context),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(
                            Icons.shopping_cart_checkout_rounded,
                            size: 18,
                          ),
                          SizedBox(width: w * 0.02),
                          Text(
                            'أضف للسلة • ${priceTotal.toStringAsFixed(2)} د.أ',
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        body: SingleChildScrollView(
          padding: EdgeInsets.symmetric(
            horizontal: w * 0.05,
            vertical: h * 0.02,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // product "image" (placeholder)
              Center(
                child: Container(
                  width: w * 0.62,
                  height: w * 0.62,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      colors: [
                        product.color.withOpacity(0.90),
                        product.color.withOpacity(0.60),
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                  ),
                  child: Center(
                    child: Text(
                      product.name.isNotEmpty
                          ? product.name.characters.first
                          : '?',
                      style: TextStyle(
                        fontSize: w * 0.12,
                        fontWeight: FontWeight.bold,
                        color: Colors.white.withOpacity(0.98),
                      ),
                    ),
                  ),
                ),
              ),

              SizedBox(height: h * 0.02),

              Text(
                product.name,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              SizedBox(height: h * 0.008),
              Text(
                '${product.price.toStringAsFixed(2)} د.أ',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: cs.primary,
                ),
              ),

              SizedBox(height: h * 0.02),

              Text(
                'تفاصيل المنتج',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              SizedBox(height: h * 0.006),
              Text(
                product.description,
                style: theme.textTheme.bodyMedium?.copyWith(height: 1.5),
              ),

              SizedBox(height: h * 0.02),

              Container(
                padding: EdgeInsets.all(w * 0.04),
                decoration: BoxDecoration(
                  color: cs.surfaceContainerHighest.withOpacity(
                    theme.brightness == Brightness.light ? 0.55 : 0.16,
                  ),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: cs.outline.withOpacity(0.16)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.local_offer_outlined),
                    SizedBox(width: w * 0.02),
                    Expanded(
                      child: Text(
                        'جرّب تزيد الكمية من تحت، والسعر الكلي رح يتحدث مباشرة.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: cs.onSurface.withOpacity(0.8),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              SizedBox(height: h * 0.02),
            ],
          ),
        ),
      ),
    );
  }
}
