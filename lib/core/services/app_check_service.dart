import 'package:flutter/foundation.dart';
import 'package:firebase_app_check/firebase_app_check.dart';

/// Firebase App Check service to protect APIs from abuse.
///
/// Uses:
///   - Debug provider in debug mode
///   - Play Integrity on Android (release)
///   - Device Check / App Attest on iOS (release)
class AppCheckService {
  /// Initialize App Check — call once from main()
  static Future<void> initialize() async {
    await FirebaseAppCheck.instance.activate(
      // ignore: deprecated_member_use
      androidProvider: kDebugMode
          ? AndroidProvider.debug
          : AndroidProvider.playIntegrity,
      // ignore: deprecated_member_use
      appleProvider: kDebugMode
          ? AppleProvider.debug
          : AppleProvider.deviceCheck,
    );
    debugPrint('App Check initialized');
  }

  /// Get the current App Check token (for custom backend validation)
  static Future<String?> getToken() async {
    try {
      final token = await FirebaseAppCheck.instance.getToken();
      return token;
    } catch (e) {
      debugPrint('App Check getToken error: $e');
      return null;
    }
  }
}
