import 'package:flutter/material.dart';

class StoreModel {
  final String id;
  final String name;
  final String category;
  final double rating;
  final double distanceKm;
  final Color color; // لون مميز لكل متجر
  final String? description;
  final String? phone;
  final double? latitude;
  final double? longitude;
  // Verification: true once admin has approved the store's KYC docs.
  // Drives the ✓ badge across explore / profile / cards.
  final bool isVerified;
  final List<String> tags; // ميزات المتجر (Amenities)

  const StoreModel({
    required this.id,
    required this.name,
    required this.category,
    required this.rating,
    required this.distanceKm,
    required this.color,
    this.description,
    this.phone,
    this.latitude,
    this.longitude,
    this.isVerified = false,
    this.tags = const [],
  });

  factory StoreModel.fromApi(Map<String, dynamic> json) {
    // Generate a consistent color from the store id
    final hash = json['id']?.hashCode ?? 0;
    final colors = [
      const Color(0xFF6A1B9A),
      const Color(0xFF1B5E20),
      const Color(0xFFD32F2F),
      const Color(0xFF1565C0),
      const Color(0xFFE65100),
      const Color(0xFF4A148C),
    ];
    final color = colors[hash.abs() % colors.length];

    return StoreModel(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      category: json['category']?.toString() ?? '',
      rating: (json['rating'] as num?)?.toDouble() ?? 0.0,
      distanceKm: (json['distance_km'] as num?)?.toDouble() ?? 0.0,
      color: color,
      description: json['description']?.toString(),
      phone: json['phone']?.toString(),
      latitude: (json['latitude'] as num?)?.toDouble(),
      longitude: (json['longitude'] as num?)?.toDouble(),
      // Backend sends both `is_verified` (boolean alias) and
      // `verification_status` ("approved" / "pending" / etc). Either is
      // a valid signal — accept whichever arrives.
      isVerified: (json['is_verified'] == true) ||
          (json['verification_status']?.toString() == 'approved'),
      tags: (json['tags'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? [],
    );
  }
}

class StoreProduct {
  final String id;
  final String storeId;
  final String name;
  final String description;
  final double price;
  final double? discountPrice;
  final String? imageUrl;
  final Color color;

  const StoreProduct({
    required this.id,
    required this.storeId,
    required this.name,
    required this.description,
    required this.price,
    this.discountPrice,
    this.imageUrl,
    required this.color,
  });

  factory StoreProduct.fromApi(Map<String, dynamic> json) {
    final hash = json['id']?.hashCode ?? 0;
    final colors = [
      const Color(0xFF8D6E63),
      const Color(0xFF5D4037),
      const Color(0xFF3E2723),
      const Color(0xFF1B5E20),
      const Color(0xFF2E7D32),
      const Color(0xFFD32F2F),
    ];
    final color = colors[hash.abs() % colors.length];

    return StoreProduct(
      id: json['id']?.toString() ?? '',
      storeId: json['store_id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      description: json['description']?.toString() ?? '',
      price: (json['price'] as num?)?.toDouble() ?? 0.0,
      discountPrice: (json['discount_price'] as num?)?.toDouble(),
      imageUrl: json['image_url']?.toString(),
      color: color,
    );
  }
}

/// Reels Model (Video) + Stats + subtitle
class StoreReel {
  final String id;
  final String storeId;
  final String title;
  final String subtitle;
  final String videoUrl;
  final Color thumbColor;

  final int likes;
  final int saves;
  final int views;

  const StoreReel({
    required this.id,
    required this.storeId,
    required this.title,
    this.subtitle = '',
    required this.videoUrl,
    required this.thumbColor,
    this.likes = 0,
    this.saves = 0,
    this.views = 0,
  });

  factory StoreReel.fromApi(Map<String, dynamic> json) {
    final hash = json['id']?.hashCode ?? 0;
    final colors = [
      const Color(0xFF6A1B9A),
      const Color(0xFF7B1FA2),
      const Color(0xFF8E24AA),
      const Color(0xFF1B5E20),
      const Color(0xFF2E7D32),
      const Color(0xFFD32F2F),
    ];
    final color = colors[hash.abs() % colors.length];

    return StoreReel(
      id: json['id']?.toString() ?? '',
      storeId: json['store_id']?.toString() ?? '',
      title: json['title']?.toString() ?? '',
      subtitle: json['subtitle']?.toString() ?? '',
      videoUrl: json['video_url']?.toString() ?? '',
      thumbColor: color,
      likes: (json['likes'] as num?)?.toInt() ?? 0,
      saves: (json['saves'] as num?)?.toInt() ?? 0,
      views: (json['views'] as num?)?.toInt() ?? 0,
    );
  }
}

/// متاجر تجريبية
const List<StoreModel> kStores = [
  StoreModel(
    id: 'coffee-mood',
    name: 'Coffee Mood',
    category: 'كافيه',
    rating: 4.7,
    distanceKm: 1.3,
    color: Color(0xFF6A1B9A),
    tags: ['wifi_free', 'outdoor_seating', 'card_payment'],
  ),
  StoreModel(
    id: 'fit-zone',
    name: 'Fit Zone Gym',
    category: 'نادي رياضي',
    rating: 4.5,
    distanceKm: 2.8,
    color: Color(0xFF1B5E20),
    tags: ['parking', 'card_payment'],
  ),
  StoreModel(
    id: 'pizza-house',
    name: 'Pizza House',
    category: 'مطعم بيتزا',
    rating: 4.6,
    distanceKm: 0.9,
    color: Color(0xFFD32F2F),
    tags: ['wifi_free', 'parking', 'delivery', 'family_friendly'],
  ),
];

/// منتجات تجريبية لكل متجر
const List<StoreProduct> kStoreProducts = [
  // Coffee Mood
  StoreProduct(
    id: 'coffee-latte-hazelnut',
    storeId: 'coffee-mood',
    name: 'لاتيه بالبندق',
    description: 'قهوة اسبريسو مع حليب وبندق محمّص، ساخنة أو مثلّجة.',
    price: 3.25,
    color: Color(0xFF8D6E63),
  ),
  StoreProduct(
    id: 'coffee-spanish',
    storeId: 'coffee-mood',
    name: 'سبانيش لاتيه',
    description: 'مزيج قهوة غني مع حليب مكثّف وسيرب خاص.',
    price: 3.75,
    color: Color(0xFF5D4037),
  ),
  StoreProduct(
    id: 'coffee-cold-brew',
    storeId: 'coffee-mood',
    name: 'كولد برو',
    description: 'قهوة كولد برو من حبوب مختارة، منعشة ومركزة.',
    price: 3.00,
    color: Color(0xFF3E2723),
  ),

  // Fit Zone Gym
  StoreProduct(
    id: 'fit-monthly-basic',
    storeId: 'fit-zone',
    name: 'اشتراك شهري أساسي',
    description: 'دخول غير محدود للنادي خلال أوقات العمل.',
    price: 25.0,
    color: Color(0xFF1B5E20),
  ),
  StoreProduct(
    id: 'fit-monthly-plus',
    storeId: 'fit-zone',
    name: 'اشتراك شهري + حصص',
    description: 'يشمل حصص كروس فت وزومبا أسبوعية.',
    price: 35.0,
    color: Color(0xFF2E7D32),
  ),
  StoreProduct(
    id: 'fit-personal-session',
    storeId: 'fit-zone',
    name: 'جلسة تدريب شخصي',
    description: 'جلسة واحدة مع مدرب شخصي مع خطة مخصصة.',
    price: 12.0,
    color: Color(0xFF388E3C),
  ),

  // Pizza House
  StoreProduct(
    id: 'pizza-family-offer',
    storeId: 'pizza-house',
    name: 'عرض العائلة',
    description: '2 بيتزا كبيرة + مشروبات + صوصات خاصة.',
    price: 14.99,
    color: Color(0xFFD32F2F),
  ),
  StoreProduct(
    id: 'pizza-margherita',
    storeId: 'pizza-house',
    name: 'بيتزا مارجريتا',
    description: 'جبنة موزاريلا طازجة مع صوص طماطم إيطالي.',
    price: 6.50,
    color: Color(0xFFC62828),
  ),
  StoreProduct(
    id: 'pizza-pepperoni',
    storeId: 'pizza-house',
    name: 'بيتزا بيبروني',
    description: 'مغطاة بشرائح بيبروني حارة وجبنة موزاريلا.',
    price: 7.25,
    color: Color(0xFFB71C1C),
  ),
];

/// ✅ UPDATED: Reels تجريبية لكل متجر (فيديوهات شغّالة) + stats
const List<StoreReel> kStoreReels = [
  // Coffee Mood
  StoreReel(
    id: 'reel-coffee-1',
    storeId: 'coffee-mood',
    title: 'خصم على المشروبات الباردة ❄️',
    subtitle: 'لفترة محدودة - تعال جرّب!',
    videoUrl:
        'https://flutter.github.io/assets-for-api-docs/assets/videos/bee.mp4',
    thumbColor: Color(0xFF6A1B9A),
    likes: 1200,
    saves: 240,
    views: 9100,
  ),
  StoreReel(
    id: 'reel-coffee-2',
    storeId: 'coffee-mood',
    title: 'سبانيش لاتيه الجديد ☕️',
    subtitle: 'نكهة قوية + حلاوة خفيفة',
    videoUrl:
        'https://flutter.github.io/assets-for-api-docs/assets/videos/butterfly.mp4',
    thumbColor: Color(0xFF7B1FA2),
    likes: 860,
    saves: 180,
    views: 6400,
  ),
  StoreReel(
    id: 'reel-coffee-3',
    storeId: 'coffee-mood',
    title: 'جلسات هادئة للشغل 💻',
    subtitle: 'Wi-Fi سريع وجو رايق',
    videoUrl:
        'https://flutter.github.io/assets-for-api-docs/assets/videos/bee.mp4',
    thumbColor: Color(0xFF8E24AA),
    likes: 540,
    saves: 90,
    views: 4100,
  ),

  // Fit Zone
  StoreReel(
    id: 'reel-fit-1',
    storeId: 'fit-zone',
    title: 'اشتراك + شهر مجاناً ✅',
    subtitle: 'لا تفوّت العرض',
    videoUrl:
        'https://flutter.github.io/assets-for-api-docs/assets/videos/butterfly.mp4',
    thumbColor: Color(0xFF1B5E20),
    likes: 390,
    saves: 70,
    views: 2600,
  ),
  StoreReel(
    id: 'reel-fit-2',
    storeId: 'fit-zone',
    title: 'حصص زومبا اليوم 🔥',
    subtitle: 'على الساعة 6 مساءً',
    videoUrl:
        'https://flutter.github.io/assets-for-api-docs/assets/videos/bee.mp4',
    thumbColor: Color(0xFF2E7D32),
    likes: 220,
    saves: 40,
    views: 1800,
  ),

  // Pizza House
  StoreReel(
    id: 'reel-pizza-1',
    storeId: 'pizza-house',
    title: 'عرض العائلة 🍕',
    subtitle: '2 بيتزا + مشروبات + صوصات',
    videoUrl:
        'https://flutter.github.io/assets-for-api-docs/assets/videos/bee.mp4',
    thumbColor: Color(0xFFD32F2F),
    likes: 740,
    saves: 130,
    views: 5200,
  ),
  StoreReel(
    id: 'reel-pizza-2',
    storeId: 'pizza-house',
    title: 'بيتزا مارجريتا طازة 😋',
    subtitle: 'جبنة موزاريلا طازجة',
    videoUrl:
        'https://flutter.github.io/assets-for-api-docs/assets/videos/butterfly.mp4',
    thumbColor: Color(0xFFC62828),
    likes: 610,
    saves: 115,
    views: 4600,
  ),
];
