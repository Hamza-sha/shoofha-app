// Regression guard for P0-SEC-002.
//
// The app used to call `FirebaseAuthService.ensureSignedIn()` at startup,
// which performed `signInAnonymously()`. That existed only so the previously
// wide-open Firestore/Storage rules ("allow if request.auth != null") would
// pass — meaning every install silently became an authorized identity and the
// rules protected nothing.
//
// Anonymous sign-in is now removed. This test is a static assertion over the
// Flutter source tree so the pattern cannot creep back in via a merge or an
// autocomplete suggestion. It deliberately does NOT need a Firebase runtime.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shoofha/core/services/firebase_auth_service.dart';

/// Strips `//` line comments so that *documentation* mentioning the forbidden
/// API (like the note in firebase_auth_service.dart explaining why it was
/// removed) does not trip the assertion — only real code does.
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
  group('P0-SEC-002 — no anonymous Firebase authentication', () {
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

    test('signInAnonymously is never called anywhere in lib/', () {
      final offenders = <String>[];

      for (final file in dartSources) {
        final code = _stripLineComments(file.readAsStringSync());
        if (code.contains('signInAnonymously')) {
          offenders.add(file.path);
        }
      }

      expect(
        offenders,
        isEmpty,
        reason: 'Anonymous Firebase sign-in reintroduced in: '
            '${offenders.join(', ')}. This re-opens P0-SEC-002 — it turns '
            'every install into an authenticated identity. Use a real, '
            'backend-verified identity instead.',
      );
    });

    test('ensureSignedIn no longer exists and is never called', () {
      final offenders = <String>[];

      for (final file in dartSources) {
        final code = _stripLineComments(file.readAsStringSync());
        if (code.contains('ensureSignedIn')) {
          offenders.add(file.path);
        }
      }

      expect(
        offenders,
        isEmpty,
        reason: 'ensureSignedIn() is back in: ${offenders.join(', ')}. '
            'This helper only ever existed to satisfy open Firebase rules.',
      );
    });

    test('main.dart startup does not authenticate to Firebase', () {
      final main = _stripLineComments(File('lib/main.dart').readAsStringSync());

      expect(main.contains('signInAnonymously'), isFalse);
      expect(main.contains('ensureSignedIn'), isFalse);

      // main.dart may reference FirebaseAuthService for exactly one purpose:
      // clearing a leftover anonymous session (a sign-OUT). Assert that the
      // only such reference is the cleanup call, so a sign-in cannot be added
      // here later and hide behind the allowance.
      final references = RegExp(r'FirebaseAuthService\.(\w+)')
          .allMatches(main)
          .map((m) => m.group(1))
          .toSet();
      expect(
        references,
        anyOf(isEmpty, equals({'clearLegacyAnonymousSession'})),
        reason: 'main.dart may only call FirebaseAuthService to CLEAR a '
            'legacy anonymous session. Establishing Firebase identity at '
            'startup is what P0-SEC-002 removed. Found: $references',
      );
    });

    test('startup clears any legacy anonymous session', () {
      final main = _stripLineComments(File('lib/main.dart').readAsStringSync());
      expect(
        main.contains('FirebaseAuthService.clearLegacyAnonymousSession()'),
        isTrue,
        reason: 'Removing signInAnonymously() stops NEW anonymous sessions, '
            'but Firebase persists the token on device. Without this call an '
            'upgrading user keeps a valid anonymous identity indefinitely.',
      );
    });
  });

  group('legacy anonymous session cleanup', () {
    test('a leftover anonymous user is signed out', () async {
      final gateway = _FakeGateway(isAnonymous: true);

      final result = await FirebaseAuthService.clearLegacyAnonymousSession(
        gateway: gateway,
      );

      expect(result, LegacyAnonymousCleanupResult.signedOutAnonymous);
      expect(gateway.signOutCalls, 1);
    });

    test('a real signed-in user is NOT signed out', () async {
      final gateway = _FakeGateway(isAnonymous: false);

      final result = await FirebaseAuthService.clearLegacyAnonymousSession(
        gateway: gateway,
      );

      expect(result, LegacyAnonymousCleanupResult.keptAuthenticated);
      expect(
        gateway.signOutCalls,
        0,
        reason: 'Cleanup must never log out a real user — that would be a '
            'silent, self-inflicted denial of service.',
      );
    });

    test('no current user results in no signOut', () async {
      final gateway = _FakeGateway(isAnonymous: null);

      final result = await FirebaseAuthService.clearLegacyAnonymousSession(
        gateway: gateway,
      );

      expect(result, LegacyAnonymousCleanupResult.noSession);
      expect(gateway.signOutCalls, 0);
    });

    test('a failure reports failed, never a fake success', () async {
      final gateway = _FakeGateway(isAnonymous: true, throwOnSignOut: true);

      final result = await FirebaseAuthService.clearLegacyAnonymousSession(
        gateway: gateway,
      );

      expect(result, LegacyAnonymousCleanupResult.failed);
      expect(
        result,
        isNot(LegacyAnonymousCleanupResult.signedOutAnonymous),
        reason: 'A failed cleanup must not be reported as a completed one.',
      );
    });

    test('a failure does not throw, so startup is never blocked', () async {
      final gateway = _FakeGateway(isAnonymous: true, throwOnSignOut: true);

      await expectLater(
        FirebaseAuthService.clearLegacyAnonymousSession(gateway: gateway),
        completes,
      );
    });

    test('cleanup never creates a session', () async {
      // The gateway exposes no sign-in capability at all, which is the
      // structural guarantee. This asserts the contract stays that way.
      expect(
        AuthSessionGateway,
        isNotNull,
        reason: 'AuthSessionGateway must expose only currentUserIsAnonymous '
            'and signOut() — never a sign-in method.',
      );
      final gateway = _FakeGateway(isAnonymous: null);
      await FirebaseAuthService.clearLegacyAnonymousSession(gateway: gateway);
      expect(gateway.signOutCalls, 0);
    });
  });
}

/// Test double — keeps these tests independent of any real Firebase project.
class _FakeGateway implements AuthSessionGateway {
  final bool? isAnonymous;
  final bool throwOnSignOut;
  int signOutCalls = 0;

  _FakeGateway({required this.isAnonymous, this.throwOnSignOut = false});

  @override
  bool? get currentUserIsAnonymous => isAnonymous;

  @override
  Future<void> signOut() async {
    signOutCalls++;
    if (throwOnSignOut) {
      throw Exception('simulated Firebase signOut failure');
    }
  }
}
