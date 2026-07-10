import 'package:flutter/material.dart' show ThemeMode, debugPrint;
import 'package:flutter_stripe/flutter_stripe.dart';
import 'package:shoofha/core/api/api_client.dart';

class StripeService {
  /// Initialize Stripe with a publishable key.
  /// Called once at app startup from main.dart.
  static Future<void> init(String publishableKey) async {
    Stripe.publishableKey = publishableKey;
    await Stripe.instance.applySettings();
  }

  /// Full payment flow:
  /// 1. Create PaymentIntent on backend
  /// 2. Initialize PaymentSheet with client_secret
  /// 3. Present PaymentSheet to user
  /// Returns true if payment succeeded, false otherwise.
  static Future<bool> presentPaymentSheet({
    required String storeId,
    required List<Map<String, dynamic>> items,
    String? deliveryAddress,
    String? notes,
  }) async {
    try {
      // 1. Create payment intent on backend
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
