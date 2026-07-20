// test/feed_discovery_test.dart
//
// SD1 Flutter-side guarantees: contract parsing, cross-page dedup, guarded
// load-more, impression-once semantics, and account-switch telemetry reset.

import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:shoofha/core/api/api_client.dart' show ApiException;
import 'package:shoofha/features/feed/application/discovery_feed_controller.dart';
import 'package:shoofha/features/feed/application/feed_interaction_logger.dart';
import 'package:shoofha/features/feed/domain/discovery_feed_models.dart';

Map<String, dynamic> reelItemJson(String id, {String store = 's1', int pos = 0}) => {
      'id': id,
      'item_type': 'reel',
      'position': pos,
      'candidate_source': 'following',
      'reason_code': 'FOLLOWING',
      'tracking_token': 'tok_$id',
      'reel': {
        'id': id,
        'store_id': store,
        'store_name': 'Store $store',
        'store_category': 'fashion',
        'video_url': 'https://cdn.example/$id.mp4',
        'caption': 'reel $id',
        'likes_count': 3,
        'views_count': 9,
        'is_saved': false,
        'is_store_followed': true,
      },
    };

Map<String, dynamic> pageJson(List<Map<String, dynamic>> items,
        {String? nextCursor, bool hasMore = false, String rid = 'req1'}) =>
    {
      'items': items,
      'next_cursor': nextCursor,
      'has_more': hasMore,
      'feed_request_id': rid,
      'experiment_id': 'feed_ranking_v1:control',
      'generated_at': DateTime.now().toUtc().toIso8601String(),
      'cache_hint_seconds': 30,
    };

FeedInteractionLogger silentLogger() =>
    FeedInteractionLogger(sender: (_) async => {}, canSend: () => false);

DiscoveryFeedController buildController(FeedPageFetcher fetcher) =>
    DiscoveryFeedController(
      surface: 'home',
      accountId: 'P1',
      logger: silentLogger(),
      fetcher: fetcher,
      autoLoad: false,
    );

void main() {
  group('DiscoveryFeedPage parsing', () {
    test('parses items, cursor and metadata from snake_case contract', () {
      final page = DiscoveryFeedPage.fromJson(pageJson(
        [reelItemJson('r1'), reelItemJson('r2', store: 's2', pos: 1)],
        nextCursor: 'abc',
        hasMore: true,
      ));

      expect(page.items, hasLength(2));
      expect(page.hasMore, isTrue);
      expect(page.nextCursor, 'abc');
      expect(page.feedRequestId, 'req1');
      expect(page.items.first.dedupeKey, 'reel:r1');
      expect(page.items.first.reel!.storeId, 's1');
      expect(page.items.first.reel!.toFeedReel().videoUrl,
          'https://cdn.example/r1.mp4');
    });
  });

  group('DiscoveryFeedController', () {
    test('appends pages via cursor and drops cross-page duplicates', () async {
      var call = 0;
      final controller = buildController(({required surface, cursor, limit = 15}) async {
        call++;
        if (call == 1) {
          return pageJson([reelItemJson('r1'), reelItemJson('r2')],
              nextCursor: 'c2', hasMore: true);
        }
        expect(cursor, 'c2');
        // r2 repeats (ranked list shifted server-side) — must not render twice.
        return pageJson([reelItemJson('r2'), reelItemJson('r3')], hasMore: false);
      });

      await controller.loadFirstPage();
      await controller.loadMore();

      expect(controller.state.items.map((i) => i.id), ['r1', 'r2', 'r3']);
      expect(controller.state.reels, hasLength(3));
      expect(controller.state.hasMore, isFalse);
    });

    test('blocks concurrent load-more requests', () async {
      var calls = 0;
      final gate = Completer<void>();
      final controller = buildController(({required surface, cursor, limit = 15}) async {
        calls++;
        await gate.future;
        return pageJson([reelItemJson('r$calls')], hasMore: true, nextCursor: 'c');
      });

      final first = controller.loadFirstPage();
      final second = controller.loadMore(); // must be a no-op while in flight
      gate.complete();
      await Future.wait([first, second]);

      expect(calls, 1);
    });

    test('guest (no account) never fetches', () async {
      var calls = 0;
      final controller = DiscoveryFeedController(
        surface: 'home',
        accountId: null,
        logger: silentLogger(),
        fetcher: ({required surface, cursor, limit = 15}) async {
          calls++;
          return pageJson([]);
        },
        autoLoad: true,
      );

      await controller.loadMore();
      expect(calls, 0);
      expect(controller.state.items, isEmpty);
    });

    test('expired cursor (410) recovers with ONE full refresh, never mixing',
        () async {
      var calls = 0;
      final controller = buildController(({required surface, cursor, limit = 15}) async {
        calls++;
        if (calls == 1) {
          return pageJson([reelItemJson('r1')], nextCursor: 'c1', hasMore: true);
        }
        if (calls == 2) {
          throw const ApiException(410, 'انتهت صلاحية جلسة التصفح');
        }
        // Recovery must be a FRESH session (no cursor), not a retried append.
        expect(cursor, isNull);
        return pageJson([reelItemJson('r9')], hasMore: false, rid: 'req2');
      });

      await controller.loadFirstPage();
      await controller.loadMore();

      expect(calls, 3);
      expect(controller.state.items.map((i) => i.id), ['r9']);
      expect(controller.state.error, isNull);
      expect(controller.state.feedRequestId, 'req2');
    });

    test('load failure keeps existing items and surfaces error', () async {
      var call = 0;
      final controller = buildController(({required surface, cursor, limit = 15}) async {
        call++;
        if (call == 1) {
          return pageJson([reelItemJson('r1')], nextCursor: 'c2', hasMore: true);
        }
        throw Exception('network down');
      });

      await controller.loadFirstPage();
      await controller.loadMore();

      expect(controller.state.items.map((i) => i.id), ['r1']);
      expect(controller.state.error, isNotNull);
      expect(controller.state.isLoadingMore, isFalse);
    });
  });

  group('FeedInteractionLogger', () {
    test('impression fires once per (session, feed_request, item)', () {
      final sent = <Map<String, dynamic>>[];
      final logger = FeedInteractionLogger(
        sender: (events) async {
          sent.addAll(events);
          return {};
        },
        canSend: () => true,
      );
      final item = DiscoveryFeedItem.fromJson(reelItemJson('r1'));

      fakeAsync((async) {
        logger.onActiveItemChanged(
            item: item, surface: 'home', feedRequestId: 'req1', experimentId: null);
        logger.onActiveItemChanged(
            item: item, surface: 'home', feedRequestId: 'req1', experimentId: null);
        async.elapse(const Duration(seconds: 3)); // arms + fires visible_2s
        logger.flush();
        async.flushMicrotasks();
      });

      final impressions =
          sent.where((e) => e['event_type'] == 'item_impression').toList();
      final visible =
          sent.where((e) => e['event_type'] == 'item_visible_2s').toList();
      expect(impressions, hasLength(1));
      expect(visible, hasLength(1));
      expect(impressions.single['event_id'], isNotEmpty);
      expect(impressions.single['session_id'], logger.sessionId);
      // No identity fields in the payload — the server stamps them.
      expect(impressions.single.containsKey('user_id'), isFalse);
      expect(impressions.single.containsKey('account_id'), isFalse);
    });

    test('visible_2s does not fire if the item lost focus first', () {
      final sent = <Map<String, dynamic>>[];
      final logger = FeedInteractionLogger(
        sender: (events) async {
          sent.addAll(events);
          return {};
        },
        canSend: () => true,
      );
      final r1 = DiscoveryFeedItem.fromJson(reelItemJson('r1'));
      final r2 = DiscoveryFeedItem.fromJson(reelItemJson('r2'));

      fakeAsync((async) {
        logger.onActiveItemChanged(
            item: r1, surface: 'home', feedRequestId: 'req1', experimentId: null);
        async.elapse(const Duration(seconds: 1));
        logger.onActiveItemChanged(
            item: r2, surface: 'home', feedRequestId: 'req1', experimentId: null);
        async.elapse(const Duration(seconds: 3));
        logger.flush();
        async.flushMicrotasks();
      });

      final visibleIds = sent
          .where((e) => e['event_type'] == 'item_visible_2s')
          .map((e) => e['item_id'])
          .toList();
      expect(visibleIds, ['r2']);
    });

    test('video progress: quartiles once, completion once, replay re-arms', () {
      final sent = <Map<String, dynamic>>[];
      final logger = FeedInteractionLogger(
        sender: (events) async {
          sent.addAll(events);
          return {};
        },
        canSend: () => true,
      );
      final item = DiscoveryFeedItem.fromJson(reelItemJson('r1'));
      void pos(int ms) => logger.logVideoProgress(item,
          surface: 'home_for_you', positionMs: ms, durationMs: 10000);

      fakeAsync((async) {
        pos(1000); // below first quartile — nothing
        pos(2600); // 25%
        pos(2700); // still 25% — deduped
        pos(5100); // 50%
        pos(7600); // 75%
        pos(9600); // ≥95% — completed
        pos(100); //  loop restart — replayed, quartiles re-armed
        pos(2600); // 25% again after replay
        logger.flush();
        async.flushMicrotasks();
      });

      final types = sent.map((e) => e['event_type']).toList();
      expect(types.where((t) => t == 'video_progress'), hasLength(4));
      expect(types.where((t) => t == 'video_completed'), hasLength(1));
      expect(types.where((t) => t == 'video_replayed'), hasLength(1));
    });

    test('negative feedback flushes eagerly (gate must see it next page)',
        () async {
      final batches = <List<Map<String, dynamic>>>[];
      final logger = FeedInteractionLogger(
        sender: (events) async {
          batches.add(events);
          return {};
        },
        canSend: () => true,
      );
      final item = DiscoveryFeedItem.fromJson(reelItemJson('r1'));

      logger.logNegativeFeedback('content_hidden',
          item: item, surface: 'home_for_you');
      await Future<void>.delayed(Duration.zero);

      expect(batches, hasLength(1));
      expect(batches.single.single['event_type'], 'content_hidden');
      expect(batches.single.single['item_id'], 'r1');
    });

    test('account switch flushes, clears the queue and rotates the session',
        () async {
      final batches = <List<Map<String, dynamic>>>[];
      final logger = FeedInteractionLogger(
        sender: (events) async {
          batches.add(events);
          return {};
        },
        canSend: () => true,
      );
      final item = DiscoveryFeedItem.fromJson(reelItemJson('r1'));
      final oldSession = logger.sessionId;

      logger.logItemOpened(item: item, surface: 'home');
      await logger.onAccountSwitching();

      expect(batches, hasLength(1)); // flushed under the OLD account
      expect(logger.queueLength, 0);
      expect(logger.sessionId, isNot(oldSession));

      // Same item after the switch is a fresh impression (new session).
      logger.onActiveItemChanged(
          item: item, surface: 'home', feedRequestId: 'req9', experimentId: null);
      expect(logger.queueLength, 1);
    });
  });
}
