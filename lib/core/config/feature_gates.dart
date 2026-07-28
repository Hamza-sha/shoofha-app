import 'package:flutter/foundation.dart';

/// Centralized production capability gates (Phase 1 — P0 containment).
///
/// A feature belongs here when it is **wired into the UI but not production
/// ready**. The gate is the single place that decides whether the UI may offer
/// it at all, replacing checks scattered across screens and services.
///
/// ## Rules for using a gate
///
/// * If a gate is `false`, the UI must **not** issue the network call. Show an
///   explicit unavailable state instead. Never show a spinner that resolves
///   into a fake success, and never create a record that implies the feature
///   ran.
/// * A gate is a **product/UX control, not a security boundary.** The server
///   and the Firebase rules must independently reject the operation. Every gate
///   below is paired with a server-side or rules-side denial — see the comment
///   on each one. Do not add a gate whose only enforcement is this file.
/// * Defaults are **closed in release builds**. A gate opens only when its
///   stated launch condition is satisfied, which for payments means real
///   configuration supplied at build time.
///
/// Remote Config is deliberately NOT consulted here. A remotely flippable flag
/// that could switch a payment path on without a corresponding server change is
/// exactly the kind of single point of failure this file exists to prevent.
class FeatureGates {
  const FeatureGates._();

  /// Compile-time Stripe publishable key, supplied per build:
  ///
  /// ```
  /// flutter build apk --dart-define=STRIPE_PUBLISHABLE_KEY=pk_live_xxx
  /// ```
  ///
  /// Empty when not provided. Never hardcode a key here or in `main.dart`.
  static const String stripePublishableKey =
      String.fromEnvironment('STRIPE_PUBLISHABLE_KEY');

  /// True only for a syntactically valid Stripe *publishable* key.
  ///
  /// Rejects the historical `pk_test_placeholder` literal explicitly, and
  /// rejects anything shaped like a **secret** key — a secret key must never
  /// reach the client, so if one is passed in we treat the configuration as
  /// invalid rather than quietly using it.
  static bool get hasValidStripeKey {
    final key = stripePublishableKey.trim();
    if (key.isEmpty) return false;
    if (key.contains('placeholder')) return false;
    if (key.startsWith('sk_') || key.startsWith('rk_')) return false;
    if (!key.startsWith('pk_test_') && !key.startsWith('pk_live_')) return false;
    // Real Stripe publishable keys are far longer than their prefix.
    return key.length > 20;
  }

  /// Card / Visa / electronic payment.
  ///
  /// **Disabled.** The payment cycle is incomplete.
  ///
  /// Two defects this comment previously described are now FIXED and are listed
  /// here so nobody re-fixes them:
  ///  - The .NET side no longer hardcodes `usd`. `OrdersController` derives the
  ///    amount and currency from `order.Currency` via `PaymentCurrency`, which
  ///    also handles JOD as a **three**-decimal currency (1 JOD = 1000 fils).
  ///  - The `"stripe"` vs `"card"` vocabulary mismatch is gone. `PaymentMethods`
  ///    normalises `stripe`/`card`/`cod`/`cash_on_delivery`, and an unrecognised
  ///    value is rejected rather than defaulted.
  ///
  /// What is STILL missing (see docs/release/RELEASE_GATES.md §4):
  ///  - `StripeService.presentPaymentSheet` posts to
  ///    `/orders/create-payment-intent`, which does not exist on the .NET API —
  ///    the intent is created inline by `POST /orders`. The contract must be
  ///    reconciled either way; it is an owner decision.
  ///  - The Stripe account's ability to present **JOD** is unverified.
  ///  - A total-rounding policy for Stripe's multiple-of-10-fils rule is undecided.
  ///  - No outbound refund/cancel endpoint exists.
  ///  - Money columns are still `double`, not `decimal`.
  ///
  /// Server-side backstop: `Stripe:SecretKey` is unset, so `OrdersController`
  /// rolls the order back and returns 503 rather than creating an intent. The
  /// gate exists so the user is told plainly instead of tapping a button that
  /// silently does nothing.
  static const bool electronicPaymentsEnabled = false;

  /// Cash on delivery — the only supported payment path today.
  ///
  /// Left enabled: its order cycle goes through `POST /orders`, which exists,
  /// is authorized, and is server-authoritative for pricing.
  static const bool cashOnDeliveryEnabled = true;

  /// Firestore-backed chat.
  ///
  /// **Disabled.** Firestore chat/messages/notifications are fail-closed
  /// (P0-SEC-001) because chat `participants` hold backend UUIDs that cannot be
  /// tied to `request.auth.uid`.
  ///
  /// Rules-side backstop: `firestore.rules` denies these paths outright, so a
  /// client that ignored this gate would still be rejected.
  ///
  /// Launch condition: .NET mints Firebase custom tokens carrying the backend
  /// identity (enabling real participant rules), or chat moves to .NET
  /// REST/SignalR. Owner decision pending.
  static const bool firebaseChatEnabled = false;

  /// Direct client uploads to Firebase Storage.
  ///
  /// **Disabled.** Ownership is unprovable inside Storage rules (P0-SEC-003).
  ///
  /// Rules-side backstop: `storage.rules` denies writes under `stores/`,
  /// `products/`, `reels/` and `chat/`.
  ///
  /// Note this gate costs nothing today: `FirebaseStorageService` has no
  /// callers, and real uploads already use the authenticated REST endpoint in
  /// `lib/core/api/upload_api.dart`.
  ///
  /// Launch condition: server-issued signed upload URLs, or keep REST uploads.
  static const bool directFirebaseUploadsEnabled = false;

  /// Whether Stripe's SDK may be initialized at all this run.
  ///
  /// Both conditions are required: the feature must be enabled *and* a real key
  /// must be configured. This is what keeps a release build from initializing
  /// the payment SDK with a placeholder.
  static bool get canInitializeStripe =>
      electronicPaymentsEnabled && hasValidStripeKey;

  /// Non-sensitive diagnostic snapshot for logs and the developer drawer.
  ///
  /// Reports only whether a key is *present and well-formed* — never the key
  /// itself, not even a prefix or length.
  static Map<String, Object> diagnostics() => <String, Object>{
        'release_mode': kReleaseMode,
        'electronic_payments_enabled': electronicPaymentsEnabled,
        'cash_on_delivery_enabled': cashOnDeliveryEnabled,
        'firebase_chat_enabled': firebaseChatEnabled,
        'direct_firebase_uploads_enabled': directFirebaseUploadsEnabled,
        'stripe_key_configured': hasValidStripeKey,
      };
}
