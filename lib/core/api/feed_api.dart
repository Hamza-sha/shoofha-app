import 'api_client.dart';

/// Typed access to the SD1 discovery endpoints:
///   GET  /feed    — account-scoped, cursor-paginated discovery feed
///   POST /events  — batched interaction telemetry (EVENT_TAXONOMY_V1)
/// The active account is selected server-side from the validated
/// X-Shoofha-Account-Id header that ApiClient always attaches.
class FeedApi {
  static Future<Map<String, dynamic>> fetchPage({
    String surface = 'home',
    String? cursor,
    int limit = 15,
    double? lat,
    double? lng,
    String? category,
    String? contentTypes,
  }) {
    final params = <String, String>{
      'surface': surface,
      'limit': '$limit',
      if (cursor != null && cursor.isNotEmpty) 'cursor': cursor,
      if (lat != null) 'lat': '$lat',
      if (lng != null) 'lng': '$lng',
      if (category != null && category.isNotEmpty) 'category': category,
      if (contentTypes != null && contentTypes.isNotEmpty)
        'content_types': contentTypes,
    };
    return ApiClient.get('/feed', queryParams: params);
  }

  /// Sends one telemetry batch. Events carry client-generated `event_id`s —
  /// the server ingests idempotently, so retrying a failed batch is safe.
  static Future<Map<String, dynamic>> sendEvents(
    List<Map<String, dynamic>> events,
  ) {
    return ApiClient.post('/events', body: {'events': events});
  }
}
