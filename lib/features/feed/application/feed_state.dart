// lib/features/feed/application/feed_state.dart

import 'package:flutter/material.dart';

/// وضع الفيد في الهوم.
///
/// - [forYou]    : مبني على الاهتمامات + السلوك.
/// - [following] : متاجر المستخدم المتابَعة.
/// - [search]    : بحث مباشر (صفحة/مود بحث).
enum FeedMode { forYou, following, search }

/// موديل وسم المنتج على الريل.
@immutable
class ReelProductTag {
  final String id;
  final String productId;
  final String productName;
  final double productPrice;
  final double? productDiscountPrice;
  final String? productImage;
  final double x;
  final double y;
  final double? timestampSeconds;

  const ReelProductTag({
    required this.id,
    required this.productId,
    required this.productName,
    required this.productPrice,
    this.productDiscountPrice,
    this.productImage,
    required this.x,
    required this.y,
    this.timestampSeconds,
  });

  factory ReelProductTag.fromJson(Map<String, dynamic> json) {
    return ReelProductTag(
      id: (json['id'] ?? '').toString(),
      productId: (json['product_id'] ?? '').toString(),
      productName: (json['product_name'] ?? '').toString(),
      productPrice: (json['product_price'] as num?)?.toDouble() ?? 0.0,
      productDiscountPrice: (json['product_discount_price'] as num?)?.toDouble(),
      productImage: json['product_image']?.toString(),
      x: (json['x'] as num?)?.toDouble() ?? 0.5,
      y: (json['y'] as num?)?.toDouble() ?? 0.5,
      timestampSeconds: (json['timestamp_seconds'] as num?)?.toDouble(),
    );
  }
}

/// موديل الصفقة الخاطفة على الريل.
@immutable
class ReelFlashDeal {
  final String id;
  final String productId;
  final String productName;
  final double originalPrice;
  final double flashPrice;
  final int maxBuyers;
  final int buyersCount;
  final DateTime endTime;
  final double secondsRemaining;
  final bool isActive;

  const ReelFlashDeal({
    required this.id,
    required this.productId,
    required this.productName,
    required this.originalPrice,
    required this.flashPrice,
    required this.maxBuyers,
    required this.buyersCount,
    required this.endTime,
    required this.secondsRemaining,
    required this.isActive,
  });

  factory ReelFlashDeal.fromJson(Map<String, dynamic> json) {
    return ReelFlashDeal(
      id: (json['id'] ?? '').toString(),
      productId: (json['product_id'] ?? '').toString(),
      productName: (json['product_name'] ?? '').toString(),
      originalPrice: (json['original_price'] as num?)?.toDouble() ?? 0.0,
      flashPrice: (json['flash_price'] as num?)?.toDouble() ?? 0.0,
      maxBuyers: (json['max_buyers'] as num?)?.toInt() ?? 10,
      buyersCount: (json['buyers_count'] as num?)?.toInt() ?? 0,
      endTime: json['end_time'] != null ? DateTime.parse(json['end_time'].toString()) : DateTime.now(),
      secondsRemaining: (json['seconds_remaining'] as num?)?.toDouble() ?? 0.0,
      isActive: json['is_active'] as bool? ?? false,
    );
  }
}

/// موديل بسيط للـ Reel (إعلان متجر).
@immutable
class FeedReel {
  final String id;
  final String storeId;
  final String storeName;
  final String storeInitial;
  final String category;
  final double distanceKm;
  final int likes;
  final int saves;
  final String title;
  final String subtitle;
  final String priceLabel;
  final String cta;
  final Color color;
  final String videoUrl;
  final List<ReelProductTag> productTags;
  final ReelFlashDeal? flashDeal;

  const FeedReel({
    required this.id,
    required this.storeId,
    required this.storeName,
    required this.storeInitial,
    required this.category,
    required this.distanceKm,
    required this.likes,
    required this.saves,
    required this.title,
    required this.subtitle,
    required this.priceLabel,
    required this.cta,
    required this.color,
    this.videoUrl = '',
    this.productTags = const [],
    this.flashDeal,
  });

  static const _categoryColors = <String, Color>{
    'fashion': Color(0xFF880E4F),
    'food': Color(0xFFBF360C),
    'tech': Color(0xFF1B2757),
    'beauty': Color(0xFF8C3FAF),
    'furniture': Color(0xFF5D4037),
    'gifts': Color(0xFF3D155F),
    'education': Color(0xFF1565C0),
    'health': Color(0xFFC62828),
    'tourism': Color(0xFF00838F),
    'services': Color(0xFF4E342E),
    'sports': Color(0xFF2E7D32),
    'automotive': Color(0xFF37474F),
    'kids': Color(0xFFAD1457),
    'realestate': Color(0xFF455A64),
    'pets': Color(0xFF6A1B9A),
    'digital': Color(0xFF0277BD),
    'books': Color(0xFF2E7D32),
    'handmade': Color(0xFFE65100),
    'appliances': Color(0xFF558B2F),
    'grocery': Color(0xFF00695C),
  };

  factory FeedReel.fromApi(Map<String, dynamic> json) {
    final storeName = (json['store_name'] ?? '').toString();
    final category = (json['store_category'] ?? '').toString();
    final tagsJson = json['product_tags'] as List<dynamic>?;
    final parsedTags = tagsJson != null
        ? tagsJson.map((t) => ReelProductTag.fromJson(t as Map<String, dynamic>)).toList()
        : const <ReelProductTag>[];
    final dealJson = json['flash_deal'] as Map<String, dynamic>?;
    final parsedDeal = dealJson != null ? ReelFlashDeal.fromJson(dealJson) : null;

    return FeedReel(
      id: (json['id'] ?? '').toString(),
      storeId: (json['store_id'] ?? '').toString(),
      storeName: storeName,
      storeInitial: storeName.isNotEmpty ? storeName[0].toUpperCase() : '?',
      category: category,
      distanceKm: 0.0,
      likes: (json['likes_count'] as num?)?.toInt() ?? 0,
      saves: (json['saves_count'] as num?)?.toInt() ?? 0,
      title: (json['title'] ?? '').toString(),
      subtitle: (json['subtitle'] ?? '').toString(),
      priceLabel: '',
      cta: 'عرض التفاصيل',
      color: _categoryColors[category] ?? const Color(0xFF1B2757),
      videoUrl: (json['video_url'] ?? '').toString(),
      productTags: parsedTags,
      flashDeal: parsedDeal,
    );
  }
}

@immutable
class FeedState {
  final FeedMode mode;

  /// اهتمامات المستخدم (Seed للـ forYou).
  final Set<String> interests;

  /// آخر query بحث فعّال (Search Mode).
  final String? activeQuery;

  /// ids متاجر المتابعة.
  final Set<String> followingStoreIds;

  /// ✅ NEW: إشارات البحث من Explore (Intent Weights) بدون ما نحول المود لـ search
  /// key = token ، value = weight
  final Map<String, double> intentWeights;

  /// بيانات الفيد الحالية.
  final List<FeedReel> reels;

  /// حالة تحميل بسيطة (لأول صفحة / تبديل مود).
  final bool isLoading;

  /// آخر صفحة تم تحميلها (1-based). تُستعمل لحساب الصفحة التالية
  /// في loadMore بدون تكرار نفس الصفحة.
  final int page;

  /// هل في المزيد من الصفحات على السيرفر؟ false لما يرجع آخر batch أقل من
  /// `_pageSize` — وقتها نوقف الـ infinite scroll ونخبي الـ spinner.
  final bool hasMore;

  /// true أثناء تحميل الصفحة التالية (infinite scroll). منفصلة عن
  /// `isLoading` عشان الـ UI يقدر يعرض spinner أسفل القائمة بدون ما يخفي
  /// المحتوى الحالي.
  final bool isLoadingMore;

  const FeedState({
    required this.mode,
    required this.interests,
    required this.activeQuery,
    required this.followingStoreIds,
    required this.intentWeights,
    required this.reels,
    required this.isLoading,
    this.page = 1,
    this.hasMore = true,
    this.isLoadingMore = false,
  });

  factory FeedState.initial() {
    return const FeedState(
      mode: FeedMode.forYou,
      interests: <String>{},
      activeQuery: null,
      followingStoreIds: <String>{},
      intentWeights: <String, double>{},
      reels: <FeedReel>[],
      isLoading: false,
      page: 1,
      hasMore: true,
      isLoadingMore: false,
    );
  }

  FeedState copyWith({
    FeedMode? mode,
    Set<String>? interests,
    String? Function()? activeQuery,
    Set<String>? followingStoreIds,
    Map<String, double>? intentWeights,
    List<FeedReel>? reels,
    bool? isLoading,
    int? page,
    bool? hasMore,
    bool? isLoadingMore,
  }) {
    return FeedState(
      mode: mode ?? this.mode,
      interests: interests ?? this.interests,
      activeQuery: activeQuery != null ? activeQuery() : this.activeQuery,
      followingStoreIds: followingStoreIds ?? this.followingStoreIds,
      intentWeights: intentWeights ?? this.intentWeights,
      reels: reels ?? this.reels,
      isLoading: isLoading ?? this.isLoading,
      page: page ?? this.page,
      hasMore: hasMore ?? this.hasMore,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
    );
  }
}
