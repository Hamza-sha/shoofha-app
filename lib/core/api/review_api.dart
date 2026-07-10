import 'api_client.dart';

class ReviewApi {
  /// Get reviews for a store (public, no auth required)
  static Future<List<dynamic>> getStoreReviews(String storeId, {int page = 1}) async {
    try {
      final result = await ApiClient.get('/reviews/store/$storeId', queryParams: {
        'page': '$page',
      });
      if (result.containsKey('reviews')) return result['reviews'] as List<dynamic>;
      if (result.containsKey('data')) return result['data'] as List<dynamic>;
      return [];
    } on ApiException catch (e) {
      if (e.statusCode == 404) return [];
      rethrow;
    }
  }

  /// Submit a verified-purchase review for a delivered order.
  /// The backend enforces:
  ///  - Order must be delivered
  ///  - Order must be at least 1 hour old
  ///  - Max 5 reviews per user per day
  ///  - One review per order
  ///  - Comment min 10 chars (if provided)
  static Future<Map<String, dynamic>> submitOrderReview({
    required String orderId,
    required double rating,
    String? comment,
    String? videoUrl,
  }) async {
    return ApiClient.post('/reviews', body: {
      'order_id': orderId,
      'rating': rating,
      if (comment != null && comment.isNotEmpty) 'comment': comment,
      if (videoUrl != null && videoUrl.isNotEmpty) 'video_url': videoUrl,
    });
  }

  /// Check if a review exists for a specific order
  static Future<Map<String, dynamic>> getReviewForOrder(String orderId) async {
    try {
      return await ApiClient.get('/reviews/order/$orderId');
    } on ApiException catch (e) {
      if (e.statusCode == 404) return {'has_review': false, 'review': null};
      rethrow;
    }
  }

  /// Legacy: Submit a review for a store (backward compatible)
  static Future<Map<String, dynamic>> submitReview({
    required String storeId,
    required double rating,
    String? comment,
    String? orderId,
    String? videoUrl,
  }) async {
    return ApiClient.post('/stores/$storeId/reviews', body: {
      'rating': rating,
      if (comment != null && comment.isNotEmpty) 'comment': comment,
      if (orderId != null) 'order_id': orderId,
      if (videoUrl != null && videoUrl.isNotEmpty) 'video_url': videoUrl,
    });
  }

  /// Delete a review
  static Future<void> deleteReview(String reviewId) async {
    await ApiClient.delete('/reviews/$reviewId');
  }
}
