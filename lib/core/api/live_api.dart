import 'api_client.dart';

class LiveApi {
  static Future<Map<String, dynamic>> startLiveStream({
    required String title,
    required List<Map<String, dynamic>> products,
  }) async {
    return ApiClient.post('/live/start', body: {
      'title': title,
      'products': products,
    }, auth: true);
  }

  static Future<Map<String, dynamic>> endLiveStream(String streamId) async {
    return ApiClient.post('/live/end/$streamId', auth: true);
  }

  static Future<List<dynamic>> listActiveStreams() async {
    try {
      final res = await ApiClient.get('/live/active', auth: false);
      return res['data'] as List<dynamic>? ?? [];
    } catch (_) {
      return [];
    }
  }

  static Future<Map<String, dynamic>> getStreamDetails(String streamId) async {
    return ApiClient.get('/live/$streamId', auth: false);
  }
}
