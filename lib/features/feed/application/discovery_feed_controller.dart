// lib/features/feed/application/discovery_feed_controller.dart
//
// Account-scoped, cursor-paginated discovery feed state (SD1).
//
// Account isolation by construction: the provider family watches the ACTIVE
// account id — switching accounts rebuilds the controller with a fresh,
// empty, loading state, so the previous account's feed can never flash or
// leak. autoDispose drops the old account's state entirely.

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:shoofha/core/api/api_client.dart';
import 'package:shoofha/core/api/feed_api.dart';
import 'package:shoofha/features/accounts/application/active_account_notifier.dart';
import 'package:shoofha/features/feed/application/feed_interaction_logger.dart';
import 'package:shoofha/features/feed/application/feed_state.dart' show FeedReel;
import 'package:shoofha/features/feed/domain/discovery_feed_models.dart';

typedef FeedPageFetcher = Future<Map<String, dynamic>> Function({
  required String surface,
  String? cursor,
  int limit,
});

@immutable
class DiscoveryFeedState {
  final String surface;

  /// The account this state belongs to (null = guest → feed disabled).
  final String? accountId;
  final List<DiscoveryFeedItem> items;

  /// Legacy-card projection of reel items (same order), so the existing
  /// FeedReelCard renders without UI changes.
  final List<FeedReel> reels;
  final String? nextCursor;
  final bool hasMore;
  final bool isLoading;
  final bool isLoadingMore;
  final String? feedRequestId;
  final String? experimentId;
  final String? error;

  const DiscoveryFeedState({
    required this.surface,
    required this.accountId,
    this.items = const [],
    this.reels = const [],
    this.nextCursor,
    this.hasMore = true,
    this.isLoading = false,
    this.isLoadingMore = false,
    this.feedRequestId,
    this.experimentId,
    this.error,
  });

  DiscoveryFeedState copyWith({
    List<DiscoveryFeedItem>? items,
    List<FeedReel>? reels,
    String? Function()? nextCursor,
    bool? hasMore,
    bool? isLoading,
    bool? isLoadingMore,
    String? feedRequestId,
    String? experimentId,
    String? Function()? error,
  }) {
    return DiscoveryFeedState(
      surface: surface,
      accountId: accountId,
      items: items ?? this.items,
      reels: reels ?? this.reels,
      nextCursor: nextCursor != null ? nextCursor() : this.nextCursor,
      hasMore: hasMore ?? this.hasMore,
      isLoading: isLoading ?? this.isLoading,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      feedRequestId: feedRequestId ?? this.feedRequestId,
      experimentId: experimentId ?? this.experimentId,
      error: error != null ? error() : this.error,
    );
  }
}

class DiscoveryFeedController extends StateNotifier<DiscoveryFeedState> {
  DiscoveryFeedController({
    required String surface,
    required String? accountId,
    required FeedInteractionLogger logger,
    FeedPageFetcher? fetcher,
    int pageSize = 15,
    bool autoLoad = true,
  })  : _logger = logger,
        _fetcher = fetcher ?? _defaultFetcher,
        _pageSize = pageSize,
        super(DiscoveryFeedState(surface: surface, accountId: accountId)) {
    if (autoLoad && accountId != null) {
      loadFirstPage();
    }
  }

  static Future<Map<String, dynamic>> _defaultFetcher({
    required String surface,
    String? cursor,
    int limit = 15,
  }) =>
      FeedApi.fetchPage(
        surface: surface,
        cursor: cursor,
        limit: limit,
        // Home surfaces (home_for_you / home_following) render the vertical
        // reels pager; other surfaces carry their own item-type mix.
        contentTypes: surface.startsWith('home') ? 'reel' : null,
      );

  final FeedInteractionLogger _logger;
  final FeedPageFetcher _fetcher;
  final int _pageSize;
  bool _inFlight = false;
  bool _recoveringExpiredCursor = false;

  Future<void> loadFirstPage() => _load(reset: true);

  Future<void> refresh() => _load(reset: true);

  /// Guarded: concurrent calls, end-of-feed and guest mode are no-ops.
  Future<void> loadMore() async {
    if (_inFlight || !state.hasMore || state.accountId == null) return;
    await _load(reset: false);
  }

  Future<void> _load({required bool reset}) async {
    if (_inFlight || state.accountId == null) return;
    _inFlight = true;
    state = reset
        ? state.copyWith(
            isLoading: true,
            hasMore: true,
            nextCursor: () => null,
            error: () => null,
          )
        : state.copyWith(isLoadingMore: true);

    final stopwatch = Stopwatch()..start();
    _logger.logFeedRequested(surface: state.surface);
    try {
      final json = await _fetcher(
        surface: state.surface,
        cursor: reset ? null : state.nextCursor,
        limit: _pageSize,
      );
      final page = DiscoveryFeedPage.fromJson(json);
      stopwatch.stop();
      _logger.logFeedPageLoaded(
        surface: state.surface,
        page: page,
        latencyMs: stopwatch.elapsedMilliseconds,
      );

      // Cross-page dedup: an entity must never render twice, even if the
      // ranked list shifted between cursor requests.
      final known = reset
          ? <String>{}
          : state.items.map((i) => i.dedupeKey).toSet();
      final fresh =
          page.items.where((i) => known.add(i.dedupeKey)).toList();

      final items = reset ? fresh : [...state.items, ...fresh];
      state = state.copyWith(
        items: items,
        reels: [
          for (final i in items)
            if (i.reel != null) i.reel!.toFeedReel(),
        ],
        nextCursor: () => page.nextCursor,
        hasMore: page.hasMore,
        isLoading: false,
        isLoadingMore: false,
        feedRequestId: page.feedRequestId,
        experimentId: page.experimentId,
        error: () => null,
      );
    } catch (e) {
      stopwatch.stop();
      // FEED_CURSOR_EXPIRED (410): the server ended this pagination session
      // (TTL or experiment change). Recover ONCE with a full refresh — two
      // assemblies must never be mixed, so appending is not an option.
      if (e is ApiException &&
          e.statusCode == 410 &&
          !reset &&
          !_recoveringExpiredCursor) {
        _recoveringExpiredCursor = true;
        _inFlight = false;
        try {
          await _load(reset: true);
        } finally {
          _recoveringExpiredCursor = false;
        }
        return;
      }
      debugPrint('[DiscoveryFeedController] load failed: $e');
      state = state.copyWith(
        isLoading: false,
        isLoadingMore: false,
        error: () => e is ApiException ? e.message : 'تعذر تحميل الفيد',
      );
    } finally {
      _inFlight = false;
    }
  }

  /// Pager landed on [index]; logs impression/visibility via the logger.
  void onActiveIndexChanged(int index) {
    if (index < 0 || index >= state.items.length) return;
    _logger.onActiveItemChanged(
      item: state.items[index],
      surface: state.surface,
      feedRequestId: state.feedRequestId,
      experimentId: state.experimentId,
    );
  }

  DiscoveryFeedItem? itemById(String id) {
    for (final item in state.items) {
      if (item.id == id) return item;
    }
    return null;
  }

  /// Optimistic removal after hide/report/not-interested. The server gate
  /// (AccountContentFeedback) makes it permanent; no rollback is needed —
  /// the event queue retries idempotently until the backend has it.
  void removeItemLocally(String id) {
    final items = state.items.where((i) => i.id != id).toList();
    state = state.copyWith(
      items: items,
      reels: [
        for (final i in items)
          if (i.reel != null) i.reel!.toFeedReel(),
      ],
    );
  }

  /// Routes FeedReelCard video callbacks into the logger with full item
  /// context (the widget never talks to the logger directly).
  void onVideoEvent(String itemId, String type, {int? positionMs, int? durationMs}) {
    final item = itemById(itemId);
    if (item == null) return;
    switch (type) {
      case 'video_started':
        _logger.logVideoStarted(item,
            surface: state.surface,
            feedRequestId: state.feedRequestId,
            experimentId: state.experimentId);
        break;
      case 'video_position':
        _logger.logVideoProgress(item,
            surface: state.surface,
            positionMs: positionMs ?? 0,
            durationMs: durationMs ?? 0,
            feedRequestId: state.feedRequestId,
            experimentId: state.experimentId);
        break;
      case 'video_first_frame':
        _logger.logPerfMetric('video_first_frame', (positionMs ?? 0).toDouble(),
            surface: state.surface);
        break;
    }
  }
}

/// How many upcoming reel videos the home pager pre-caches (bounded policy —
/// full files are never mass-prefetched).
const int feedVideoPrefetchCount = 3;

/// Family keyed by surface; the ACTIVE account id is a watched dependency,
/// so an account switch rebuilds state from scratch (no stale flash).
final discoveryFeedProvider = StateNotifierProvider.autoDispose
    .family<DiscoveryFeedController, DiscoveryFeedState, String>((ref, surface) {
  final accountId =
      ref.watch(activeAccountProvider.select((s) => s.activeAccount?.id)) ??
          ApiClient.activeAccountId;
  return DiscoveryFeedController(
    surface: surface,
    accountId: accountId,
    logger: ref.watch(feedInteractionLoggerProvider),
  );
});
