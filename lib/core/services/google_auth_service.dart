import 'package:flutter/foundation.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';

class GoogleAuthService {
  static final _auth = FirebaseAuth.instance;
  static final GoogleSignIn _googleSignIn = GoogleSignIn.instance;

  /// Initializes the GoogleSignIn instance. (Kept for compatibility with main.dart)
  static Future<void> initialize() async {
    try {
      await _googleSignIn.initialize();
    } catch (e) {
      debugPrint('Google Sign In Initialization Error: $e');
    }
  }

  /// Starts the Google Sign In flow and returns Firebase UserCredential.
  static Future<UserCredential?> signInWithGoogle() async {
    try {
      if (kIsWeb) {
        // Web: Firebase popup flow
        final provider = GoogleAuthProvider();
        provider.addScope('email');
        provider.addScope('profile');
        return await _auth.signInWithPopup(provider);
      }

      // Mobile (Android / iOS): use standard authenticate()
      final GoogleSignInAccount googleUser = await _googleSignIn.authenticate(
        scopeHint: ['email'],
      );

      final googleAuth = googleUser.authentication;
      final idToken = googleAuth.idToken;

      // Get accessToken via authorization client
      String? accessToken;
      try {
        final authz = await googleUser.authorizationClient.authorizeScopes(['email']);
        accessToken = authz.accessToken;
      } catch (e) {
        debugPrint('Google access token authorization error: $e');
      }

      if (idToken == null && accessToken == null) {
        throw Exception('لم يتم الحصول على رموز التحقق من جوجل');
      }

      // Create Firebase credential
      final OAuthCredential credential = GoogleAuthProvider.credential(
        accessToken: accessToken,
        idToken: idToken,
      );

      return await _auth.signInWithCredential(credential);
    } catch (e) {
      debugPrint('Google Sign In Error: $e');
      rethrow;
    }
  }

  /// Signs out from Google and Firebase
  static Future<void> signOut() async {
    try {
      await _googleSignIn.signOut();
      await _auth.signOut();
    } catch (_) {}
  }
}
