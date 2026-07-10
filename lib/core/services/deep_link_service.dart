import 'package:share_plus/share_plus.dart';

class DeepLinkService {
  /// Base URL for deep links (replace with real domain when ready)
  static const String _baseUrl = 'https://shoofha.app';

  static String storeUrl(String storeId) => '$_baseUrl/store/$storeId';
  static String productUrl(String productId) => '$_baseUrl/product/$productId';
  static String reelUrl(String reelId) => '$_baseUrl/reel/$reelId';
  static String orderUrl(String orderId) => '$_baseUrl/orders/$orderId';

  static Future<void> shareStore({
    required String storeId,
    required String storeName,
    String? category,
  }) async {
    final url = storeUrl(storeId);
    final cat = category != null ? ' ($category)' : '';
    await Share.share(
      'اكتشف "$storeName"$cat على تطبيق شوفها!\n\nتصفح أحدث منتجاتهم وريلاتهم الآن\n$url',
      subject: 'متجر $storeName على شوفها',
    );
  }

  static Future<void> shareProduct({
    required String productId,
    required String productName,
    required String storeName,
    double? price,
  }) async {
    final url = productUrl(productId);
    final priceText = price != null ? '\nالسعر: ${price.toStringAsFixed(2)} د.أ' : '';
    await Share.share(
      'شوف "$productName" من $storeName$priceText\n\n$url',
      subject: '$productName - شوفها',
    );
  }

  static Future<void> shareReel({
    required String reelId,
    required String storeName,
    String? title,
  }) async {
    final url = reelUrl(reelId);
    final titleText = title != null && title.isNotEmpty ? ' - $title' : '';
    await Share.share(
      'شوف ريل $storeName$titleText على شوفها!\n$url',
      subject: 'ريل من $storeName - شوفها',
    );
  }
}
