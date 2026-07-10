import 'api_client.dart';

class StoreApi {
  static Future<Map<String, dynamic>> listStores({
    int page = 1,
    int perPage = 20,
    String? category,
    String? search,
    double? lat,
    double? lng,
  }) async {
    final params = <String, String>{
      'page': '$page',
      'per_page': '$perPage',
    };
    if (category != null) params['category'] = category;
    if (search != null) params['search'] = search;
    if (lat != null) params['lat'] = '$lat';
    if (lng != null) params['lng'] = '$lng';
    
    return ApiClient.get('/stores', queryParams: params, auth: false);
  }

  static Future<Map<String, dynamic>> getStore(String storeId) async {
    return ApiClient.get('/stores/$storeId', auth: false);
  }

  static Future<Map<String, dynamic>> getMyStore() async {
    return ApiClient.get('/stores/me/store');
  }

  static Future<Map<String, dynamic>> createStore({
    required String name,
    required String category,
    String? description,
    String? phone,
    double? latitude,
    double? longitude,
  }) async {
    return ApiClient.post('/stores', body: {
      'name': name,
      'category': category,
      if (description != null) 'description': description,
      if (phone != null) 'phone': phone,
      if (latitude != null) 'latitude': latitude,
      if (longitude != null) 'longitude': longitude,
    });
  }

  static Future<Map<String, dynamic>> updateStore(
    String storeId,
    Map<String, dynamic> data,
  ) async {
    return ApiClient.put('/stores/$storeId', body: data);
  }

  static Future<Map<String, dynamic>> toggleFollow(String storeId) async {
    return ApiClient.post('/stores/$storeId/follow');
  }

  /// Returns the authenticated user's followed stores. Used by the favorites
  /// screen — replaces the old "filter the mock kStores list" hack which
  /// could never match real backend store IDs.
  static Future<Map<String, dynamic>> getMyFollowing() async {
    return ApiClient.get('/stores/me/following');
  }

  static Future<Map<String, dynamic>> getAnalytics() async {
    return ApiClient.get('/stores/me/analytics');
  }

  // ─── Verification (KYC) ────────────────────────────────────────
  // Status flow: draft → pending → approved (or rejected → re-submit).
  // Only `approved` stores can take orders + appear in public explore.

  /// Returns the current merchant's verification state for the dashboard banner.
  static Future<Map<String, dynamic>> getVerificationStatus() async {
    return ApiClient.get('/stores/me/verification');
  }

  /// Submit KYC docs (commercial register URL, national ID URL, IBAN).
  /// All three URLs must already be uploaded via UploadApi.uploadFile.
  static Future<Map<String, dynamic>> submitVerification({
    required String commercialRegisterUrl,
    required String nationalIdUrl,
    required String iban,
    required String ibanHolderName,
  }) async {
    return ApiClient.post('/stores/me/verification/submit', body: {
      'commercial_register_url': commercialRegisterUrl,
      'national_id_url': nationalIdUrl,
      'iban': iban,
      'iban_holder_name': ibanHolderName,
    });
  }
}
