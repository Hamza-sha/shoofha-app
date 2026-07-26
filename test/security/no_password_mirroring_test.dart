// Regression guard for P1-AUTH-MIRROR.
//
// The app used to mirror backend passwords into Firebase Auth:
// `FirebaseAuthService.mirrorEmailSignup()` and `mirrorEmailLogin()` took the
// user's RAW PASSWORD — the same one just sent to the .NET API — and replayed it
// into Firebase via createUserWithEmailAndPassword / signInWithEmailAndPassword.
//
// That produced two independent password stores for one account. Both mirror
// calls swallowed every failure, so the stores could silently diverge; a backend
// password change never propagated, leaving Firebase holding a credential the
// user believed they had rotated; and the signup path logged a UID.
//
// The mirror existed only so the Firebase console would display an email instead
// of "Anonymous" — a cosmetic, not a feature. It is gone. This test is a static
// assertion over the Flutter source tree so it cannot return via a merge or an
// autocomplete suggestion. It needs no Firebase runtime.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Strips `//` line comments so that documentation *describing* the removed
/// pattern (such as the long NOTE in firebase_auth_service.dart) does not trip
/// the assertion — only real code does.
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
  group('P1-AUTH-MIRROR — the backend is the only password store', () {
    late final List<File> dartSources;

    setUpAll(() {
      final libDir = Directory('lib');
      expect(
        libDir.existsSync(),
        isTrue,
        reason: 'Run this test from the Flutter project root.',
      );
      dartSources = libDir
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'))
          .toList();
      expect(dartSources, isNotEmpty);
    });

    test('no password is ever sent to Firebase Auth', () {
      // These are the only two Firebase APIs that accept a raw password. If
      // neither appears in lib/, no code path can create a second password store.
      const forbidden = <String>[
        'createUserWithEmailAndPassword',
        'signInWithEmailAndPassword',
      ];

      final offenders = <String>[];

      for (final file in dartSources) {
        final code = _stripLineComments(file.readAsStringSync());
        for (final api in forbidden) {
          if (code.contains(api)) {
            offenders.add('${file.path} → $api');
          }
        }
      }

      expect(
        offenders,
        isEmpty,
        reason: 'Password mirroring reintroduced in:\n${offenders.join('\n')}\n'
            'This recreates a second, independently-drifting password store. '
            'The .NET API is the sole credential authority. If a Firebase '
            'identity is genuinely required, mint a custom token server-side — '
            'never copy the user password into another provider.',
      );
    });

    test('the mirror helpers no longer exist', () {
      final service =
          File('lib/core/services/firebase_auth_service.dart').readAsStringSync();
      final code = _stripLineComments(service);

      expect(code.contains('mirrorEmailSignup'), isFalse,
          reason: 'mirrorEmailSignup has been reintroduced.');
      expect(code.contains('mirrorEmailLogin'), isFalse,
          reason: 'mirrorEmailLogin has been reintroduced.');
    });

    test('nothing calls the mirror helpers', () {
      final offenders = <String>[];

      for (final file in dartSources) {
        final code = _stripLineComments(file.readAsStringSync());
        if (code.contains('mirrorEmailSignup') || code.contains('mirrorEmailLogin')) {
          offenders.add(file.path);
        }
      }

      expect(offenders, isEmpty,
          reason: 'Mirror call site(s) reintroduced in: ${offenders.join(', ')}');
    });

    test('no UID is written to a log', () {
      // The removed signup path did `debugPrint('...${cred.user?.uid}')`.
      // Logging a UID is forbidden, so assert no log call interpolates one.
      final offenders = <String>[];
      final logWithUid = RegExp(
        r'''(debugPrint|print)\s*\([^;]*\.uid''',
        multiLine: true,
      );

      for (final file in dartSources) {
        final code = _stripLineComments(file.readAsStringSync());
        if (logWithUid.hasMatch(code)) {
          offenders.add(file.path);
        }
      }

      expect(
        offenders,
        isEmpty,
        reason: 'A UID is being logged in: ${offenders.join(', ')}. '
            'UIDs must never reach a log sink.',
      );
    });

    test('the auth flows still exist and were not deleted wholesale', () {
      // Guards against "fixing" this by removing authentication entirely: the
      // real backend login/signup paths must remain.
      final notifier = File('lib/features/auth/application/auth_notifier.dart')
          .readAsStringSync();

      expect(notifier.contains('AuthApi.login'), isTrue,
          reason: 'Backend login call is missing from signIn().');
      expect(notifier.contains('AuthApi.signup'), isTrue,
          reason: 'Backend signup call is missing from signUp().');
    });

    test('federated and phone sign-in are preserved', () {
      final service =
          File('lib/core/services/firebase_auth_service.dart').readAsStringSync();

      // Phone auth is a legitimate federated Firebase identity that never
      // handles a password — it must survive the mirror removal.
      expect(service.contains('verifyPhoneNumber'), isTrue,
          reason: 'Firebase phone auth was removed along with the mirror.');
      expect(service.contains('signInWithCredential'), isTrue,
          reason: 'Credential-based (federated) sign-in was removed.');
    });
  });
}
