import 'api_client.dart';

class CartApi {
  static Future<Map<String, dynamic>> getCart() async {
    return ApiClient.get('/cart');
  }

  static Future<Map<String, dynamic>> addItem({
    required String productId,
    int quantity = 1,
  }) async {
    return ApiClient.post('/cart', body: {
      'product_id': productId,
      'quantity': quantity,
    });
  }

  static Future<Map<String, dynamic>> updateItem(String itemId, int quantity) async {
    return ApiClient.put('/cart/$itemId', body: {'quantity': quantity});
  }

  static Future<void> removeItem(String itemId) async {
    await ApiClient.delete('/cart/$itemId');
  }

  static Future<void> clearCart() async {
    await ApiClient.delete('/cart');
  }
}
