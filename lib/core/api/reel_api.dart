import 'api_client.dart';

class ReelApi {
  static Future<Map<String, dynamic>> listReels({
    int page = 1,
    int perPage = 20,
    String? category,
    String? storeId,
    String? search,
    bool followingOnly = false,
  }) async {
    final params = <String, String>{
      'page': '$page',
      'per_page': '$perPage',
    };
    if (category != null) params['category'] = category;
    if (storeId != null) params['store_id'] = storeId;
    if (search != null && search.isNotEmpty) params['search'] = search;
    if (followingOnly) params['following_only'] = 'true';
    return ApiClient.get('/reels', queryParams: params, auth: followingOnly);
  }

  static Future<Map<String, dynamic>> forYouReels({
    List<String> interests = const [],
    int page = 1,
    int perPage = 20,
  }) async {
    final params = <String, String>{
      'page': '$page',
      'per_page': '$perPage',
    };
    if (interests.isNotEmpty) {
      params['interests'] = interests.join(',');
    }
    return ApiClient.get('/reels/for-you', queryParams: params, auth: false);
  }

  @Deprecated('No backend route. Trending discovery lives in GET /feed '
      '(surface=explore) — see docs/discovery/FEED_API_CONTRACT.md.')
  static Future<List<dynamic>> trendingReels() async {
    final result = await ApiClient.get('/reels/trending', auth: false);
    return result['data'] as List<dynamic>;
  }

  static Future<Map<String, dynamic>> createReel({
    required String title,
    required String videoUrl,
    String? subtitle,
  }) async {
    return ApiClient.post('/reels', body: {
      'title': title,
      'video_url': videoUrl,
      if (subtitle != null) 'subtitle': subtitle,
    });
  }

  static Future<Map<String, dynamic>> toggleLike(String reelId) async {
    return ApiClient.post('/reels/$reelId/like');
  }

  static Future<Map<String, dynamic>> toggleSave(String reelId) async {
    return ApiClient.post('/reels/$reelId/save');
  }

  static Future<void> recordView(String reelId, {int watchTime = 0, bool isCompleted = false}) async {
    // Send auth opportunistically — the backend uses `get_optional_user`
    // so signed-in users get their view attributed (powering analytics
    // like "videos hamza watched"), but guests work fine too. Setting
    // `auth: true` lets ApiClient attach the bearer token if present
    // without 401-ing when it's not.
    await ApiClient.post(
      '/reels/$reelId/view',
      queryParams: {
        'watch_time': '$watchTime',
        'is_completed': '$isCompleted',
      },
      auth: true,
    );
  }

  @Deprecated('No backend route. Tag clicks are item_opened events — use '
      'FeedInteractionLogger (POST /events).')
  static Future<void> clickReelTag(String reelId) async {
    await ApiClient.post('/reels/$reelId/click', auth: true);
  }
}
