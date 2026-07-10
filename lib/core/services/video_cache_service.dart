import 'package:video_player/video_player.dart';
import 'package:cached_video_player_plus/cached_video_player_plus.dart';

class VideoCacheService {
  /// Gets a video controller for the given URL.
  /// Uses CachedVideoPlayerPlus for MP4s, but falls back to standard VideoPlayer for HLS (.m3u8).
  /// The caller must call initialize().
  static Future<dynamic> getControllerFor(String url) async {
    final uri = Uri.parse(url);
    if (url.contains('.m3u8')) {
      // HLS cannot be cached locally as a single file, rely on CDN edge caching.
      return VideoPlayerController.networkUrl(uri);
    }
    
    return CachedVideoPlayerPlus.networkUrl(
      uri,
      invalidateCacheIfOlderThan: const Duration(days: 7),
    );
  }

  /// Pre-caches a list of video URLs in the background.
  static void preCacheVideos(List<String> urls) {
    for (final url in urls) {
      if (url.contains('.m3u8')) {
        // Skip local caching for HLS streams
        continue;
      }
      CachedVideoPlayerPlus.preCacheVideo(Uri.parse(url));
    }
  }
}
