import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shoofha/core/api/reel_api.dart';
import 'package:shoofha/core/api/store_api.dart';
import 'package:shoofha/features/feed/application/feed_interaction_logger.dart';

class ReactionsState {
  final Set<String> likedReelIds;
  final Set<String> savedReelIds;

  // ✅ Favorites for stores
  final Set<String> favoriteStoreIds;

  // ✅ Wishlist for products
  final Set<String> wishlistProductIds;

  const ReactionsState({
    this.likedReelIds = const {},
    this.savedReelIds = const {},
    this.favoriteStoreIds = const {},
    this.wishlistProductIds = const {},
  });

  ReactionsState copyWith({
    Set<String>? likedReelIds,
    Set<String>? savedReelIds,
    Set<String>? favoriteStoreIds,
    Set<String>? wishlistProductIds,
  }) {
    return ReactionsState(
      likedReelIds: likedReelIds ?? this.likedReelIds,
      savedReelIds: savedReelIds ?? this.savedReelIds,
      favoriteStoreIds: favoriteStoreIds ?? this.favoriteStoreIds,
      wishlistProductIds: wishlistProductIds ?? this.wishlistProductIds,
    );
  }
}

class ReactionsController extends StateNotifier<ReactionsState> {
  ReactionsController({FeedInteractionLogger? logger})
      : _logger = logger,
        super(const ReactionsState()) {
    // Hydrate followed-store IDs from the backend on construction so the
    // favorites tab + the home feed's "following" filter both reflect what's
    // actually persisted server-side, not just what was tapped this session.
    refreshFollowedFromBackend();
  }

  final FeedInteractionLogger? _logger;

  /// Re-fetch followed store IDs from the backend. Called on init and after
  /// login. Failures are non-fatal — we keep whatever local state we had.
  Future<void> refreshFollowedFromBackend() async {
    try {
      final res = await StoreApi.getMyFollowing();
      final stores = (res['stores'] as List? ?? []).cast<dynamic>();
      final ids = stores
          .map((s) => (s as Map<String, dynamic>)['id']?.toString() ?? '')
          .where((id) => id.isNotEmpty)
          .toSet();
      state = state.copyWith(favoriteStoreIds: ids);
    } catch (e) {
      debugPrint('[ReactionsController] hydrate followed failed: $e');
    }
  }

  // ===== Queries =====
  bool isReelLiked(String reelId) => state.likedReelIds.contains(reelId);
  bool isReelSaved(String reelId) => state.savedReelIds.contains(reelId);
  bool isStoreFavorite(String storeId) =>
      state.favoriteStoreIds.contains(storeId);

  // ===== Core toggles (with Backend sync) =====
  void toggleLikeReel(String reelId) {
    final next = {...state.likedReelIds};
    if (next.contains(reelId)) {
      next.remove(reelId);
    } else {
      next.add(reelId);
    }
    state = state.copyWith(likedReelIds: next);

    // ✅ Sync with backend (fire-and-forget, optimistic UI)
    _syncLikeToBackend(reelId);
  }

  void toggleSaveReel(String reelId) {
    final next = {...state.savedReelIds};
    if (next.contains(reelId)) {
      next.remove(reelId);
    } else {
      next.add(reelId);
    }
    state = state.copyWith(savedReelIds: next);

    // ✅ Sync with backend
    _syncSaveToBackend(reelId);
  }

  void toggleFavoriteStore(String storeId) {
    final next = {...state.favoriteStoreIds};
    if (next.contains(storeId)) {
      next.remove(storeId);
    } else {
      next.add(storeId);
    }
    state = state.copyWith(favoriteStoreIds: next);

    // ✅ Sync with backend
    _syncFollowToBackend(storeId);
  }

  // ===== Backend sync (fire-and-forget, optimistic UI) =====

  Future<void> _syncLikeToBackend(String reelId) async {
    try {
      await ReelApi.toggleLike(reelId);
    } catch (e) {
      debugPrint('[ReactionsController] Like sync failed for $reelId: $e');
      // Revert optimistic update on failure
      final reverted = {...state.likedReelIds};
      if (reverted.contains(reelId)) {
        reverted.remove(reelId);
      } else {
        reverted.add(reelId);
      }
      state = state.copyWith(likedReelIds: reverted);
    }
  }

  Future<void> _syncSaveToBackend(String reelId) async {
    try {
      await ReelApi.toggleSave(reelId);
    } catch (e) {
      debugPrint('[ReactionsController] Save sync failed for $reelId: $e');
      // Revert optimistic update on failure
      final reverted = {...state.savedReelIds};
      if (reverted.contains(reelId)) {
        reverted.remove(reelId);
      } else {
        reverted.add(reelId);
      }
      state = state.copyWith(savedReelIds: reverted);
    }
  }

  Future<void> _syncFollowToBackend(String storeId) async {
    try {
      await StoreApi.toggleFollow(storeId);
    } catch (e) {
      debugPrint('[ReactionsController] Follow sync failed for $storeId: $e');
      final reverted = {...state.favoriteStoreIds};
      if (reverted.contains(storeId)) {
        reverted.remove(storeId);
      } else {
        reverted.add(storeId);
      }
      state = state.copyWith(favoriteStoreIds: reverted);
    }
  }

  // ===== Wishlist =====
  bool isProductWishlisted(String productId) =>
      state.wishlistProductIds.contains(productId);

  void toggleWishlistProduct(String productId) {
    final next = {...state.wishlistProductIds};
    final saved = !next.contains(productId);
    if (saved) {
      next.add(productId);
    } else {
      next.remove(productId);
    }
    state = state.copyWith(wishlistProductIds: next);
    _logger?.logProductSaved(productId, saved: saved);
  }

  // ===== Aliases (حتى ما ينكسر أي كود قديم) =====
  // ✅ StoreReelsViewerScreen كان ينادي هيك:
  void toggleReelLike(String reelId) => toggleLikeReel(reelId);
  void toggleReelSave(String reelId) => toggleSaveReel(reelId);

  // ✅ HomeScreen كان ينادي toggleLike/toggleSave على storeId:
  void toggleLike(String id) => toggleLikeReel(id);
  void toggleSave(String id) => toggleSaveReel(id);
}

final reactionsControllerProvider =
    StateNotifierProvider<ReactionsController, ReactionsState>(
      (ref) => ReactionsController(logger: ref.watch(feedInteractionLoggerProvider)),
    );
