// lib/features/feed/application/feed_controller.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:shoofha/core/api/reel_api.dart';
import 'package:shoofha/features/social/application/reactions_controller.dart';
import 'feed_state.dart';

class FeedController extends StateNotifier<FeedState> {
  final Ref _ref;

  /// Page size for paginated reel fetches. Must match what the caller
  /// passes to `ReelApi.*Reels(perPage: ...)`. Kept small so the initial
  /// paint is fast and the infinite scroll fires naturally as the user
  /// swipes down.
  static const int _pageSize = 15;

  FeedController(this._ref) : super(FeedState.initial()) {
    _load(mode: state.mode);
    
    // Listen to changes in favorite stores and update feed
    _ref.listen(reactionsControllerProvider, (prev, next) {
      if (prev?.favoriteStoreIds != next.favoriteStoreIds) {
        setFollowingStores(next.favoriteStoreIds);
      }
    });
  }

  void setMode(FeedMode mode) {
    if (state.mode == mode) return;

    if (mode != FeedMode.search) {
      state = state.copyWith(mode: mode, activeQuery: () => null);
    } else {
      state = state.copyWith(mode: mode);
    }

    _load(mode: mode);
  }

  void setInterests(Iterable<String> interests) {
    final next = interests.map((e) => e.trim()).where((e) => e.isNotEmpty);
    state = state.copyWith(interests: {...next});

    if (state.mode == FeedMode.forYou) {
      _load(mode: FeedMode.forYou);
    }
  }

  void registerSearchSignal(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return;

    final tokens = _tokenize(q);
    if (tokens.isEmpty) return;

    final decayed = _applyDecay(state.intentWeights);
    final next = <String, double>{...decayed};

    for (final t in tokens) {
      next[t] = (next[t] ?? 0) + 1.0;
    }

    if (next.length > 25) {
      final sorted = next.entries.toList()
        ..sort((a, b) => b.value.compareTo(a.value));
      final keep = sorted.take(25);
      next
        ..clear()
        ..addEntries(keep);
    }

    next.updateAll((k, v) => v.clamp(0.0, 6.0));

    state = state.copyWith(intentWeights: next);

    if (state.mode == FeedMode.forYou) {
      _load(mode: FeedMode.forYou);
    }
  }

  void clearIntentSignals() {
    state = state.copyWith(intentWeights: const <String, double>{});
    if (state.mode == FeedMode.forYou) {
      _load(mode: FeedMode.forYou);
    }
  }

  void submitSearch(String query) {
    final q = query.trim();
    if (q.isEmpty) return;

    final sameQuery =
        (state.activeQuery ?? '').toLowerCase() == q.toLowerCase();
    state = state.copyWith(mode: FeedMode.search, activeQuery: () => q);

    if (!sameQuery) {
      _load(mode: FeedMode.search, query: q);
    }
  }

  void clearSearch({FeedMode backTo = FeedMode.forYou}) {
    state = state.copyWith(mode: backTo, activeQuery: () => null);
    _load(mode: backTo);
  }

  void setFollowingStores(Iterable<String> storeIds) {
    state = state.copyWith(followingStoreIds: {...storeIds});
    if (state.mode == FeedMode.following) {
      _load(mode: FeedMode.following);
    }
  }

  /// Pull-to-refresh: resets pagination and re-fetches the first page.
  /// Distinct from `_load` because it deliberately ignores the "already
  /// loading" guard — the user explicitly asked for fresh data.
  Future<void> refresh() async {
    state = state.copyWith(
      page: 1,
      hasMore: true,
      isLoadingMore: false,
    );
    await _load(mode: state.mode, query: state.activeQuery);
  }

  /// Infinite scroll: fetch the next page and append to the current list.
  /// No-op if we're already loading, there's nothing more to fetch, or
  /// the active query is empty in search mode.
  Future<void> loadMore() async {
    if (state.isLoadingMore || state.isLoading || !state.hasMore) return;

    if (state.isLoadingMore || state.isLoading || !state.hasMore) return;

    state = state.copyWith(isLoadingMore: true);
    final nextPage = state.page + 1;

    try {
      final batch = await switch (state.mode) {
        FeedMode.forYou => _fetchForYouReels(page: nextPage),
        FeedMode.following => _fetchFollowingReels(page: nextPage),
        FeedMode.search => _fetchSearchReels(state.activeQuery ?? '', page: nextPage),
      };

      // If the server returned fewer items than a full page, we've
      // reached the end — stop asking for more.
      final reachedEnd = batch.length < _pageSize;

      state = state.copyWith(
        reels: [...state.reels, ...batch],
        page: nextPage,
        hasMore: !reachedEnd,
        isLoadingMore: false,
      );
    } catch (e) {
      debugPrint('[FeedController] loadMore error: $e');
      state = state.copyWith(isLoadingMore: false);
    }
  }

  // ----------------------

  Future<void> _load({required FeedMode mode, String? query}) async {
    if (state.isLoading) return;
    // A fresh load resets pagination.
    state = state.copyWith(
      isLoading: true,
      page: 1,
      hasMore: true,
      isLoadingMore: false,
    );

    try {
      final reels = await switch (mode) {
        FeedMode.forYou => _fetchForYouReels(page: 1),
        FeedMode.following => _fetchFollowingReels(page: 1),
        FeedMode.search => _fetchSearchReels(query ?? state.activeQuery ?? '', page: 1),
      };
      state = state.copyWith(
        reels: reels,
        isLoading: false,
        // If the first page already came back short, there's no more.
        hasMore: mode != FeedMode.search && reels.length >= _pageSize,
      );
    } catch (e) {
      debugPrint('[FeedController] Error loading reels: $e');
      state = state.copyWith(isLoading: false);
    }
  }

  Future<List<FeedReel>> _fetchForYouReels({int page = 1}) async {
    try {
      final response = await ReelApi.forYouReels(
        interests: state.interests.toList(),
        page: page,
        perPage: _pageSize,
      );
      final reelsList = response['reels'] as List<dynamic>? ?? [];
      if (reelsList.isEmpty && page == 1) {
        // Fallback: fetch general reels only on first-page cold start,
        // never during pagination (would duplicate items).
        final allResponse = await ReelApi.listReels(perPage: _pageSize);
        final allReels = allResponse['reels'] as List<dynamic>? ?? [];
        return allReels
            .map((r) => FeedReel.fromApi(r as Map<String, dynamic>))
            .toList();
      }
      return reelsList
          .map((r) => FeedReel.fromApi(r as Map<String, dynamic>))
          .toList();
    } catch (e) {
      debugPrint('[FeedController] forYou fetch error: $e');
      return [];
    }
  }

  Future<List<FeedReel>> _fetchFollowingReels({int page = 1}) async {
    try {
      final response = await ReelApi.listReels(
        page: page,
        perPage: _pageSize,
        followingOnly: true,
      );
      final reelsList = response['reels'] as List<dynamic>? ?? [];
      return reelsList
          .map((r) => FeedReel.fromApi(r as Map<String, dynamic>))
          .toList();
    } catch (e) {
      debugPrint('[FeedController] following fetch error: $e');
      return [];
    }
  }

  Future<List<FeedReel>> _fetchSearchReels(String query, {int page = 1}) async {
    if (query.trim().isEmpty) return [];
    try {
      final response = await ReelApi.listReels(
        page: page,
        perPage: _pageSize,
        search: query.trim(),
      );
      final reelsList = response['reels'] as List<dynamic>? ?? [];
      return reelsList
          .map((r) => FeedReel.fromApi(r as Map<String, dynamic>))
          .toList();
    } catch (e) {
      debugPrint('[FeedController] search fetch error: $e');
      return [];
    }
  }

  List<String> _tokenize(String q) {
    final cleaned = q.replaceAll(
      RegExp(r'[^\p{L}\p{N}\s]+', unicode: true),
      ' ',
    );
    final raw = cleaned
        .split(RegExp(r'\s+'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();

    return raw.where((t) => t.length >= 2).take(5).toList();
  }

  Map<String, double> _applyDecay(Map<String, double> current) {
    if (current.isEmpty) return current;

    final out = <String, double>{};
    current.forEach((k, v) {
      final next = v * 0.93;
      if (next >= 0.25) out[k] = next;
    });
    return out;
  }
}

final feedControllerProvider = StateNotifierProvider<FeedController, FeedState>(
  (ref) => FeedController(ref),
);
