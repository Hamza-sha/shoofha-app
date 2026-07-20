// lib/features/cart/application/cart_controller.dart

import 'dart:convert';
import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shoofha/core/api/cart_api.dart';
import 'package:shoofha/features/feed/application/feed_interaction_logger.dart';
import 'package:shoofha/features/store/domain/store_models.dart';

/// SharedPreferences key holding a JSON-serialized list of cart items,
/// so the cart survives app restarts. Each item is `{productId, storeId,
/// name, price, description, color, quantity}` — enough to rebuild a
/// CartItem without needing a backend round-trip on boot.
const _kPersistedCart = 'shoofha_cart_v1';

class CartItem {
  final StoreProduct product;
  final int quantity;
  final String? originReelId;

  CartItem({required this.product, required this.quantity, this.originReelId});

  double get totalPrice => product.price * quantity;

  CartItem copyWith({int? quantity, String? originReelId}) {
    return CartItem(
      product: product,
      quantity: quantity ?? this.quantity,
      originReelId: originReelId ?? this.originReelId,
    );
  }

  Map<String, dynamic> toJson() => {
        'productId': product.id,
        'storeId': product.storeId,
        'name': product.name,
        'price': product.price,
        'description': product.description,
        'color': product.color.toARGB32(),
        'quantity': quantity,
        if (originReelId != null) 'originReelId': originReelId,
      };

  static CartItem? fromJson(Map<String, dynamic> m) {
    try {
      return CartItem(
        product: StoreProduct(
          id: (m['productId'] ?? '').toString(),
          storeId: (m['storeId'] ?? '').toString(),
          name: (m['name'] ?? '').toString(),
          price: (m['price'] as num?)?.toDouble() ?? 0.0,
          description: (m['description'] ?? '').toString(),
          color: Color((m['color'] as int?) ?? 0xFF9E9E9E),
        ),
        quantity: (m['quantity'] as num?)?.toInt() ?? 1,
        originReelId: m['originReelId']?.toString(),
      );
    } catch (_) {
      return null;
    }
  }
}

class CartState {
  final List<CartItem> items;

  const CartState({this.items = const []});

  double get subTotal => items.fold(0.0, (sum, item) => sum + item.totalPrice);

  /// Per-store delivery fee: 1.5 JOD × distinct stores in the cart.
  /// (One order is created per store at checkout, each with its own fee.)
  double get deliveryFee => itemsByStore.length * 1.5;

  double get total => subTotal + deliveryFee;

  /// Cart items grouped by `storeId` so checkout can submit one order per
  /// store. Returns a map keyed by storeId with ordered lists (preserves
  /// the order items were added to the cart).
  Map<String, List<CartItem>> get itemsByStore {
    final Map<String, List<CartItem>> grouped = {};
    for (final item in items) {
      grouped.putIfAbsent(item.product.storeId, () => []).add(item);
    }
    return grouped;
  }

  /// True if the cart contains items from more than one store.
  bool get spansMultipleStores => itemsByStore.length > 1;
}

class CartController extends StateNotifier<CartState> {
  CartController({FeedInteractionLogger? logger})
      : _logger = logger,
        super(const CartState()) {
    // Rehydrate the last persisted cart on construction. This is fire-and-
    // forget: the UI can read an empty cart immediately and the persisted
    // items appear a moment later when the SharedPreferences read resolves.
    _restore();
  }

  final FeedInteractionLogger? _logger;

  // ----- Persistence -----

  /// Reads the persisted cart JSON from SharedPreferences and re-emits it
  /// as the current state. Silently ignores malformed data (corruption
  /// from a schema change shouldn't block the app from opening).
  Future<void> _restore() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_kPersistedCart);
      if (raw == null || raw.trim().isEmpty) return;

      final decoded = jsonDecode(raw);
      if (decoded is! List) return;

      final items = <CartItem>[];
      for (final entry in decoded) {
        if (entry is Map<String, dynamic>) {
          final item = CartItem.fromJson(entry);
          if (item != null) items.add(item);
        }
      }
      if (items.isNotEmpty) {
        state = CartState(items: items);
      }
    } catch (_) {
      // Corrupted payload — wipe it so we don't keep failing on boot.
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.remove(_kPersistedCart);
      } catch (_) {}
    }
  }

  /// Writes the current cart state to SharedPreferences. Called after
  /// every mutation so the cart always survives a cold restart.
  Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (state.items.isEmpty) {
        await prefs.remove(_kPersistedCart);
        return;
      }
      final encoded = jsonEncode(state.items.map((i) => i.toJson()).toList());
      await prefs.setString(_kPersistedCart, encoded);
    } catch (_) {
      // Non-fatal — cart is still in-memory.
    }
  }

  // ----- Mutations (each one persists after updating state) -----

  /// إضافة منتج للسلة
  void addItem(StoreProduct product, {int quantity = 1, String? originReelId}) {
    final existingIndex = state.items.indexWhere(
      (i) => i.product.id == product.id,
    );

    if (existingIndex == -1) {
      state = CartState(
        items: [
          ...state.items,
          CartItem(product: product, quantity: quantity, originReelId: originReelId),
        ],
      );
    } else {
      final existing = state.items[existingIndex];
      final updated = existing.copyWith(
        quantity: existing.quantity + quantity,
        originReelId: originReelId ?? existing.originReelId,
      );
      final newItems = [...state.items];
      newItems[existingIndex] = updated;
      state = CartState(items: newItems);
    }
    _persist();
    _logger?.logCartChanged(product.id, added: true, storeId: product.storeId);

    // Background sync
    CartApi.addItem(productId: product.id, quantity: quantity).catchError((_) => <String, dynamic>{});
  }

  /// حذف منتج من السلة
  void removeItem(String productId) {
    state = CartState(
      items: state.items.where((i) => i.product.id != productId).toList(),
    );
    _persist();
    _logger?.logCartChanged(productId, added: false);

    // The backend uses item_id, but our UI uses product_id. 
    // To keep it simple, we re-sync the entire cart state to the server in the background
    // Since the API doesn't have a bulk-sync yet, we just ignore the backend error for now
    // until the backend adds a proper /cart/sync endpoint.
    // For now, if we remove an item, we try to remove it by productId (which might fail if it expects cart_item_id).
    CartApi.removeItem(productId).catchError((_) => <String, dynamic>{});
  }

  /// تغيير الكمية
  void updateQuantity(String productId, int quantity) {
    if (quantity <= 0) {
      removeItem(productId);
      return;
    }

    final index = state.items.indexWhere((i) => i.product.id == productId);
    if (index == -1) return;

    final updated = state.items[index].copyWith(quantity: quantity);
    final newItems = [...state.items];
    newItems[index] = updated;
    state = CartState(items: newItems);
    _persist();
  }

  /// مسح السلة بالكامل
  void clear() {
    state = const CartState(items: []);
    _persist();
    CartApi.clearCart().catchError((_) => <String, dynamic>{});
  }

  /// Remove every item belonging to a given store. Used at checkout after
  /// that store's sub-order is successfully placed, so retries only see
  /// the stores that still need processing.
  void removeItemsForStore(String storeId) {
    state = CartState(
      items: state.items.where((i) => i.product.storeId != storeId).toList(),
    );
    _persist();
  }

  /// مزامنة السلة مع الـ API (لا يؤثر على الحالة المحلية إذا فشل)
  Future<void> syncWithApi() async {
    try {
      final response = await CartApi.getCart();
      final apiItems = response['items'] as List<dynamic>?;
      if (apiItems == null) return;

      final cartItems = <CartItem>[];
      for (final item in apiItems) {
        final map = item as Map<String, dynamic>;
        final colorValue = map['color'] as int? ?? 0xFF9E9E9E;
        final product = StoreProduct(
          id: map['product_id']?.toString() ?? '',
          storeId: map['store_id']?.toString() ?? '',
          name: map['name']?.toString() ?? '',
          price: (map['price'] as num?)?.toDouble() ?? 0.0,
          description: map['description']?.toString() ?? '',
          color: Color(colorValue),
        );
        cartItems.add(CartItem(
          product: product,
          quantity: (map['quantity'] as num?)?.toInt() ?? 1,
          originReelId: map['origin_reel_id']?.toString(),
        ));
      }

      state = CartState(items: cartItems);
      _persist();
    } catch (_) {
      // فشل المزامنة — نستمر بالحالة المحلية بدون خطأ
    }
  }
}

final cartControllerProvider = StateNotifierProvider<CartController, CartState>(
  (ref) => CartController(logger: ref.watch(feedInteractionLoggerProvider)),
);
