// Regression guard for P0-PAY-CONTAINMENT.
//
// Baseline behaviour this locks out:
//   * main.dart called StripeService.init('pk_test_placeholder') — a literal
//     placeholder key applied unconditionally, including in release builds.
//   * The Visa checkout branch POSTed to /orders/create-payment-intent, a route
//     that does not exist on the .NET API. The 404 was swallowed into a bare
//     `false`, indistinguishable from "user cancelled", so tapping Visa was a
//     silent no-op.
//   * checkout_screen fabricated an 'SH-<millis>' order number when the server
//     returned none, showing the user an id matching no database row.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shoofha/core/config/feature_gates.dart';
import 'package:shoofha/core/services/stripe_service.dart';

String _stripLineComments(String source) {
  return source
      .split('\n')
      .map((line) {
        final idx = line.indexOf('//');
        return idx == -1 ? line : line.substring(0, idx);
      })
      .join('\n');
}

void main() {
  group('no Stripe key literals in source', () {
    test('lib/ contains no pk_test / pk_live / sk_ literal', () {
      final offenders = <String>[];
      final files = Directory('lib')
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'));

      // A real key is a prefix followed by a long random body. Requiring that
      // body distinguishes an actual embedded key from the bare prefix
      // *strings* that feature_gates.dart legitimately uses to VALIDATE a key
      // supplied at build time (e.g. `key.startsWith('pk_live_')`).
      final keyLiteral = RegExp(
        r"""['"](pk_test_|pk_live_|sk_test_|sk_live_|whsec_)[A-Za-z0-9]{8,}""",
      );

      for (final file in files) {
        final code = _stripLineComments(file.readAsStringSync());
        if (keyLiteral.hasMatch(code)) {
          offenders.add(file.path);
        }
      }

      expect(
        offenders,
        isEmpty,
        reason: 'Hardcoded Stripe key literal found in: '
            '${offenders.join(', ')}. Supply the publishable key via '
            '--dart-define=STRIPE_PUBLISHABLE_KEY. A secret key must never '
            'appear in the Flutter app at all.',
      );
    });

    test('main.dart does not pass a key argument to StripeService.init', () {
      final main = _stripLineComments(File('lib/main.dart').readAsStringSync());
      expect(main.contains('StripeService.init()'), isTrue);
      expect(main.contains('pk_test'), isFalse);
      expect(main.contains('placeholder'), isFalse);
    });
  });

  group('FeatureGates — production defaults are closed', () {
    test('electronic payments are disabled', () {
      expect(FeatureGates.electronicPaymentsEnabled, isFalse);
    });

    test('Firestore chat is disabled', () {
      expect(FeatureGates.firebaseChatEnabled, isFalse);
    });

    test('direct Firebase uploads are disabled', () {
      expect(FeatureGates.directFirebaseUploadsEnabled, isFalse);
    });

    test('cash on delivery remains available', () {
      // COD is the only complete order cycle; containment must not break it.
      expect(FeatureGates.cashOnDeliveryEnabled, isTrue);
    });

    test('no Stripe key is configured in a plain test/debug build', () {
      // No --dart-define is supplied here, so this must be false. If it is
      // ever true without a define, a literal has crept back in.
      expect(FeatureGates.hasValidStripeKey, isFalse);
    });

    test('Stripe cannot initialize without both gate and valid key', () {
      expect(FeatureGates.canInitializeStripe, isFalse);
    });

    test('diagnostics never expose the key itself', () {
      final diag = FeatureGates.diagnostics();
      expect(diag['stripe_key_configured'], isFalse);
      // Only booleans — no string that could carry key material.
      for (final value in diag.values) {
        expect(value, isA<bool>());
      }
    });
  });

  group('StripeService fails closed', () {
    test('init() does not initialize while payments are contained', () async {
      await StripeService.init();
      expect(StripeService.isInitialized, isFalse);
    });

    test(
      'presentPaymentSheet throws PaymentUnavailableException instead of '
      'returning a bare false',
      () async {
        // The distinction matters: `false` was treated as "user cancelled" and
        // silently abandoned checkout with no message.
        await expectLater(
          StripeService.presentPaymentSheet(storeId: 'store-1', items: const []),
          throwsA(isA<PaymentUnavailableException>()),
        );
      },
    );

    test('the containment message is user-presentable Arabic', () {
      const ex = PaymentUnavailableException(
        'الدفع الإلكتروني غير متاح حالياً. يرجى اختيار الدفع عند الاستلام.',
      );
      expect(ex.message, contains('غير متاح'));
      // Must not leak internals to the user.
      expect(ex.message, isNot(contains('Exception')));
      expect(ex.message.toLowerCase(), isNot(contains('stripe')));
    });
  });

  group('no fabricated order identifiers', () {
    test('checkout no longer generates client-side order ids', () {
      final src = _stripLineComments(
        File('lib/features/commerce/presentation/screens/checkout_screen.dart')
            .readAsStringSync(),
      );
      expect(
        src.contains('_generateOrderId'),
        isFalse,
        reason: 'A client-generated order number was reintroduced. Order ids '
            'must come from the backend only.',
      );
      expect(src.contains("'SH-"), isFalse);
    });
  });
}
