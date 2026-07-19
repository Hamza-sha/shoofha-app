// lib/features/feed/domain/discovery_feed_models.dart
//
// Typed models for the SD1 discovery feed contract
// (docs/discovery/FEED_API_CONTRACT.md). One FeedItem per entity with a
// transparent reason code and an opaque tracking token the client echoes
// back on interaction events.

import 'package:flutter/foundation.dart';

import 'package:shoofha/features/feed/application/feed_state.dart' show FeedReel;

@immutable
class DiscoveryReel {
  final String id;
  final String storeId;
  final String storeName;
  final String storeCategory;
  final String? storeLogoUrl;
  final String videoUrl;
  final String? caption;
  final int likesCount;
  final int viewsCount;
  final bool isSaved;
  final bool isStoreFollowed;

  const DiscoveryReel({
    required this.id,
    required this.storeId,
    required this.storeName,
    required this.storeCategory,
    this.storeLogoUrl,
    required this.videoUrl,
    this.caption,
    required this.likesCount,
    required this.viewsCount,
    required this.isSaved,
    required this.isStoreFollowed,
  });

  factory DiscoveryReel.fromJson(Map<String, dynamic> json) => DiscoveryReel(
        id: (json['id'] ?? '').toString(),
        storeId: (json['store_id'] ?? '').toString(),
        storeName: (json['store_name'] ?? '').toString(),
        storeCategory: (json['store_category'] ?? '').toString(),
        storeLogoUrl: json['store_logo_url']?.toString(),
        videoUrl: (json['video_url'] ?? '').toString(),
        caption: json['caption']?.toString(),
        likesCount: (json['likes_count'] as num?)?.toInt() ?? 0,
        viewsCount: (json['views_count'] as num?)?.toInt() ?? 0,
        isSaved: json['is_saved'] as bool? ?? false,
        isStoreFollowed: json['is_store_followed'] as bool? ?? false,
      );

  /// Adapter to the legacy card model so the existing `FeedReelCard`
  /// renders discovery items without UI changes (colors included).
  FeedReel toFeedReel() => FeedReel.fromApi({
        'id': id,
        'store_id': storeId,
        'store_name': storeName,
        'store_category': storeCategory,
        'likes_count': likesCount,
        'saves_count': 0,
        'title': caption ?? '',
        'subtitle': '',
        'video_url': videoUrl,
      });
}

@immutable
class DiscoveryProduct {
  final String id;
  final String storeId;
  final String storeName;
  final String name;
  final double price;
  final double? discountPrice;
  final String category;
  final String? imageUrl;
  final bool inStock;
  final bool isSaved;

  const DiscoveryProduct({
    required this.id,
    required this.storeId,
    required this.storeName,
    required this.name,
    required this.price,
    this.discountPrice,
    required this.category,
    this.imageUrl,
    required this.inStock,
    required this.isSaved,
  });

  factory DiscoveryProduct.fromJson(Map<String, dynamic> json) =>
      DiscoveryProduct(
        id: (json['id'] ?? '').toString(),
        storeId: (json['store_id'] ?? '').toString(),
        storeName: (json['store_name'] ?? '').toString(),
        name: (json['name'] ?? '').toString(),
        price: (json['price'] as num?)?.toDouble() ?? 0.0,
        discountPrice: (json['discount_price'] as num?)?.toDouble(),
        category: (json['category'] ?? '').toString(),
        imageUrl: json['image_url']?.toString(),
        inStock: json['in_stock'] as bool? ?? false,
        isSaved: json['is_saved'] as bool? ?? false,
      );
}

@immutable
class DiscoveryStore {
  final String id;
  final String name;
  final String slug;
  final String category;
  final String? logoUrl;
  final String? coverUrl;
  final double rating;
  final int ratingCount;
  final double? distanceKm;
  final bool isFollowed;

  const DiscoveryStore({
    required this.id,
    required this.name,
    required this.slug,
    required this.category,
    this.logoUrl,
    this.coverUrl,
    required this.rating,
    required this.ratingCount,
    this.distanceKm,
    required this.isFollowed,
  });

  factory DiscoveryStore.fromJson(Map<String, dynamic> json) => DiscoveryStore(
        id: (json['id'] ?? '').toString(),
        name: (json['name'] ?? '').toString(),
        slug: (json['slug'] ?? '').toString(),
        category: (json['category'] ?? '').toString(),
        logoUrl: json['logo_url']?.toString(),
        coverUrl: json['cover_url']?.toString(),
        rating: (json['rating'] as num?)?.toDouble() ?? 0.0,
        ratingCount: (json['rating_count'] as num?)?.toInt() ?? 0,
        distanceKm: (json['distance_km'] as num?)?.toDouble(),
        isFollowed: json['is_followed'] as bool? ?? false,
      );
}

@immutable
class DiscoveryFeedItem {
  final String id;
  final String itemType; // reel | product | store
  final int position;
  final String candidateSource;
  final String reasonCode;
  final String trackingToken;
  final DiscoveryReel? reel;
  final DiscoveryProduct? product;
  final DiscoveryStore? store;

  const DiscoveryFeedItem({
    required this.id,
    required this.itemType,
    required this.position,
    required this.candidateSource,
    required this.reasonCode,
    required this.trackingToken,
    this.reel,
    this.product,
    this.store,
  });

  /// Cross-page dedup key — one entity may never render twice.
  String get dedupeKey => '$itemType:$id';

  String? get storeId => reel?.storeId ?? product?.storeId ?? store?.id;

  factory DiscoveryFeedItem.fromJson(Map<String, dynamic> json) {
    final reelJson = json['reel'] as Map<String, dynamic>?;
    final productJson = json['product'] as Map<String, dynamic>?;
    final storeJson = json['store'] as Map<String, dynamic>?;
    return DiscoveryFeedItem(
      id: (json['id'] ?? '').toString(),
      itemType: (json['item_type'] ?? '').toString(),
      position: (json['position'] as num?)?.toInt() ?? 0,
      candidateSource: (json['candidate_source'] ?? '').toString(),
      reasonCode: (json['reason_code'] ?? '').toString(),
      trackingToken: (json['tracking_token'] ?? '').toString(),
      reel: reelJson != null ? DiscoveryReel.fromJson(reelJson) : null,
      product: productJson != null ? DiscoveryProduct.fromJson(productJson) : null,
      store: storeJson != null ? DiscoveryStore.fromJson(storeJson) : null,
    );
  }
}

@immutable
class DiscoveryFeedPage {
  final List<DiscoveryFeedItem> items;
  final String? nextCursor;
  final bool hasMore;
  final String feedRequestId;
  final String? experimentId;
  final int cacheHintSeconds;

  const DiscoveryFeedPage({
    required this.items,
    this.nextCursor,
    required this.hasMore,
    required this.feedRequestId,
    this.experimentId,
    required this.cacheHintSeconds,
  });

  factory DiscoveryFeedPage.fromJson(Map<String, dynamic> json) {
    final itemsJson = json['items'] as List<dynamic>? ?? const [];
    return DiscoveryFeedPage(
      items: itemsJson
          .map((i) => DiscoveryFeedItem.fromJson(i as Map<String, dynamic>))
          .toList(),
      nextCursor: json['next_cursor']?.toString(),
      hasMore: json['has_more'] as bool? ?? false,
      feedRequestId: (json['feed_request_id'] ?? '').toString(),
      experimentId: json['experiment_id']?.toString(),
      cacheHintSeconds: (json['cache_hint_seconds'] as num?)?.toInt() ?? 30,
    );
  }
}
