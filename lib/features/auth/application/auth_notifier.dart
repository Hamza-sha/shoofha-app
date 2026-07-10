import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shoofha/core/api/api_client.dart';
import 'package:shoofha/core/api/auth_api.dart';
import 'package:shoofha/core/services/firebase_auth_service.dart';
import 'package:shoofha/core/services/google_auth_service.dart';
import 'package:shoofha/core/services/push_notif_service.dart';
import 'package:shoofha/core/services/crashlytics_service.dart';
import 'package:shoofha/core/services/analytics_service.dart';

const _kUserJson = 'shoofha_user_json';
const _kCompletedInterests = 'shoofha_completed_interests';
const _kCompletedStoreSetup = 'shoofha_completed_store_setup';
const _kUserInterests = 'shoofha_user_interests';

class AuthUser {
  final String id;
  final String name;
  final String email;
  final String? phone;
  final String role;
  final bool isGuest;

  const AuthUser({
    required this.id,
    required this.name,
    required this.email,
    this.phone,
    this.role = 'user',
    this.isGuest = false,
  });

  bool get isAdmin => role == 'admin';
  bool get isMerchant => role == 'merchant';

  factory AuthUser.guest() {
    return AuthUser(
      id: 'guest',
      name: 'Guest',
      email: 'guest@shoofha.local',
      role: 'guest',
      isGuest: true,
    );
  }

  Map<String, dynamic> toMap() => {
    'id': id,
    'name': name,
    'email': email,
    'phone': phone,
    'role': role,
    'isGuest': isGuest,
  };

  factory AuthUser.fromMap(Map<String, dynamic> map) => AuthUser(
    id: (map['id'] ?? '').toString(),
    name: (map['name'] ?? '').toString(),
    email: (map['email'] ?? '').toString(),
    phone: map['phone'] as String?,
    role: (map['role'] ?? 'user').toString(),
    isGuest: (map['isGuest'] ?? false) == true,
  );
}

class AuthNotifier extends ChangeNotifier {
  AuthUser? _user;
  bool _hasCompletedInterests = false;
  bool _hasCompletedStoreSetup = false;
  List<String> _interests = [];

  /// Tokens returned by the backend at signup are held in memory here
  /// until OTP verification succeeds. They are intentionally NOT persisted
  /// to SharedPreferences beforehand — that way an unverified account can
  /// never survive an app restart with a valid session. If the user kills
  /// the app mid-OTP, they restart from the sign-up flow.
  String? _pendingAccessToken;
  String? _pendingRefreshToken;

  AuthUser? get user => _user;
  bool get isLoggedIn => _user != null;
  bool get isGuest => _user?.isGuest == true;
  bool get hasCompletedInterests => _hasCompletedInterests;
  bool get hasCompletedStoreSetup => _hasCompletedStoreSetup;
  static const _secureStorage = FlutterSecureStorage();

  List<String> get interests => _interests;

  Future<void> restore() async {
    final prefs = await SharedPreferences.getInstance();

    String? raw;
    try {
      raw = await _secureStorage.read(key: _kUserJson);
    } catch (_) {}

    if (raw != null && raw.trim().isNotEmpty) {
      try {
        final map = jsonDecode(raw) as Map<String, dynamic>;
        _user = AuthUser.fromMap(map);
      } catch (_) {
        _user = null;
      }
    }

    _hasCompletedInterests = prefs.getBool(_kCompletedInterests) ?? false;
    _hasCompletedStoreSetup = prefs.getBool(_kCompletedStoreSetup) ?? false;
    _interests = prefs.getStringList(_kUserInterests) ?? [];
    notifyListeners();

    // Refresh from backend in the background so a role change made by an
    // admin (e.g. KYC approval flipping user → merchant) lands without
    // needing the user to logout/login. Fire-and-forget — failures here
    // shouldn't block the UI.
    if (_user != null && !_user!.isGuest) {
      refreshFromBackend();
    }
  }

  /// Pull the latest user record from /users/me. The role on the server is
  /// authoritative — if it changed (e.g. admin approved this user's store),
  /// we update the local copy and persist it. Notifies listeners so the
  /// Profile / router re-render.
  Future<void> refreshFromBackend() async {
    try {
      final res = await AuthApi.getMe();
      if (_user == null) return;
      final newRole = (res['role'] ?? _user!.role).toString();
      // Only update if something actually changed — avoids spurious rebuilds.
      if (newRole != _user!.role || (res['email'] ?? '') != _user!.email) {
        _user = AuthUser(
          id: _user!.id,
          name: (res['name'] ?? _user!.name).toString(),
          email: (res['email'] ?? _user!.email).toString(),
          phone: (res['phone'] ?? _user!.phone)?.toString(),
          role: newRole,
          isGuest: false,
        );
        await _persist();
        notifyListeners();
      }
    } catch (e) {
      debugPrint('[auth] refreshFromBackend failed: $e');
    }
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();

    if (_user == null) {
      try {
        await _secureStorage.delete(key: _kUserJson);
      } catch (_) {}
    } else {
      try {
        await _secureStorage.write(key: _kUserJson, value: jsonEncode(_user!.toMap()));
      } catch (_) {}
    }

    await prefs.setBool(_kCompletedInterests, _hasCompletedInterests);
    await prefs.setBool(_kCompletedStoreSetup, _hasCompletedStoreSetup);
    await prefs.setStringList(_kUserInterests, _interests);
  }

  Future<void> signIn({required String email, required String password}) async {
    try {
      // `email` here is really a generic identifier — can be phone or email.
      // Backend branches internally on presence of '@'.
      final res = await AuthApi.login(identifier: email, password: password);

      await ApiClient.saveTokens(
        accessToken: res['access_token'] as String,
        refreshToken: res['refresh_token'] as String,
      );

      // Mirror to Firebase Auth so the user shows up in the Firebase
      // console with their real email instead of "Anonymous". Only mirrors
      // when the identifier looks like an email — phone identifiers are
      // already handled by the Phone Auth flow.
      if (email.contains('@')) {
        // Fire and forget — backend login already succeeded.
        FirebaseAuthService.mirrorEmailLogin(email: email, password: password);
      }

      final role = (res['role'] ?? 'user').toString();

      _user = AuthUser(
        id: (res['user_id'] ?? '').toString(),
        name: (res['name'] ?? 'Shoofha User').toString(),
        email: email.isNotEmpty ? email : 'user@shoofha.local',
        role: role,
        isGuest: false,
      );

      _hasCompletedInterests = true;
      _hasCompletedStoreSetup = true;

      await _persist();
      notifyListeners();

      // Sync FCM token with backend
      PushNotifService.syncTokenAfterLogin();

      // Sync analytics & crashlytics
      CrashlyticsService.setUserId(_user!.id);
      CrashlyticsService.setUserRole(_user!.role);
      AnalyticsService.setUserId(_user!.id);
      AnalyticsService.setUserRole(_user!.role);
      AnalyticsService.logLogin('phone');
    } on ApiException {
      rethrow;
    }
  }

  Future<void> signUp({
    required String name,
    required String email,
    required String phone,
    required String password,
  }) async {
    try {
      final res = await AuthApi.signup(
        name: name,
        password: password,
        phone: phone.isNotEmpty ? phone : null,
        email: email.isNotEmpty ? email : null,
      );

      // Mirror to Firebase Auth — same reason as in signIn(). Without this,
      // every signed-up user shows as "Anonymous" in the Firebase console
      // because we only have a backend account, no Firebase account.
      // Phone-only signups are skipped: the Firebase phone-auth flow on the
      // OTP screen creates the proper Firebase user itself.
      if (email.isNotEmpty) {
        FirebaseAuthService.mirrorEmailSignup(
          email: email,
          password: password,
          displayName: name,
        );
      }

      // Security: hold tokens in memory ONLY until OTP verification.
      // They are persisted by `verifyOtpSuccess()` after the user proves
      // ownership of the phone/email. `send-otp` and `verify-otp` are
      // unauthenticated endpoints, so this does not break the OTP flow.
      _pendingAccessToken = res['access_token'] as String;
      _pendingRefreshToken = res['refresh_token'] as String;

      final role = (res['role'] ?? 'user').toString();

      _user = AuthUser(
        id: (res['user_id'] ?? '').toString(),
        name: (res['name'] ?? name).toString(),
        email: email.isNotEmpty ? email : '$phone@shoofha.local',
        phone: phone.isNotEmpty ? phone : null,
        role: role,
        isGuest: false,
      );

      _hasCompletedInterests = false;
      _hasCompletedStoreSetup = false;

      await _persist();
      notifyListeners();

      // NOTE: FCM sync is intentionally deferred to `verifyOtpSuccess()`,
      // because it needs a persisted bearer token (which we don't write
      // until the OTP step completes).

      // Sync analytics & crashlytics — purely local Firebase SDK calls,
      // safe to tag the pending user here.
      CrashlyticsService.setUserId(_user!.id);
      CrashlyticsService.setUserRole(_user!.role);
      AnalyticsService.setUserId(_user!.id);
      AnalyticsService.setUserRole(_user!.role);
      AnalyticsService.logSignUp('phone');
    } on ApiException {
      rethrow;
    }
  }

  Future<void> adminLogin({required String email, required String password}) async {
    try {
      final res = await AuthApi.adminLogin(email: email, password: password);

      await ApiClient.saveTokens(
        accessToken: res['access_token'] as String,
        refreshToken: res['refresh_token'] as String,
      );

      _user = AuthUser(
        id: (res['user_id'] ?? '').toString(),
        name: (res['name'] ?? 'Admin').toString(),
        email: email,
        role: 'admin',
        isGuest: false,
      );

      _hasCompletedInterests = true;
      _hasCompletedStoreSetup = true;
      await _persist();
      notifyListeners();
    } on ApiException {
      rethrow;
    }
  }

  Future<void> verifyOtpSuccess() async {
    if (_user == null) return;

    // Commit the signup-time tokens to persistent storage now that the
    // user has proven ownership of the phone/email via OTP.
    final justCommittedTokens =
        _pendingAccessToken != null && _pendingRefreshToken != null;
    if (justCommittedTokens) {
      await ApiClient.saveTokens(
        accessToken: _pendingAccessToken!,
        refreshToken: _pendingRefreshToken!,
      );
      _pendingAccessToken = null;
      _pendingRefreshToken = null;
    }

    await _persist();
    notifyListeners();

    // Now that a bearer token exists, sync FCM registration with backend.
    if (justCommittedTokens) {
      PushNotifService.syncTokenAfterLogin();
    }
  }

  Future<void> saveInterests(List<String> selected) async {
    _interests = selected;
    _hasCompletedInterests = true;
    await _persist();
    // Save to backend
    try {
      await AuthApi.updateInterests(selected);
    } catch (_) {}
    notifyListeners();
  }

  void completeInterests() {
    _hasCompletedInterests = true;
    notifyListeners();
    _persist();
  }

  void completeStoreSetup() {
    _hasCompletedStoreSetup = true;
    _hasCompletedInterests = true;
    // The user *is not yet a merchant* — they just submitted a store draft.
    // Their role stays "user" until the admin approves the KYC docs. The
    // Profile entries reflect this: regular customer view, with a "متجري"
    // entry that links to a status page (not a full merchant dashboard).
    notifyListeners();
    _persist();
  }

  Future<void> continueAsGuest() async {
    _user = AuthUser.guest();
    _hasCompletedInterests = true;
    _hasCompletedStoreSetup = true;
    await _persist();
    notifyListeners();

    CrashlyticsService.setUserRole('guest');
    AnalyticsService.logGuestEntry();
  }

  Future<void> logOut() async {
    _user = null;
    _hasCompletedInterests = false;
    _hasCompletedStoreSetup = false;
    _interests = [];
    // Drop any in-memory pending signup tokens too, so a cancelled
    // signup can't leave a half-authenticated session around.
    _pendingAccessToken = null;
    _pendingRefreshToken = null;

    // Revoke the refresh token server-side BEFORE clearing local storage.
    // Best-effort: a network failure here must not block logout.
    try {
      final refresh = await ApiClient.getRefreshToken();
      if (refresh != null && refresh.isNotEmpty) {
        await AuthApi.logout(refresh);
      }
    } catch (_) {}

    await ApiClient.clearTokens();
    
    // Also sign out from Google if they used it
    try {
      await GoogleAuthService.signOut();
    } catch (_) {}

    // Clear analytics & crashlytics user
    CrashlyticsService.clearUserId();
    AnalyticsService.setUserId(null);

    await _persist();
    notifyListeners();
  }

  Future<void> signInWithGoogle() async {
    try {
      final cred = await GoogleAuthService.signInWithGoogle();
      if (cred == null) return; // Canceled

      final user = cred.user;
      if (user == null) throw Exception('No Google User data');

      final token = await user.getIdToken();
      if (token == null) throw Exception('Failed to get Google ID Token');

      // Call the real backend endpoint instead of mocking
      final res = await AuthApi.googleLogin(
        idToken: token,
        email: user.email ?? '',
        name: user.displayName ?? 'Google User',
        photoUrl: user.photoURL,
      );

      await ApiClient.saveTokens(
        accessToken: res['access_token'] as String,
        refreshToken: res['refresh_token'] as String,
      );

      _user = AuthUser(
        id: (res['user_id'] ?? '').toString(),
        name: (res['name'] ?? user.displayName).toString(),
        email: (user.email ?? '').toString(),
        role: (res['role'] ?? 'user').toString(),
        isGuest: false,
      );
      
      _hasCompletedInterests = true;
      _hasCompletedStoreSetup = true;

      await _persist();
      notifyListeners();

      PushNotifService.syncTokenAfterLogin();

      CrashlyticsService.setUserId(_user!.id);
      CrashlyticsService.setUserRole(_user!.role);
      AnalyticsService.setUserId(_user!.id);
      AnalyticsService.setUserRole(_user!.role);
      AnalyticsService.logLogin('google');
    } catch (e) {
      throw ApiException(500, 'فشل الدخول بجوجل: ${e.toString()}');
    }
  }
}

final authNotifier = AuthNotifier();
