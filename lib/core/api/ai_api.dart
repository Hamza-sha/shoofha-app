import 'api_client.dart';

class AiApi {
  static Future<Map<String, dynamic>> getSizingRecommendation({
    String? productId,
    required double height,
    required double weight,
    required int age,
    required String gender,
    required String bodyShape,
  }) async {
    return ApiClient.post('/ai/sizing', body: {
      if (productId != null) 'product_id': productId,
      'height': height,
      'weight': weight,
      'age': age,
      'gender': gender,
      'body_shape': bodyShape,
    });
  }

  static Future<Map<String, dynamic>> updateFashionDna({
    required List<String> stylePreferences,
    required List<String> favoriteColors,
    required List<String> favoriteBrands,
  }) async {
    return ApiClient.post('/ai/fashion-dna', body: {
      'style_preferences': stylePreferences,
      'favorite_colors': favoriteColors,
      'favorite_brands': favoriteBrands,
    });
  }

  static Future<Map<String, dynamic>> getProductDnaMatch(String productId) async {
    return ApiClient.get('/ai/products/$productId/dna-match');
  }
}
