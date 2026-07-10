package com.example.shoofha

// flutter_stripe requires the host Activity to be a FragmentActivity (not a
// plain FlutterActivity) so its bottom-sheet payment UIs can attach. Switching
// to FlutterFragmentActivity is the canonical fix documented in:
// https://github.com/flutter-stripe/flutter_stripe#android
import io.flutter.embedding.android.FlutterFragmentActivity

class MainActivity : FlutterFragmentActivity()
