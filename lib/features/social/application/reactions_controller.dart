import 'package:flutter_riverpod/legacy.dart';

class ReactionsState {
  final Set<String> likedReelIds;
  final Set<String> savedReelIds;

  // ✅ Favorites for stores
  final Set<String> favoriteStoreIds;

  const ReactionsState({
    this.likedReelIds = const {},
    this.savedReelIds = const {},
    this.favoriteStoreIds = const {},
  });

  ReactionsState copyWith({
    Set<String>? likedReelIds,
    Set<String>? savedReelIds,
    Set<String>? favoriteStoreIds,
  }) {
    return ReactionsState(
      likedReelIds: likedReelIds ?? this.likedReelIds,
      savedReelIds: savedReelIds ?? this.savedReelIds,
      favoriteStoreIds: favoriteStoreIds ?? this.favoriteStoreIds,
    );
  }
}

class ReactionsController extends StateNotifier<ReactionsState> {
  ReactionsController() : super(const ReactionsState());

  // ===== Queries =====
  bool isReelLiked(String reelId) => state.likedReelIds.contains(reelId);
  bool isReelSaved(String reelId) => state.savedReelIds.contains(reelId);
  bool isStoreFavorite(String storeId) =>
      state.favoriteStoreIds.contains(storeId);

  // ===== Core toggles =====
  void toggleLikeReel(String reelId) {
    final next = {...state.likedReelIds};
    if (next.contains(reelId)) {
      next.remove(reelId);
    } else {
      next.add(reelId);
    }
    state = state.copyWith(likedReelIds: next);
  }

  void toggleSaveReel(String reelId) {
    final next = {...state.savedReelIds};
    if (next.contains(reelId)) {
      next.remove(reelId);
    } else {
      next.add(reelId);
    }
    state = state.copyWith(savedReelIds: next);
  }

  void toggleFavoriteStore(String storeId) {
    final next = {...state.favoriteStoreIds};
    if (next.contains(storeId)) {
      next.remove(storeId);
    } else {
      next.add(storeId);
    }
    state = state.copyWith(favoriteStoreIds: next);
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
      (ref) => ReactionsController(),
    );
