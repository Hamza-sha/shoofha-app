import 'package:flutter/material.dart';

class StoreModel {
  final String id;
  final String name;
  final String category;
  final double rating;
  final double distanceKm;
  final Color color; // لون مميز لكل متجر

  const StoreModel({
    required this.id,
    required this.name,
    required this.category,
    required this.rating,
    required this.distanceKm,
    required this.color,
  });
}

class StoreProduct {
  final String id;
  final String storeId;
  final String name;
  final String description;
  final double price;
  final Color color;

  const StoreProduct({
    required this.id,
    required this.storeId,
    required this.name,
    required this.description,
    required this.price,
    required this.color,
  });
}

/// ✅ UPDATED: Reels Model (Video) + Stats + subtitle
class StoreReel {
  final String id;
  final String storeId;
  final String title;
  final String subtitle; // اختياري
  final String videoUrl;
  final Color thumbColor;

  // ✅ stats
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
  ),
  StoreModel(
    id: 'fit-zone',
    name: 'Fit Zone Gym',
    category: 'نادي رياضي',
    rating: 4.5,
    distanceKm: 2.8,
    color: Color(0xFF1B5E20),
  ),
  StoreModel(
    id: 'pizza-house',
    name: 'Pizza House',
    category: 'مطعم بيتزا',
    rating: 4.6,
    distanceKm: 0.9,
    color: Color(0xFFD32F2F),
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
