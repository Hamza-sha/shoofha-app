import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';

/// Crashlytics service with custom keys for Shoofha.
///
/// Custom keys logged:
///   user_role: customer / merchant / admin / guest
///   store_id: current store being viewed
///   screen_name: current screen
///   order_id: active order
///   payment_provider: stripe / cod
class CrashlyticsService {
  static FirebaseCrashlytics get _instance => FirebaseCrashlytics.instance;

  /// Initialize Crashlytics — call once from main()
  static Future<void> initialize() async {
    // Disable in debug mode, enable in release
    await _instance.setCrashlyticsCollectionEnabled(!kDebugMode);

    // Catch Flutter framework errors
    FlutterError.onError = (details) {
      _instance.recordFlutterFatalError(details);
    };

    // Catch async errors not caught by Flutter
    PlatformDispatcher.instance.onError = (error, stack) {
      _instance.recordError(error, stack, fatal: true);
      return true;
    };
  }

  // ── User Identity ──

  /// Set the user ID for crash reports
  static Future<void> setUserId(String userId) async {
    await _instance.setUserIdentifier(userId);
  }

  /// Clear user ID (on logout)
  static Future<void> clearUserId() async {
    await _instance.setUserIdentifier('');
  }

  // ── Custom Keys ──

  /// Set user role: customer, merchant, admin, guest
  static Future<void> setUserRole(String role) async {
    await _instance.setCustomKey('user_role', role);
  }

  /// Set current screen name for crash context
  static Future<void> setScreenName(String screen) async {
    await _instance.setCustomKey('screen_name', screen);
  }

  /// Set store ID being viewed/managed
  static Future<void> setStoreId(String storeId) async {
    await _instance.setCustomKey('store_id', storeId);
  }

  /// Set active order ID
  static Future<void> setOrderId(String orderId) async {
    await _instance.setCustomKey('order_id', orderId);
  }

  /// Set payment provider in use
  static Future<void> setPaymentProvider(String provider) async {
    await _instance.setCustomKey('payment_provider', provider);
  }

  /// Set locale for crash context
  static Future<void> setLocale(String locale) async {
    await _instance.setCustomKey('app_locale', locale);
  }

  // ── Logging ──

  /// Log a message for crash context (appears in Crashlytics logs)
  static void log(String message) {
    _instance.log(message);
  }

  /// Record a non-fatal error
  static Future<void> recordError(
    dynamic error,
    StackTrace? stack, {
    String? reason,
    bool fatal = false,
  }) async {
    await _instance.recordError(
      error,
      stack,
      reason: reason ?? 'Non-fatal error',
      fatal: fatal,
    );
  }

  /// Record a non-fatal exception with context
  static Future<void> recordException(
    dynamic exception, {
    StackTrace? stack,
    String? screen,
    String? action,
  }) async {
    if (screen != null) await setScreenName(screen);
    if (action != null) log('Action: $action');
    await _instance.recordError(exception, stack ?? StackTrace.current);
  }
}
