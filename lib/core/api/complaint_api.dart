import 'api_client.dart';

class ComplaintApi {
  static Future<List<dynamic>> listComplaints() async {
    final result = await ApiClient.get('/complaints');
    return (result['data'] as List?) ?? [];
  }

  static Future<Map<String, dynamic>> submitComplaint({
    required String subject,
    required String description,
    String? orderId,
    String? storeId,
  }) async {
    return ApiClient.post('/complaints', body: {
      'subject': subject,
      'description': description,
      if (orderId != null) 'order_id': orderId,
      if (storeId != null) 'store_id': storeId,
    });
  }
}
