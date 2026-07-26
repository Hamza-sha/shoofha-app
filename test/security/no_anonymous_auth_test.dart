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
      expect(
        main.contains('FirebaseAuthService'),
        isFalse,
        reason: 'main.dart should not touch FirebaseAuthService at startup; '
            'Firebase identity is established only by an explicit user login.',
      );
    });
  });
}
