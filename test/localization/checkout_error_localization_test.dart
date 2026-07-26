// Regression guard: checkout failures must reach the user as Arabic text.
//
// `_friendlyCheckoutError` in
// lib/features/commerce/presentation/screens/checkout_screen.dart used to
// return bare localization KEYS (e.g. the literal string 'store_not_verified').
// Its only caller passes the result straight into `PremiumSnackBar.show(...)`,
// so on a 403 the user was shown the identifier `store_not_verified` instead of
// "هذا المتجر لم يكتمل توثيقه — لا يمكن استلام الطلب الآن".
//
// Two independent assertions, because either one alone can be defeated:
//
//   1. Data:   every key the function can reach resolves to real text in BOTH
//              locales. `AppLocalizations.tr()` falls back to returning the key
//              itself when a lookup misses, so "resolves to itself" is exactly
//              the bug signature and is what we assert against.
//   2. Source: the function body contains no `return '<snake_case_key>';`.
//              This catches a future edit that adds a new branch and forgets
//              the `t.tr(...)` wrapper — which assertion (1) cannot see,
//              because a key that is never translated still exists in the map.

import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shoofha/core/localization/app_localizations.dart';

/// Every key reachable from `_friendlyCheckoutError`, plus the partial-order
/// suffix appended at the call site.
const _checkoutErrorKeys = <String>[
  'store_not_verified',
  'products_unavailable',
  'session_expired',
  'connection_failed_retry',
  'stripe_payment_failed',
  'unexpected_error_retry',
  'partial_orders_created',
];

const _checkoutScreenPath =
    'lib/features/commerce/presentation/screens/checkout_screen.dart';

/// Extracts the body of `_friendlyCheckoutError` by brace matching, so the
/// source assertion is scoped to that function and cannot be tripped by an
/// unrelated `return 'some_key';` elsewhere in a 1500-line file.
String _friendlyCheckoutErrorBody(String source) {
  const marker = 'String _friendlyCheckoutError(';
  final start = source.indexOf(marker);
  expect(
    start,
    isNot(-1),
    reason: '_friendlyCheckoutError not found in $_checkoutScreenPath. '
        'If it was renamed, update this test to match.',
  );

  final openBrace = source.indexOf('{', start);
  expect(openBrace, isNot(-1));

  var depth = 0;
  for (var i = openBrace; i < source.length; i++) {
    if (source[i] == '{') depth++;
    if (source[i] == '}') {
      depth--;
      if (depth == 0) return source.substring(openBrace, i + 1);
    }
  }
  fail('Unbalanced braces while scanning _friendlyCheckoutError.');
}

void main() {
  group('checkout error messages are localized, not raw keys', () {
    test('every checkout error key resolves to real text in Arabic', () {
      final ar = AppLocalizations(const Locale('ar'));

      for (final key in _checkoutErrorKeys) {
        final value = ar.tr(key);
        expect(
          value,
          isNot(key),
          reason: 'tr("$key") returned the key itself, which means the Arabic '
              'translation is missing. The user would see "$key".',
        );
        expect(value.trim(), isNotEmpty, reason: 'tr("$key") is blank.');
      }
    });

    test('every checkout error key resolves to real text in English', () {
      final en = AppLocalizations(const Locale('en'));

      for (final key in _checkoutErrorKeys) {
        final value = en.tr(key);
        expect(
          value,
          isNot(key),
          reason: 'tr("$key") returned the key itself in the en locale.',
        );
        expect(value.trim(), isNotEmpty, reason: 'tr("$key") is blank.');
      }
    });

    test('_friendlyCheckoutError never returns a bare localization key', () {
      final file = File(_checkoutScreenPath);
      expect(
        file.existsSync(),
        isTrue,
        reason: 'Run this test from the Flutter project root.',
      );

      final body = _friendlyCheckoutErrorBody(file.readAsStringSync());

      // A bare key looks like:  return 'snake_case_identifier';
      // Translated returns look like:  return t.tr('snake_case_identifier');
      // Arabic literals are fine (PaymentUnavailableException carries one), so
      // the pattern is restricted to ASCII snake_case identifiers.
      final bareKey = RegExp(r"""return\s+(['"])([a-z0-9]+(?:_[a-z0-9]+)+)\1\s*;""");
      final offenders = bareKey
          .allMatches(body)
          .map((m) => m.group(2)!)
          .toList();

      expect(
        offenders,
        isEmpty,
        reason: '_friendlyCheckoutError returns raw localization key(s): '
            '${offenders.join(', ')}. The caller renders the returned string '
            'directly in a snackbar, so this shows the identifier to the user. '
            "Wrap it: return t.tr('<key>');",
      );
    });

    test('_friendlyCheckoutError actually performs translation lookups', () {
      final body =
          _friendlyCheckoutErrorBody(File(_checkoutScreenPath).readAsStringSync());

      // Guards against the opposite failure: someone "fixes" the bare-key
      // assertion by inlining Arabic literals, which would drop en support and
      // desynchronise from AppLocalizations.
      expect(
        body.contains('.tr('),
        isTrue,
        reason: '_friendlyCheckoutError no longer calls tr(). Error text must '
            'come from AppLocalizations, not inline literals.',
      );
    });
  });
}
