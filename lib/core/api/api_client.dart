import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class ApiClient {
  // ─── Dynamic API base URL Configuration ───────────────────────────
  static String get baseUrl {
    const String envBase = String.fromEnvironment('API_BASE', defaultValue: '');
    if (envBase.isNotEmpty) return envBase;

    // Production build check
    const bool isProd = bool.fromEnvironment('dart.vm.product');
    if (isProd) return 'https://api.shoofha.com/api/v1';

    // Development emulator & local environments
    if (Platform.isAndroid) {
      return 'http://10.0.2.2:8080/api/v1';
    } else if (Platform.isIOS) {
      return 'http://localhost:8080/api/v1';
    }
    return 'http://127.0.0.1:8080/api/v1';
  }

  /// `wss://...` in production, `ws://...` for local development.
  static String get wsBaseUrl {
    final base = baseUrl;
    if (base.startsWith('https://')) {
      return 'wss://${base.substring(8)}';
    }
    return 'ws://${base.substring(7)}';
  }

  // ✅ Persistent HTTP client for connection reuse (keep-alive)
  static final http.Client _client = http.Client();

  // ✅ Request timeouts
  static const Duration _timeout = Duration(seconds: 30);        // GET / PUT / DELETE
  static const Duration _timeoutLong = Duration(seconds: 45);    // POST (email OTP, signup)

  static const _kAccessToken = 'shoofha_access_token';
  static const _kRefreshToken = 'shoofha_refresh_token';

  // ✅ Secure storage instance
  static const _secureStorage = FlutterSecureStorage();

  // ✅ Cached in-memory token (avoids repeated secure storage reads)
  static String? _cachedToken;

  static Future<String?>? _refreshFuture;

  // ─── Global 401 handler ──────────────────────────────────────────
  static void Function()? onUnauthorized;
  static bool _handlingUnauth = false;

  static Future<String?> getToken() async {
    if (_cachedToken != null) return _cachedToken;
    _cachedToken = await _secureStorage.read(key: _kAccessToken);
    return _cachedToken;
  }

  /// The persisted refresh token, needed so logout can revoke it server-side.
  static Future<String?> getRefreshToken() async {
    return _secureStorage.read(key: _kRefreshToken);
  }

  static Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
  }) async {
    _cachedToken = accessToken; // Update in-memory cache
    await _secureStorage.write(key: _kAccessToken, value: accessToken);
    await _secureStorage.write(key: _kRefreshToken, value: refreshToken);
  }

  static Future<void> clearTokens() async {
    _cachedToken = null; // Clear in-memory cache
    await _secureStorage.delete(key: _kAccessToken);
    await _secureStorage.delete(key: _kRefreshToken);
  }

  // ✅ Active Account ID for X-Shoofha-Account-Id header injection
  static String? activeAccountId;

  /// Supplies the Firebase App Check token attached as `X-Firebase-AppCheck`.
  ///
  /// Injected as a callback (wired in `main.dart` to `AppCheckService.getToken`)
  /// rather than imported directly, so `ApiClient` keeps no dependency on
  /// Firebase. `FirebaseAppCheck.instance` throws unless an app has been
  /// initialized, which would make every unit test that touches `ApiClient`
  /// require a Firebase runtime.
  ///
  /// Left null in tests, where no header is sent.
  static Future<String?> Function()? appCheckTokenProvider;

  /// The header name the .NET middleware reads
  /// (`Shoofha.WebApi.Middleware.AppCheckMiddleware.HeaderName`).
  static const String appCheckHeader = 'X-Firebase-AppCheck';

  static Future<Map<String, String>> _headers({bool auth = true, String? path}) async {
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      'Connection': 'keep-alive',
    };
    if (auth) {
      final token = await getToken();
      if (token != null) headers['Authorization'] = 'Bearer $token';
    }
    if (activeAccountId != null && activeAccountId!.isNotEmpty) {
      if (path == null || !path.startsWith('/auth/')) {
        headers['X-Shoofha-Account-Id'] = activeAccountId!;
      }
    }

    // App Check attestation. Previously the token was fetched by nobody:
    // `AppCheckService.getToken()` had zero callers, so initializing App Check
    // protected nothing at all.
    //
    // Best-effort by design. Attestation can legitimately fail (Play Integrity
    // unavailable, offline, emulator), and an attestation problem must not stop a
    // user from browsing or paying. The server decides what to do with an absent
    // token; it currently runs in monitor mode and rejects nothing.
    final appCheckProvider = appCheckTokenProvider;
    if (appCheckProvider != null) {
      try {
        final appCheckToken = await appCheckProvider();
        if (appCheckToken != null && appCheckToken.isNotEmpty) {
          headers[appCheckHeader] = appCheckToken;
        }
      } catch (_) {
        // Deliberately swallowed and NOT logged: the failure is expected on
        // unattestable devices, would be noisy on every request, and the token
        // must never reach a log line.
      }
    }

    return headers;
  }

  static Future<String?> refreshTokens() async {
    if (_refreshFuture != null) {
      return _refreshFuture;
    }
    _refreshFuture = _performRefresh();
    try {
      final token = await _refreshFuture;
      return token;
    } finally {
      _refreshFuture = null;
    }
  }

  static Future<String?> _performRefresh() async {
    try {
      final oldAccess = await _secureStorage.read(key: _kAccessToken);
      final oldRefresh = await _secureStorage.read(key: _kRefreshToken);
      if (oldAccess == null || oldRefresh == null) {
        return null;
      }

      final response = await _client.post(
        Uri.parse('$baseUrl/auth/refresh'),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: jsonEncode({
          'access_token': oldAccess,
          'refresh_token': oldRefresh,
        }),
      ).timeout(_timeoutLong);

      if (response.statusCode >= 200 && response.statusCode < 300) {
        final body = jsonDecode(response.body);
        final newAccess = body['access_token'] as String;
        final newRefresh = body['refresh_token'] as String;
        await saveTokens(accessToken: newAccess, refreshToken: newRefresh);
        return newAccess;
      }
    } catch (_) {}
    return null;
  }

  static Future<http.Response> _executeWithRetry(
    Future<http.Response> Function() requestFn, {
    int maxRetries = 3,
    Duration delay = const Duration(milliseconds: 500),
  }) async {
    int attempts = 0;
    while (true) {
      attempts++;
      try {
        final response = await requestFn();
        return response;
      } catch (e) {
        if (attempts >= maxRetries || e is TimeoutException || e is SocketException) {
          rethrow;
        }
        await Future.delayed(delay * attempts); // Exponential backoff
      }
    }
  }

  static Future<Map<String, dynamic>> get(
    String path, {
    bool auth = true,
    Map<String, String>? queryParams,
  }) async {
    final uri = Uri.parse('$baseUrl$path').replace(queryParameters: queryParams);
    try {
      final response = await _executeWithRetry(() async {
        return await _client
            .get(uri, headers: await _headers(auth: auth, path: path))
            .timeout(_timeout);
      });
      if (response.statusCode == 401 && auth) {
        final newToken = await refreshTokens();
        if (newToken != null) {
          final retryResponse = await _client
              .get(uri, headers: await _headers(auth: auth, path: path))
              .timeout(_timeout);
          return _handleResponse(retryResponse, authSent: auth);
        } else {
          _triggerUnauthorized();
          throw const ApiException(401, 'انتهت الجلسة — يرجى تسجيل الدخول مجدداً');
        }
      }
      return _handleResponse(response, authSent: auth);
    } on SocketException {
      throw const ApiException(0, 'لا يوجد اتصال بالإنترنت');
    } on TimeoutException {
      throw const ApiException(0, 'انتهت مهلة الاتصال — تأكد من اتصالك');
    } on http.ClientException {
      throw const ApiException(0, 'فشل الاتصال بالخادم');
    }
  }

  static Future<Map<String, dynamic>> post(
    String path, {
    Map<String, dynamic>? body,
    bool auth = true,
    Map<String, String>? queryParams,
  }) async {
    final uri = Uri.parse('$baseUrl$path').replace(queryParameters: queryParams);
    try {
      final response = await _executeWithRetry(() async {
        return await _client
            .post(
              uri,
              headers: await _headers(auth: auth, path: path),
              body: body != null ? jsonEncode(body) : null,
            )
            .timeout(_timeoutLong);
      });
      if (response.statusCode == 401 && auth) {
        final newToken = await refreshTokens();
        if (newToken != null) {
          final retryResponse = await _client
              .post(
                uri,
                headers: await _headers(auth: auth, path: path),
                body: body != null ? jsonEncode(body) : null,
              )
              .timeout(_timeoutLong);
          return _handleResponse(retryResponse, authSent: auth);
        } else {
          _triggerUnauthorized();
          throw const ApiException(401, 'انتهت الجلسة — يرجى تسجيل الدخول مجدداً');
        }
      }
      return _handleResponse(response, authSent: auth);
    } on SocketException {
      throw const ApiException(0, 'لا يوجد اتصال بالإنترنت');
    } on TimeoutException {
      throw const ApiException(0, 'انتهت مهلة الاتصال — تأكد أن السيرفر يعمل');
    } on http.ClientException {
      throw const ApiException(0, 'فشل الاتصال بالخادم');
    }
  }

  static Future<Map<String, dynamic>> put(
    String path, {
    Map<String, dynamic>? body,
    bool auth = true,
  }) async {
    final uri = Uri.parse('$baseUrl$path');
    try {
      final response = await _executeWithRetry(() async {
        return await _client
            .put(
              uri,
              headers: await _headers(auth: auth, path: path),
              body: body != null ? jsonEncode(body) : null,
            )
            .timeout(_timeout);
      });
      if (response.statusCode == 401 && auth) {
        final newToken = await refreshTokens();
        if (newToken != null) {
          final retryResponse = await _client
              .put(
                uri,
                headers: await _headers(auth: auth, path: path),
                body: body != null ? jsonEncode(body) : null,
              )
              .timeout(_timeout);
          return _handleResponse(retryResponse, authSent: auth);
        } else {
          _triggerUnauthorized();
          throw const ApiException(401, 'انتهت الجلسة — يرجى تسجيل الدخول مجدداً');
        }
      }
      return _handleResponse(response, authSent: auth);
    } on SocketException {
      throw const ApiException(0, 'لا يوجد اتصال بالإنترنت');
    } on http.ClientException {
      throw const ApiException(0, 'فشل الاتصال بالخادم');
    }
  }

  /// [body] is optional because some DELETE endpoints identify the target in the
  /// payload rather than the path — e.g. `DELETE /upload`, whose object key
  /// embeds an account id and therefore should not travel in a URL where it
  /// would land in proxy and server access logs.
  static Future<Map<String, dynamic>> delete(
    String path, {
    bool auth = true,
    Map<String, dynamic>? body,
  }) async {
    final uri = Uri.parse('$baseUrl$path');
    final encoded = body == null ? null : jsonEncode(body);
    try {
      final response = await _executeWithRetry(() async {
        return await _client
            .delete(uri, headers: await _headers(auth: auth, path: path), body: encoded)
            .timeout(_timeout);
      });
      if (response.statusCode == 401 && auth) {
        final newToken = await refreshTokens();
        if (newToken != null) {
          final retryResponse = await _client
              .delete(uri, headers: await _headers(auth: auth, path: path), body: encoded)
              .timeout(_timeout);
          if (retryResponse.statusCode == 204) return {'success': true};
          return _handleResponse(retryResponse, authSent: auth);
        } else {
          _triggerUnauthorized();
          throw const ApiException(401, 'انتهت الجلسة — يرجى تسجيل الدخول مجدداً');
        }
      }
      if (response.statusCode == 204) return {'success': true};
      return _handleResponse(response, authSent: auth);
    } on SocketException {
      throw const ApiException(0, 'لا يوجد اتصال بالإنترنت');
    } on http.ClientException {
      throw const ApiException(0, 'فشل الاتصال بالخادم');
    }
  }

  static Map<String, dynamic> _handleResponse(
    http.Response response, {
    bool authSent = false,
  }) {
    if (response.statusCode == 401 && authSent) {
      _triggerUnauthorized();
    }

    if (response.body.isEmpty) {
      if (response.statusCode >= 200 && response.statusCode < 300) {
        return {'success': true};
      }
      throw ApiException(response.statusCode, 'خطأ غير معروف');
    }
    final body = jsonDecode(response.body);
    if (response.statusCode >= 200 && response.statusCode < 300) {
      if (body is List) return {'data': body};
      return body as Map<String, dynamic>;
    }
    final detail = body is Map
        ? (body['detail'] ?? body['message'] ?? body['errors'] ?? 'خطأ غير معروف')
        : 'خطأ غير معروف';
    throw ApiException(response.statusCode, detail.toString());
  }

  static void _triggerUnauthorized() {
    if (_handlingUnauth) return;
    _handlingUnauth = true;
    final cb = onUnauthorized;
    if (cb != null) {
      Future.microtask(() {
        try {
          cb();
        } finally {
          _handlingUnauth = false;
        }
      });
    } else {
      _handlingUnauth = false;
    }
  }
}

class ApiException implements Exception {
  final int statusCode;
  final String message;
  const ApiException(this.statusCode, this.message);

  @override
  String toString() => 'ApiException($statusCode): $message';
}
