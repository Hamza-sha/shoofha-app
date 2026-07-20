// lib/features/feed/application/feed_interaction_logger.dart
//
// The single place interaction/telemetry events are constructed
// (EVENT_TAXONOMY_V1). UI code calls one semantic method; the logger owns
// event ids, session boundaries, impression dedup, batching and retry.
//
// Semantics (mirrors docs/discovery/EVENT_TAXONOMY_V1.md):
//  • session_id: uuid, rotated after 30 min of inactivity or an account
//    switch. Sent on every event.
//  • item_impression: at most ONCE per (session, feed_request, item) — the
//    item became the active card in the pager.
//  • item_visible_2s: fired if the same item is still active 2 s later.
//  • Batching: flushed when 20 events queue up or every 15 s, whichever
//    first. Failed batches stay queued (server dedups by event_id, so
//    retries are safe). Queue is capped; oldest events drop first.
//  • Guests/no active account: events are discarded (endpoint is
//    account-scoped by design — no anonymous telemetry).

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import 'package:shoofha/core/api/api_client.dart';
import 'package:shoofha/core/api/feed_api.dart';
import 'package:shoofha/features/feed/domain/discovery_feed_models.dart';

typedef FeedEventSender = Future<Map<String, dynamic>> Function(
    List<Map<String, dynamic>> events);

class FeedInteractionLogger {
  FeedInteractionLogger({FeedEventSender? sender, bool Function()? canSend})
      : _sender = sender ?? FeedApi.sendEvents,
        _canSend = canSend ??
            (() =>
                ApiClient.activeAccountId != null &&
                ApiClient.activeAccountId!.isNotEmpty);

  static const int batchSize = 20;
  static const int maxQueue = 500;
  static const Duration flushInterval = Duration(seconds: 15);
  static const Duration sessionGap = Duration(minutes: 30);
  static const Duration visibleThreshold = Duration(seconds: 2);

  final FeedEventSender _sender;
  final bool Function() _canSend;
  final _uuid = const Uuid();

  final List<Map<String, dynamic>> _queue = [];
  final Set<String> _impressionKeys = {};
  String _sessionId = const Uuid().v4();
  DateTime _lastActivity = DateTime.now();
  Timer? _flushTimer;
  Timer? _visibleTimer;
  String? _activeItemKey;
  bool _flushing = false;

  String get sessionId => _sessionId;
  @visibleForTesting
  int get queueLength => _queue.length;

  // ---------------- session boundaries ----------------

  void _touchSession() {
    final now = DateTime.now();
    if (now.difference(_lastActivity) > sessionGap) {
      _rotateSession();
    }
    _lastActivity = now;
  }

  void _rotateSession() {
    _sessionId = _uuid.v4();
    _impressionKeys.clear();
  }

  /// Must be called BEFORE the account header changes so queued events are
  /// attributed to the account that produced them.
  Future<void> onAccountSwitching() async {
    _visibleTimer?.cancel();
    _activeItemKey = null;
    await flush();
    _queue.clear(); // whatever could not be sent must not leak across accounts
    _rotateSession();
  }

  // ---------------- semantic entry points ----------------

  void logFeedRequested({required String surface}) =>
      _enqueue({'event_type': 'feed_requested', 'surface': surface});

  void logFeedPageLoaded({
    required String surface,
    required DiscoveryFeedPage page,
    required int latencyMs,
  }) {
    _enqueue({
      'event_type': 'feed_page_loaded',
      'surface': surface,
      'feed_request_id': page.feedRequestId,
      'experiment_id': page.experimentId,
    });
    _enqueue({
      'event_type': 'perf_metric',
      'surface': surface,
      'metric_name': 'feed_request_latency',
      'metric_value': latencyMs.toDouble(),
      'feed_request_id': page.feedRequestId,
    });
  }

  /// The pager landed on [item]. Emits item_impression once per
  /// (session, feed_request, item) and arms the 2-second visibility timer.
  void onActiveItemChanged({
    required DiscoveryFeedItem item,
    required String surface,
    required String? feedRequestId,
    required String? experimentId,
  }) {
    _touchSession();
    _visibleTimer?.cancel();
    _activeItemKey = item.dedupeKey;

    final impressionKey = '$_sessionId|${feedRequestId ?? ''}|${item.dedupeKey}';
    if (_impressionKeys.add(impressionKey)) {
      _enqueue(_itemEvent('item_impression', item, surface, feedRequestId, experimentId));
    }

    _visibleTimer = Timer(visibleThreshold, () {
      if (_activeItemKey == item.dedupeKey) {
        _enqueue(_itemEvent('item_visible_2s', item, surface, feedRequestId, experimentId));
      }
    });
  }

  void logItemOpened({
    required DiscoveryFeedItem item,
    required String surface,
    String? feedRequestId,
    String? experimentId,
  }) =>
      _enqueue(_itemEvent('item_opened', item, surface, feedRequestId, experimentId));

  void logStoreOpened({
    required DiscoveryFeedItem item,
    required String surface,
    String? feedRequestId,
    String? experimentId,
  }) =>
      _enqueue(_itemEvent('store_opened', item, surface, feedRequestId, experimentId));

  /// Generic taxonomy event. Prefer the semantic wrappers; this is the single
  /// funnel they all share (the UI never builds raw maps).
  void logEvent(
    String eventType, {
    String? surface,
    String? itemId,
    String? itemType,
    String? storeId,
    int? position,
    String? candidateSource,
    String? reasonCode,
    String? feedRequestId,
    String? experimentId,
    int? watchTimeMs,
  }) =>
      _enqueue({
        'event_type': eventType,
        'surface': surface,
        'item_id': itemId,
        'item_type': itemType,
        'store_id': storeId,
        'position': position,
        'candidate_source': candidateSource,
        'reason_code': reasonCode,
        'feed_request_id': feedRequestId,
        'experiment_id': experimentId,
        'watch_time_ms': watchTimeMs,
      });

  // ---- commerce ----
  void logProductOpened(String productId, {String? storeId, String surface = 'products'}) =>
      logEvent('product_opened', itemId: productId, itemType: 'product', storeId: storeId, surface: surface);
  void logProductSaved(String productId, {bool saved = true, String? storeId, String? surface}) =>
      logEvent(saved ? 'product_saved' : 'product_unsaved',
          itemId: productId, itemType: 'product', storeId: storeId, surface: surface);
  void logCartChanged(String productId, {required bool added, String? storeId, String? surface}) =>
      logEvent(added ? 'add_to_cart' : 'remove_from_cart',
          itemId: productId, itemType: 'product', storeId: storeId, surface: surface);
  void logCheckoutStarted({String? surface}) => logEvent('checkout_started', surface: surface);

  /// Server-confirmed: call ONLY after the backend returned the real order id.
  void logOrderCreated(String orderId, {String? storeId}) =>
      logEvent('order_created', itemId: orderId, storeId: storeId, surface: 'checkout');

  // ---- social ----
  void logFollowChanged(String storeId, {required bool followed, String? surface}) =>
      logEvent(followed ? 'follow_created' : 'follow_removed',
          itemId: storeId, itemType: 'store', storeId: storeId, surface: surface);
  void logShareClicked({String? itemId, String? itemType, String? storeId, String? surface}) =>
      logEvent('share_clicked', itemId: itemId, itemType: itemType, storeId: storeId, surface: surface);
  void logCommentsOpened({String? itemId, String? itemType, String? storeId, String? surface}) =>
      logEvent('comments_opened', itemId: itemId, itemType: itemType, storeId: storeId, surface: surface);

  // ---- negative feedback (also drives the server eligibility gate) ----
  void logNegativeFeedback(
    String eventType, {
    required DiscoveryFeedItem item,
    required String surface,
    String? reasonCode,
    String? feedRequestId,
    String? experimentId,
  }) {
    assert(eventType == 'content_hidden' ||
        eventType == 'content_reported' ||
        eventType == 'not_interested');
    final event = _itemEvent(eventType, item, surface, feedRequestId, experimentId);
    if (reasonCode != null) event['reason_code'] = reasonCode;
    _enqueue(event);
    // The gate must see it before the next feed page — flush eagerly.
    unawaited(flush());
  }

  // ---- notifications ----
  void logNotificationReceived(String notificationId) =>
      logEvent('notification_received', itemId: notificationId, surface: 'notifications');
  void logNotificationOpened(String notificationId) =>
      logEvent('notification_opened', itemId: notificationId, surface: 'notifications');

  // ---- video (rate-limited) ----
  static const List<double> _progressQuartiles = [0.25, 0.5, 0.75];
  final Map<String, Set<int>> _sentQuartiles = {};
  final Map<String, bool> _videoCompleted = {};

  void logVideoStarted(DiscoveryFeedItem item,
          {required String surface, String? feedRequestId, String? experimentId}) =>
      _enqueue(_itemEvent('video_started', item, surface, feedRequestId, experimentId));

  /// Emits video_progress ONLY when a new quartile (25/50/75%) is crossed and
  /// video_completed once per loop at ≥95% (or player end). Loops after a
  /// completion emit video_replayed and re-arm the quartiles.
  void logVideoProgress(
    DiscoveryFeedItem item, {
    required String surface,
    required int positionMs,
    required int durationMs,
    String? feedRequestId,
    String? experimentId,
  }) {
    if (durationMs <= 0) return;
    final key = '$_sessionId|${item.dedupeKey}';
    final fraction = positionMs / durationMs;

    final sent = _sentQuartiles.putIfAbsent(key, () => <int>{});
    for (var q = 0; q < _progressQuartiles.length; q++) {
      if (fraction >= _progressQuartiles[q] && sent.add(q)) {
        final event =
            _itemEvent('video_progress', item, surface, feedRequestId, experimentId);
        event['watch_time_ms'] = positionMs;
        _enqueue(event);
      }
    }

    if (fraction >= 0.95 && (_videoCompleted[key] != true)) {
      _videoCompleted[key] = true;
      final event =
          _itemEvent('video_completed', item, surface, feedRequestId, experimentId);
      event['watch_time_ms'] = positionMs;
      _enqueue(event);
    }

    // Loop restarted after completion → replay + fresh quartiles.
    if (fraction < 0.05 && _videoCompleted[key] == true) {
      _videoCompleted[key] = false;
      sent.clear();
      _enqueue(_itemEvent('video_replayed', item, surface, feedRequestId, experimentId));
    }
  }

  // ---- client performance samples ----
  void logPerfMetric(String metricName, double value, {String? surface}) =>
      _enqueue({
        'event_type': 'perf_metric',
        'surface': surface,
        'metric_name': metricName,
        'metric_value': value,
      });

  Map<String, dynamic> _itemEvent(
    String type,
    DiscoveryFeedItem item,
    String surface,
    String? feedRequestId,
    String? experimentId,
  ) =>
      {
        'event_type': type,
        'surface': surface,
        'item_id': item.id,
        'item_type': item.itemType,
        'store_id': item.storeId,
        'position': item.position,
        'candidate_source': item.candidateSource,
        'reason_code': item.reasonCode,
        'feed_request_id': feedRequestId,
        'experiment_id': experimentId,
      };

  // ---------------- queue + flush ----------------

  void _enqueue(Map<String, dynamic> event) {
    if (!_canSend()) return; // account-scoped telemetry only
    _touchSession();

    _queue.add({
      'event_id': _uuid.v4(),
      'event_version': 1,
      'session_id': _sessionId,
      'occurred_at': DateTime.now().toUtc().toIso8601String(),
      ...(event..removeWhere((_, v) => v == null)),
    });

    if (_queue.length > maxQueue) {
      _queue.removeRange(0, _queue.length - maxQueue);
    }
    if (_queue.length >= batchSize) {
      unawaited(flush());
    } else {
      _flushTimer ??= Timer(flushInterval, () => unawaited(flush()));
    }
  }

  Future<void> flush() async {
    _flushTimer?.cancel();
    _flushTimer = null;
    if (_flushing || _queue.isEmpty || !_canSend()) return;
    _flushing = true;
    try {
      final batch = _queue.take(batchSize).toList();
      await _sender(batch);
      _queue.removeRange(0, batch.length);
      if (_queue.isNotEmpty) {
        _flushTimer = Timer(const Duration(milliseconds: 200), () => unawaited(flush()));
      }
    } catch (e) {
      // Keep events queued; event_id idempotency makes the retry safe.
      debugPrint('[FeedInteractionLogger] flush failed (will retry): $e');
      _flushTimer = Timer(flushInterval, () => unawaited(flush()));
    } finally {
      _flushing = false;
    }
  }

  void dispose() {
    _flushTimer?.cancel();
    _visibleTimer?.cancel();
  }
}

final feedInteractionLoggerProvider = Provider<FeedInteractionLogger>((ref) {
  final logger = FeedInteractionLogger();
  ref.onDispose(logger.dispose);
  return logger;
});
