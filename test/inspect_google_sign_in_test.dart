import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in/google_sign_in.dart';

void main() {
  test('inspect', () {
    final GoogleSignIn googleSignIn = GoogleSignIn.instance;
    expect(googleSignIn, isNotNull);
  });
}
