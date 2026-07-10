import 'api_client.dart';

class MessageApi {
  static Future<List<dynamic>> getConversations({String role = 'customer'}) async {
    try {
      final result = await ApiClient.get('/messages/conversations', queryParams: {
        'role': role,
      });
      // ApiClient wraps List responses as {'data': [...]}
      if (result.containsKey('data')) return result['data'] as List<dynamic>;
      return [];
    } on ApiException catch (e) {
      if (e.statusCode == 404) return [];
      rethrow;
    }
  }

  static Future<List<dynamic>> getMessages(String conversationId, {int page = 1}) async {
    try {
      final result = await ApiClient.get('/messages/$conversationId', queryParams: {
        'page': '$page',
      });
      if (result.containsKey('data')) return result['data'] as List<dynamic>;
      if (result.containsKey('messages')) return result['messages'] as List<dynamic>;
      return [];
    } on ApiException catch (e) {
      if (e.statusCode == 404) return [];
      rethrow;
    }
  }

  static Future<Map<String, dynamic>> sendMessage(String storeId, String content) async {
    return ApiClient.post('/messages/$storeId/send', body: {'content': content});
  }

  static Future<void> markRead(String conversationId) async {
    try {
      await ApiClient.put('/messages/$conversationId/read');
    } on ApiException catch (e) {
      if (e.statusCode == 404) return;
      rethrow;
    }
  }
}
