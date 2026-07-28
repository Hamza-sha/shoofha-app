import 'package:flutter/foundation.dart';
import 'package:firebase_auth/firebase_auth.dart';

/// The minimal slice of Firebase Auth that legacy-session cleanup needs.
///
/// Exists so [FirebaseAuthService.clearLegacyAnonymousSession] can be tested
/// without a real Firebase project: `FirebaseAuth.instance` is a static
/// singleton that throws unless an app has been initialized.
abstract class AuthSessionGateway {
  /// `null` when there is no current user; otherwise whether that user is
  /// anonymous.
  bool? get currentUserIsAnonymous;

  Future<void> signOut();
}

/// Production implementation backed by the real [FirebaseAuth] singleton.
class FirebaseAuthSessionGateway implements AuthSessionGateway {
  final FirebaseAuth _auth;
  const FirebaseAuthSessionGateway(this._auth);

  @override
  bool? get currentUserIsAnonymous => _auth.currentUser?.isAnonymous;

  @override
  Future<void> signOut() => _auth.signOut();
}

/// Outcome of [FirebaseAuthService.clearLegacyAnonymousSession].
///
/// An explicit result rather than `void`/`bool` so a failure can never be
/// mistaken for a successful cleanup.
enum LegacyAnonymousCleanupResult {
  /// No Firebase user was signed in — nothing to do.
  noSession,

  /// A leftover anonymous session was found and signed out.
  signedOutAnonymous,

  /// A real (non-anonymous) user is signed in and was deliberately left alone.
  keptAuthenticated,

  /// Cleanup could not complete. Not a success.
  failed,
}

class FirebaseAuthService {
  static final FirebaseAuth _auth = FirebaseAuth.instance;

  /// Keeps the verification ID for the current OTP session
  static String? _verificationId;

  // NOTE(P0-SEC-002): `ensureSignedIn()` — which performed an anonymous
  // Firebase sign-in at startup — was removed deliberately. It existed only to
  // satisfy `request.auth != null` in the previously wide-open Firestore and
  // Storage rules, which made every install a valid identity and turned those
  // rules into public read/write. The rules are now fail-closed, so no ambient
  // Firebase session is needed or wanted. Do not reintroduce anonymous sign-in;
  // `test/security/no_anonymous_auth_test.dart` fails when the Flutter test
  // suite is run if you do.

  /// Signs out a leftover anonymous session created by an older build.
  ///
  /// Removing `signInAnonymously()` stops NEW anonymous sessions, but Firebase
  /// Auth persists the session token on device — a user upgrading from a build
  /// that had anonymous sign-in would still carry a valid anonymous identity
  /// indefinitely. This clears it once, on startup.
  ///
  /// Strictly scoped:
  ///   * signs out ONLY when the current user is anonymous;
  ///   * never signs out a real (phone / email / Google) user;
  ///   * never creates a session;
  ///   * never logs a UID or token.
  ///
  /// Never throws and never blocks startup: a cleanup failure must not stop
  /// the app from opening public screens. Failure is reported as
  /// [LegacyAnonymousCleanupResult.failed], never as a success.
  ///
  /// [gateway] is for tests only; production passes nothing and the real
  /// [FirebaseAuth] singleton is used. It is resolved lazily so that merely
  /// calling this in a test never touches `FirebaseAuth.instance`.
  static Future<LegacyAnonymousCleanupResult> clearLegacyAnonymousSession({
    AuthSessionGateway? gateway,
  }) async {
    try {
      final g = gateway ?? FirebaseAuthSessionGateway(_auth);
      final isAnonymous = g.currentUserIsAnonymous;

      if (isAnonymous == null) {
        return LegacyAnonymousCleanupResult.noSession;
      }
      if (!isAnonymous) {
        return LegacyAnonymousCleanupResult.keptAuthenticated;
      }

      await g.signOut();
      // No UID, no token — just the fact that a cleanup happened.
      debugPrint('[auth] cleared a legacy anonymous Firebase session');
      return LegacyAnonymousCleanupResult.signedOutAnonymous;
    } catch (e) {
      // Technical, non-sensitive. Deliberately does not include the user
      // object or any identifier.
      debugPrint('[auth] legacy anonymous session cleanup failed: $e');
      return LegacyAnonymousCleanupResult.failed;
    }
  }

  /// Requests Firebase to send an OTP via SMS
  static Future<void> sendPhoneOtp({
    required String phone,
    required void Function() onCodeSent,
    required void Function(String error) onError,
  }) async {
    try {
      await _auth.verifyPhoneNumber(
        phoneNumber: phone.startsWith('+') ? phone : '+962$phone', // Adjust country code as needed
        verificationCompleted: (PhoneAuthCredential credential) async {
          // Auto-resolution (Android only)
          await _auth.signInWithCredential(credential);
          // Normally we'd notify the UI that auth is complete
        },
        verificationFailed: (FirebaseAuthException e) {
          debugPrint('Firebase phone auth failed: ${e.message}');
          onError(e.message ?? 'فشل إرسال كود التحقق. تأكد من الرقم ورمز الدولة.');
        },
        codeSent: (String verificationId, int? resendToken) {
          _verificationId = verificationId;
          onCodeSent();
        },
        codeAutoRetrievalTimeout: (String verificationId) {
          _verificationId = verificationId;
        },
      );
    } catch (e) {
      onError(e.toString());
    }
  }

  /// Verifies the OTP entered by the user
  static Future<UserCredential> verifyPhoneOtp(String otpCode) async {
    if (_verificationId == null) {
      throw Exception('لم يتم إرسال كود التحقق مسبقاً');
    }

    final credential = PhoneAuthProvider.credential(
      verificationId: _verificationId!,
      smsCode: otpCode,
    );

    return await _auth.signInWithCredential(credential);
  }

  // ══════════════════════════════════════════════════════════════════
  //  NOTE(P1-AUTH-MIRROR): password mirroring was REMOVED deliberately.
  //
  //  `mirrorEmailSignup()` and `mirrorEmailLogin()` used to take the user's
  //  RAW PASSWORD — the same one just sent to the backend — and replay it
  //  into Firebase Auth via createUserWithEmailAndPassword /
  //  signInWithEmailAndPassword. That gave the product two independent
  //  password stores for one account, with all the usual consequences:
  //
  //    * the same secret was transmitted to and stored by two providers;
  //    * both mirror calls swallowed every failure (`catch { debugPrint }`),
  //      so the two stores could silently diverge and nothing would notice;
  //    * a backend password change did not propagate, leaving Firebase
  //      holding an old password indefinitely — a credential the user
  //      believed they had rotated;
  //    * the signup path logged `cred.user?.uid`, putting a UID in a log;
  //    * fire-and-forget invocation meant the network call outlived the
  //      screen with no way to surface or retry a failure.
  //
  //  WHY REMOVAL IS SUFFICIENT, rather than replacing it with custom tokens:
  //  the mirror existed only so users would "show up with their real email in
  //  the Firebase console instead of Anonymous" — a console cosmetic, stated
  //  as such in the original comment. Nothing functional needed it. Verified
  //  feature by feature:
  //
  //    Firestore chat        contained (rules deny; firebaseChatEnabled=false)
  //    Storage writes        denied by storage.rules; reads are public
  //    FCM / push            needs an FCM token, not a Firebase Auth session
  //    Analytics/Crashlytics no Firebase Auth requirement
  //    App Check             attests the app, unrelated to user identity
  //    Phone OTP            already a real federated Firebase identity
  //    Google sign-in       already federated
  //
  //  So there is no feature to preserve and nothing to re-establish. If a
  //  future feature genuinely needs a Firebase identity carrying the backend
  //  account, the correct mechanism is a .NET-minted CUSTOM TOKEN whose uid IS
  //  the backend UUID (see docs/architecture/CHAT_IDENTITY_ADR.md) — never a
  //  copy of the user's password.
  //
  //  Guard: test/security/no_password_mirroring_test.dart fails if
  //  createUserWithEmailAndPassword or signInWithEmailAndPassword reappears
  //  anywhere in lib/.
  //
  //  Firebase users created by the OLD mirror still exist. Deleting them is an
  //  owner decision and is NOT performed here — see
  //  docs/architecture/AUTH_IDENTITY_TARGET_STATE.md.
  // ══════════════════════════════════════════════════════════════════
}
