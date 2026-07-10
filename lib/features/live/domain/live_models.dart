// lib/features/live/domain/live_models.dart

import 'package:flutter/foundation.dart';

@immutable
class LiveStreamProduct {
  final String id;
  final String productId;
  final String productName;
  final double originalPrice;
  final double? liveDiscountPrice;
  final String? imageUrl;

  const LiveStreamProduct({
    required this.id,
    required this.productId,
    required this.productName,
    required this.originalPrice,
    this.liveDiscountPrice,
    this.imageUrl,
  });

  factory LiveStreamProduct.fromJson(Map<String, dynamic> json) {
    return LiveStreamProduct(
      id: (json['id'] ?? '').toString(),
      productId: (json['product_id'] ?? '').toString(),
      productName: (json['product_name'] ?? '').toString(),
      originalPrice: (json['original_price'] as num?)?.toDouble() ?? 0.0,
      liveDiscountPrice: (json['live_discount_price'] as num?)?.toDouble(),
      imageUrl: json['image_url']?.toString(),
    );
  }
}

@immutable
class LiveStream {
  final String id;
  final String storeId;
  final String storeName;
  final String title;
  final String status; // 'active', 'ended'
  final String? agoraChannel;
  final DateTime createdAt;
  final DateTime? startedAt;
  final DateTime? endedAt;
  final List<LiveStreamProduct> products;

  const LiveStream({
    required this.id,
    required this.storeId,
    required this.storeName,
    required this.title,
    required this.status,
    this.agoraChannel,
    required this.createdAt,
    this.startedAt,
    this.endedAt,
    required this.products,
  });

  factory LiveStream.fromJson(Map<String, dynamic> json) {
    final List<LiveStreamProduct> prods = [];
    if (json['products'] is List) {
      for (final p in json['products']) {
        if (p is Map<String, dynamic>) {
          prods.add(LiveStreamProduct.fromJson(p));
        }
      }
    }

    return LiveStream(
      id: (json['id'] ?? '').toString(),
      storeId: (json['store_id'] ?? '').toString(),
      storeName: (json['store_name'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      status: (json['status'] ?? 'ended').toString(),
      agoraChannel: json['agora_channel']?.toString(),
      createdAt: json['created_at'] != null
          ? DateTime.parse(json['created_at'].toString())
          : DateTime.now(),
      startedAt: json['started_at'] != null
          ? DateTime.parse(json['started_at'].toString())
          : null,
      endedAt: json['ended_at'] != null
          ? DateTime.parse(json['ended_at'].toString())
          : null,
      products: prods,
    );
  }
}
