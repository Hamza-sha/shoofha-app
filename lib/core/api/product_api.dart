import 'api_client.dart';

class ProductApi {
  static Future<Map<String, dynamic>> listProducts({
    int page = 1,
    int perPage = 20,
    String? category,
    String? subcategory,
    String? search,
    String? storeId,
    String sort = 'newest',
  }) async {
    final params = <String, String>{
      'page': '$page',
      'per_page': '$perPage',
      'sort': sort,
    };
    if (category != null) params['category'] = category;
    if (subcategory != null) params['subcategory'] = subcategory;
    if (search != null) params['search'] = search;
    if (storeId != null) params['store_id'] = storeId;
    return ApiClient.get('/products', queryParams: params, auth: false);
  }

  static Future<Map<String, dynamic>> getProduct(String id) async {
    return ApiClient.get('/products/$id', auth: false);
  }

  static Future<Map<String, dynamic>> createProduct({
    required String name,
    required double price,
    required String category,
    String? description,
    String? subcategory,
    double? discountPrice,
    int stock = 0,
    String? imageUrl,
  }) async {
    return ApiClient.post('/products', body: {
      'name': name,
      'price': price,
      'category': category,
      if (description != null) 'description': description,
      if (subcategory != null) 'subcategory': subcategory,
      if (discountPrice != null) 'discount_price': discountPrice,
      'stock': stock,
      if (imageUrl != null) 'image_url': imageUrl,
    });
  }

  static Future<Map<String, dynamic>> updateProduct(String id, Map<String, dynamic> data) async {
    return ApiClient.put('/products/$id', body: data);
  }

  static Future<void> deleteProduct(String id) async {
    await ApiClient.delete('/products/$id');
  }
}
