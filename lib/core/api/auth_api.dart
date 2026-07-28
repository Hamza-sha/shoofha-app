import 'package:flutter/foundation.dart';

import 'api_client.dart';

class AuthApi {
  static Future<Map<String, dynamic>> signup({
    required String name,
    required String password,
    String? phone,
    String? email,
  }) async {
    final payload = {
      'name': name,
      'password': password,
      if (phone != null && phone.isNotEmpty) 'phone': phone,
      if (email != null && email.isNotEmpty) 'email': email,
    };
    // NOTE: never log `payload` — it contains the plaintext password.
    return ApiClient.post('/auth/signup', body: payload, auth: false);
  }

  /// Login with phone **or** email. Backend branches on whether the
  /// identifier contains '@' to decide which column to match.
  ///
  /// The backend field is historically named `phone`, so we keep that wire
  /// name but accept any identifier.
  static Future<Map<String, dynamic>> login({
    required String identifier,
    required String password,
  }) async {
    return ApiClient.post('/auth/login', body: {
      'phone': identifier,
      'password': password,
    }, auth: false);
  }

  static Future<Map<String, dynamic>> sendOtp({String? phone, String? email}) async {
    final payload = {
      if (phone != null && phone.isNotEmpty) 'phone': phone,
      if (email != null && email.isNotEmpty) 'email': email,
    };
    try {
      final res = await ApiClient.post('/auth/send-otp', body: payload, auth: false);
      // Logs only that the call succeeded. The response body must never be
      // logged: a send-otp response can carry the OTP code itself, and the
      // project rules forbid an OTP code reaching any log sink.
      debugPrint('[auth] sendOtp: ok');
      return res;
    } on ApiException catch (e) {
      // Status code only — `e.message` is server-supplied text that may embed
      // the identifier or other detail we do not want in a log.
      debugPrint('[auth] sendOtp: failed (status ${e.statusCode})');
      rethrow;
    }
  }

  static Future<Map<String, dynamic>> verifyOtp({
    String? phone,
    String? email,
    required String code,
  }) async {
    final payload = {
      if (phone != null && phone.isNotEmpty) 'phone': phone,
      if (email != null && email.isNotEmpty) 'email': email,
      'code': code,
    };
    try {
      final res = await ApiClient.post('/auth/verify-otp', body: payload, auth: false);
      // SECURITY: the previous `print('verifyOtp success response: $res')` wrote
      // the ENTIRE response to the debug log. A successful verify-otp response
      // is the login payload — it carries `access_token` and `refresh_token`.
      // Logging tokens is forbidden outright, and on Android a log sink is not
      // a private channel. Log the outcome, never the body.
      debugPrint('[auth] verifyOtp: ok');
      return res;
    } on ApiException catch (e) {
      debugPrint('[auth] verifyOtp: failed (status ${e.statusCode})');
      rethrow;
    }
  }

  static Future<Map<String, dynamic>> resetPassword({
    String? phone,
    String? email,
    required String code,
    required String newPassword,
  }) async {
    return ApiClient.post('/auth/reset-password', body: {
      if (phone != null && phone.isNotEmpty) 'phone': phone,
      if (email != null && email.isNotEmpty) 'email': email,
      'code': code,
      'new_password': newPassword,
    }, auth: false);
  }

  static Future<Map<String, dynamic>> adminLogin({
    required String email,
    required String password,
  }) async {
    return ApiClient.post('/auth/admin-login', body: {
      'email': email,
      'password': password,
    }, auth: false);
  }

  static Future<Map<String, dynamic>> getMe() async {
    return ApiClient.get('/users/me');
  }

  /// Revoke the refresh token server-side so a logged-out session can't be
  /// resurrected within its 30-day window. Best-effort — the caller clears
  /// local tokens regardless of the outcome.
  static Future<Map<String, dynamic>> logout(String refreshToken) async {
    return ApiClient.post('/auth/logout', body: {'refresh_token': refreshToken});
  }

  static Future<Map<String, dynamic>> updateFcmToken(String token) async {
    return ApiClient.post('/auth/update-fcm-token', body: {'fcm_token': token});
  }

  static Future<Map<String, dynamic>> updateInterests(List<String> interests) async {
    return ApiClient.put('/users/me/interests', body: {'interests': interests});
  }

  /// Bridge client-side Firebase Phone Auth → backend verification.
  ///
  /// Call this immediately after `signInWithCredential` succeeds and you've
  /// fetched `user.getIdToken()`. The backend verifies the token with
  /// Firebase Admin (so the phone claim can't be forged) and flips
  /// `is_verified` on the matching User row.
  ///
  /// [phone] is a hint used when Firebase's phone_number claim doesn't
  /// exactly match the format stored locally (e.g. +962 vs 00962).
  static Future<Map<String, dynamic>> firebaseVerify({
    required String idToken,
    String? phone,
  }) async {
    return ApiClient.post('/auth/firebase-verify', body: {
      'id_token': idToken,
      if (phone != null && phone.isNotEmpty) 'phone': phone,
    }, auth: false);
  }

  static Future<Map<String, dynamic>> googleLogin({
    required String idToken,
    required String email,
    required String name,
    String? photoUrl,
  }) async {
    return ApiClient.post('/auth/google', body: {
      'id_token': idToken,
      'email': email,
      'name': name,
      if (photoUrl != null) 'photo_url': photoUrl,
    }, auth: false);
  }
}
