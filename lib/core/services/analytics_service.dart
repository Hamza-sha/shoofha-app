import 'package:firebase_analytics/firebase_analytics.dart';

/// Analytics service tracking business funnel events for Shoofha.
///
/// Events tracked:
///   store_view, product_view, follow_store, share_store,
///   start_checkout, payment_success, chat_started, order_completed,
///   reel_view, add_to_cart, search, signup_complete, login
class AnalyticsService {
  static final FirebaseAnalytics _analytics = FirebaseAnalytics.instance;

  static FirebaseAnalyticsObserver get observer =>
      FirebaseAnalyticsObserver(analytics: _analytics);

  // ── Screen Tracking ──

  static Future<void> logScreenView(String screenName) async {
    await _analytics.logScreenView(screenName: screenName);
  }

  // ── Auth Events ──

  static Future<void> logSignUp(String method) async {
    await _analytics.logSignUp(signUpMethod: method);
  }

  static Future<void> logLogin(String method) async {
    await _analytics.logLogin(loginMethod: method);
  }

  static Future<void> logGuestEntry() async {
    await _analytics.logEvent(name: 'guest_entry');
  }

  // ── Store Events ──

  static Future<void> logStoreView({
    required String storeId,
    required String storeName,
    String? category,
  }) async {
    await _analytics.logEvent(
      name: 'store_view',
      parameters: {
        'store_id': storeId,
        'store_name': storeName,
        if (category != null) 'category': category,
      },
    );
  }

  static Future<void> logFollowStore({
    required String storeId,
    required bool followed,
  }) async {
    await _analytics.logEvent(
      name: 'follow_store',
      parameters: {
        'store_id': storeId,
        'action': followed ? 'follow' : 'unfollow',
      },
    );
  }

  static Future<void> logShareStore({
    required String storeId,
    String? method,
  }) async {
    await _analytics.logShare(
      contentType: 'store',
      itemId: storeId,
      method: method ?? 'link',
    );
  }

  // ── Product Events ──

  static Future<void> logProductView({
    required String productId,
    required String productName,
    required String storeId,
    double? price,
  }) async {
    await _analytics.logViewItem(
      items: [
        AnalyticsEventItem(
          itemId: productId,
          itemName: productName,
          affiliation: storeId,
          price: price,
        ),
      ],
    );
  }

  static Future<void> logAddToCart({
    required String productId,
    required String productName,
    required double price,
    int quantity = 1,
  }) async {
    await _analytics.logAddToCart(
      items: [
        AnalyticsEventItem(
          itemId: productId,
          itemName: productName,
          price: price,
          quantity: quantity,
        ),
      ],
      value: price * quantity,
      currency: 'JOD',
    );
  }

  static Future<void> logWishlist({
    required String productId,
    required String productName,
  }) async {
    await _analytics.logAddToWishlist(
      items: [
        AnalyticsEventItem(
          itemId: productId,
          itemName: productName,
        ),
      ],
    );
  }

  // ── Reel Events ──

  static Future<void> logReelView({
    required String reelId,
    required String storeId,
  }) async {
    await _analytics.logEvent(
      name: 'reel_view',
      parameters: {
        'reel_id': reelId,
        'store_id': storeId,
      },
    );
  }

  static Future<void> logShareReel({
    required String reelId,
    String? method,
  }) async {
    await _analytics.logShare(
      contentType: 'reel',
      itemId: reelId,
      method: method ?? 'link',
    );
  }

  // ── Checkout / Order Events ──

  static Future<void> logStartCheckout({
    required double total,
    required int itemCount,
    String? coupon,
  }) async {
    await _analytics.logBeginCheckout(
      value: total,
      currency: 'JOD',
      coupon: coupon,
    );
  }

  static Future<void> logPaymentSuccess({
    required String orderId,
    required double total,
    required String paymentMethod,
  }) async {
    await _analytics.logPurchase(
      transactionId: orderId,
      value: total,
      currency: 'JOD',
      shipping: 0,
      tax: 0,
    );
    await _analytics.logEvent(
      name: 'payment_success',
      parameters: {
        'order_id': orderId,
        'payment_method': paymentMethod,
        'total': total,
      },
    );
  }

  static Future<void> logOrderCompleted({
    required String orderId,
    required double total,
  }) async {
    await _analytics.logEvent(
      name: 'order_completed',
      parameters: {
        'order_id': orderId,
        'total': total,
      },
    );
  }

  // ── Chat Events ──

  static Future<void> logChatStarted({
    required String storeId,
  }) async {
    await _analytics.logEvent(
      name: 'chat_started',
      parameters: {'store_id': storeId},
    );
  }

  // ── Search Events ──

  static Future<void> logSearch(String query) async {
    await _analytics.logSearch(searchTerm: query);
  }

  // ── Review Events ──

  static Future<void> logReviewSubmitted({
    required String storeId,
    required double rating,
  }) async {
    await _analytics.logEvent(
      name: 'review_submitted',
      parameters: {
        'store_id': storeId,
        'rating': rating,
      },
    );
  }

  // ── User Properties ──

  static Future<void> setUserRole(String role) async {
    await _analytics.setUserProperty(name: 'user_role', value: role);
  }

  static Future<void> setUserCity(String city) async {
    await _analytics.setUserProperty(name: 'city', value: city);
  }

  static Future<void> setUserId(String? userId) async {
    await _analytics.setUserId(id: userId);
  }
}
