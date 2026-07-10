import 'api_client.dart';

class AdminApi {
  static Future<Map<String, dynamic>> getDashboard() async {
    return ApiClient.get('/admin/dashboard');
  }

  static Future<Map<String, dynamic>> getStores() async {
    return ApiClient.get('/admin/stores');
  }

  static Future<Map<String, dynamic>> getUsers() async {
    return ApiClient.get('/admin/users');
  }

  static Future<Map<String, dynamic>> getReels() async {
    return ApiClient.get('/admin/reels');
  }

  static Future<Map<String, dynamic>> getActivity() async {
    return ApiClient.get('/admin/activity');
  }

  // ─── Verification queue ────────────────────────────────────────

  /// FIFO list of stores waiting for KYC review.
  static Future<Map<String, dynamic>> getPendingVerifications() async {
    return ApiClient.get('/admin/stores/pending-verification');
  }

  /// Approve a store's KYC submission. Store becomes public + can take orders.
  static Future<Map<String, dynamic>> approveStore(String storeId) async {
    return ApiClient.post('/admin/stores/$storeId/approve');
  }

  /// Reject a store's KYC submission with a reason. Merchant can re-submit.
  static Future<Map<String, dynamic>> rejectStore(
    String storeId, {
    required String reason,
  }) async {
    return ApiClient.post('/admin/stores/$storeId/reject', body: {
      'reason': reason,
    });
  }
}
