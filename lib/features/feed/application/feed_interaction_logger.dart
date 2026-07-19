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
