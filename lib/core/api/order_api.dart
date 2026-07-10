import 'api_client.dart';

class OrderApi {
  static Future<Map<String, dynamic>> listOrders() async {
    return ApiClient.get('/orders');
  }

  static Future<Map<String, dynamic>> getOrder(String orderId) async {
    return ApiClient.get('/orders/$orderId');
  }

  static Future<Map<String, dynamic>> createOrder({
    required String storeId,
    required List<Map<String, dynamic>> items,
    String? deliveryAddress,
    String? notes,
    String? paymentMethod,
  }) async {
    return ApiClient.post('/orders', body: {
      'store_id': storeId,
      'items': items,
      if (deliveryAddress != null) 'delivery_address': deliveryAddress,
      if (notes != null) 'notes': notes,
      if (paymentMethod != null) 'payment_method': paymentMethod,
    });
  }

  static Future<List<Map<String, dynamic>>> listMerchantOrders({String? status}) async {
    final params = <String, String>{};
    if (status != null) params['status'] = status;
    final res = await ApiClient.get('/orders/merchant', queryParams: params.isNotEmpty ? params : null);
    final orders = res['orders'];
    if (orders == null) return [];
    return List<Map<String, dynamic>>.from(orders);
  }

  static Future<void> updateOrderStatus(String orderId, String status) async {
    await ApiClient.put('/orders/$orderId/status?new_status=$status');
  }
}
