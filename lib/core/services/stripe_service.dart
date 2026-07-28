import 'package:flutter/material.dart' show ThemeMode, debugPrint;
import 'package:flutter_stripe/flutter_stripe.dart';
import 'package:shoofha/core/api/api_client.dart';
import 'package:shoofha/core/config/feature_gates.dart';

/// Thrown when a payment is attempted while electronic payments are contained.
///
/// Carries an Arabic, user-presentable message. It exists so the caller cannot
/// mistake containment for a completed payment — the previous code returned a
/// plain `false` that was indistinguishable from "user cancelled", which is how
/// the broken Visa path became a silent no-op.
class PaymentUnavailableException implements Exception {
  final String message;
  const PaymentUnavailableException(this.message);

  @override
  String toString() => message;
}

class StripeService {
  static bool _initialized = false;

  /// Whether the Stripe SDK was actually initialized this run.
  static bool get isInitialized => _initialized;

  /// Initialize Stripe — only when electronic payments are enabled AND a real
  /// publishable key was supplied at build time.
  ///
  /// P0-PAY-CONTAINMENT: this used to be called as
  /// `StripeService.init('pk_test_placeholder')` from `main.dart`, which
  /// configured the payment SDK with an invalid key in every build including
  /// release. There is no key argument any more — the key comes from
  /// `FeatureGates.stripePublishableKey` (`--dart-define`) so a literal cannot
  /// be reintroduced at a call site.
  ///
  /// Returns without initializing when configuration is absent or invalid. It
  /// never throws: a payments misconfiguration must not prevent the app from
  /// starting, and it never logs the key.
  static Future<void> init() async {
    _initialized = false;

    if (!FeatureGates.electronicPaymentsEnabled) {
      debugPrint(
        '[payments] Stripe not initialized: electronic payments are disabled '
        'for this build (see FeatureGates.electronicPaymentsEnabled).',
      );
      return;
    }

    if (!FeatureGates.hasValidStripeKey) {
      // Deliberately reports only that configuration is missing/invalid —
      // never the value, prefix or length of whatever was supplied.
      debugPrint(
        '[payments] Stripe not initialized: STRIPE_PUBLISHABLE_KEY is missing '
        'or not a valid publishable key.',
      );
      return;
    }

    Stripe.publishableKey = FeatureGates.stripePublishableKey;
    await Stripe.instance.applySettings();
    _initialized = true;
    debugPrint('[payments] Stripe initialized.');
  }

  /// Full payment flow:
  /// 1. Create PaymentIntent on backend
  /// 2. Initialize PaymentSheet with client_secret
  /// 3. Present PaymentSheet to user
  /// Returns true if payment succeeded, false otherwise.
  /// Returns true only if a payment genuinely succeeded.
  ///
  /// Throws [PaymentUnavailableException] when electronic payments are
  /// contained or Stripe was never initialized — the caller must surface that
  /// to the user rather than treating it as a cancellation.
  static Future<bool> presentPaymentSheet({
    required String storeId,
    required List<Map<String, dynamic>> items,
    String? deliveryAddress,
    String? notes,
  }) async {
    // Fail closed BEFORE any network call. The order must not be created and
    // no request may be issued while the payment cycle is incomplete.
    if (!FeatureGates.electronicPaymentsEnabled || !_initialized) {
      throw const PaymentUnavailableException(
        'الدفع الإلكتروني غير متاح حالياً. يرجى اختيار الدفع عند الاستلام.',
      );
    }

    try {
      // 1. Create payment intent on backend.
      //
      // UNRESOLVED CONTRACT (release gate P1): this route does NOT exist on the
      // .NET API. The intent is created inline by `POST /orders` when
      // payment_method is card, and its client_secret comes back on
      // OrderResponseDto. Reconciling the two is an owner decision — either this
      // client switches to POST /orders, or the server grows this endpoint — so
      // it is deliberately NOT changed unilaterally here.
      //
      // Unreachable today: the gate above throws before this line.
      final res = await ApiClient.post('/orders/create-payment-intent', body: {
        'store_id': storeId,
        'items': items,
        if (deliveryAddress != null) 'delivery_address': deliveryAddress,
        if (notes != null) 'notes': notes,
      });

      final clientSecret = res['client_secret'] as String?;
      final publishableKey = res['publishable_key'] as String?;

      if (clientSecret == null || clientSecret.isEmpty) {
        debugPrint('Stripe: No client_secret returned from backend');
        return false;
      }

      // Update publishable key if backend provides one
      if (publishableKey != null && publishableKey.isNotEmpty) {
        Stripe.publishableKey = publishableKey;
        await Stripe.instance.applySettings();
      }

      // 2. Initialize the payment sheet
      await Stripe.instance.initPaymentSheet(
        paymentSheetParameters: SetupPaymentSheetParameters(
          paymentIntentClientSecret: clientSecret,
          merchantDisplayName: 'Shoofha',
          style: ThemeMode.system,
        ),
      );

      // 3. Present the payment sheet to user
      await Stripe.instance.presentPaymentSheet();

      // If we reach here, payment was successful
      return true;
    } on StripeException catch (e) {
      // User cancelled or payment failed
      debugPrint('Stripe Error: ${e.error.localizedMessage}');
      return false;
    } catch (e) {
      debugPrint('Payment Error: $e');
      return false;
    }
  }
}
