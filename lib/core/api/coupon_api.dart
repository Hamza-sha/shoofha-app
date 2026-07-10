import 'api_client.dart';

class CouponApi {
  /// Validate a coupon code and get discount amount
  static Future<Map<String, dynamic>> validateCoupon({
    required String code,
    required double orderTotal,
  }) async {
    return ApiClient.post('/coupons/validate', body: {
      'code': code,
      'order_total': orderTotal,
    });
  }

  /// Mark a coupon as used (call after order is placed)
  static Future<void> useCoupon(String couponId) async {
    await ApiClient.post('/coupons/use', body: {
      'coupon_id': couponId,
    });
  }
}
