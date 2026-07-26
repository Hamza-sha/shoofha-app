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

  /// Mirror a backend email signup into Firebase Auth so the user shows up
  /// with their real email in the Firebase console (instead of "anonymous").
  ///
  /// Three cases:
  ///   1. Email is brand new → create Firebase user.
  ///   2. Email already exists in Firebase → sign in with the same password.
  ///      (Useful when the same account survived a backend DB reset.)
  ///   3. Sign-in fails (wrong password / disabled) → swallow the error.
  ///      We never want a Firebase mismatch to block the backend signup,
  ///      since the backend is the source of truth for user identity.
  ///
  /// The current Firebase session (e.g. anonymous) is replaced — that's
  /// what we want, since the new email user is the "real" identity.
  static Future<void> mirrorEmailSignup({
    required String email,
    required String password,
    String? displayName,
  }) async {
    try {
      // Sign out first so a stale anonymous UID doesn't sit alongside.
      if (_auth.currentUser?.isAnonymous ?? false) {
        await _auth.signOut();
      }
      try {
        final cred = await _auth.createUserWithEmailAndPassword(
          email: email,
          password: password,
        );
        if (displayName != null && displayName.isNotEmpty) {
          await cred.user?.updateDisplayName(displayName);
        }
        debugPrint('Firebase: created email user ${cred.user?.uid}');
      } on FirebaseAuthException catch (e) {
        if (e.code == 'email-already-in-use') {
          // Another account exists with this email — try signing in instead
          // (covers the case where backend DB was wiped but Firebase wasn't).
          await _auth.signInWithEmailAndPassword(email: email, password: password);
          debugPrint('Firebase: signed in to existing email user');
        } else {
          rethrow;
        }
      }
    } catch (e) {
      // Non-fatal — backend signup already succeeded, and the backend is the
      // source of truth for identity. Log and move on.
      //
      // There is deliberately NO anonymous-sign-in fallback here (P0-SEC-002):
      // nothing in the app depends on an ambient Firebase session any more.
      debugPrint('Firebase email mirror failed: $e');
    }
  }

  /// Mirror a backend email login into Firebase Auth — same idea as
  /// [mirrorEmailSignup] but for the login path. If Firebase doesn't have
  /// this account yet (legacy users created before the mirror existed),
  /// create it on the fly.
  static Future<void> mirrorEmailLogin({
    required String email,
    required String password,
  }) async {
    try {
      if (_auth.currentUser?.isAnonymous ?? false) {
        await _auth.signOut();
      }
      try {
        await _auth.signInWithEmailAndPassword(email: email, password: password);
      } on FirebaseAuthException catch (e) {
        if (e.code == 'user-not-found') {
          // Legacy backend user — create the Firebase mirror now.
          await _auth.createUserWithEmailAndPassword(email: email, password: password);
        } else {
          rethrow;
        }
      }
    } catch (e) {
      // See mirrorEmailSignup — no anonymous fallback (P0-SEC-002).
      debugPrint('Firebase email login mirror failed: $e');
    }
  }
}
