import 'api_client.dart';
import 'package:shoofha/features/accounts/domain/account_models.dart';

class AccountApi {
  /// Fetch all active accounts the user belongs to (with truthful unread counts)
  static Future<List<AccountSummary>> getAccounts() async {
    try {
      final res = await ApiClient.get('/accounts');
      final items = res['items'] as List<dynamic>? ?? [];
      return items.map((item) => AccountSummary.fromMap(item as Map<String, dynamic>)).toList();
    } on ApiException catch (e) {
      if (e.statusCode == 404) return [];
      rethrow;
    }
  }

  /// Resolve current validated active account context from backend
  static Future<ActiveAccountContext> getActiveAccount() async {
    final res = await ApiClient.get('/accounts/active');
    return ActiveAccountContext.fromMap(res);
  }

  /// Switch persisted active account on backend (PUT /accounts/active)
  static Future<ActiveAccountContext> switchActiveAccount(String accountId) async {
    final res = await ApiClient.put('/accounts/active', body: {
      'account_id': accountId,
    });
    return ActiveAccountContext.fromMap(res);
  }

  /// Create a new Personal, Business, or Creator account
  static Future<ActiveAccountContext> createAccount({
    required String accountType,
    required String displayName,
    required String username,
    String? avatarUrl,
    String? bio,
    bool setActive = false,
  }) async {
    final body = <String, dynamic>{
      'account_type': accountType,
      'display_name': displayName,
      'username': username,
      'set_active': setActive,
    };
    if (avatarUrl != null && avatarUrl.isNotEmpty) body['avatar_url'] = avatarUrl;
    if (bio != null && bio.isNotEmpty) body['bio'] = bio;

    final res = await ApiClient.post('/accounts', body: body);
    return ActiveAccountContext.fromMap(res);
  }

  /// Get safe single-account profile details
  static Future<AccountSummary> getAccountDetails(String accountId) async {
    final res = await ApiClient.get('/accounts/$accountId');
    return AccountSummary.fromMap(res);
  }
}
