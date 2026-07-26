import 'package:flutter/foundation.dart';
import 'package:firebase_auth/firebase_auth.dart';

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
  // `test/security/no_anonymous_auth_test.dart` fails the build if you do.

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
