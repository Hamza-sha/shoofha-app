# Shoofha Deployment Guide

This document outlines the steps required to prepare the Shoofha app for production deployment to global standards.

## 1. Environment Variables and API Base URL
The application is configured to use `dart-define` for its API base URL. By default, it points to `http://10.0.2.2:8888` for local Android emulator testing.

To build the app for production, you MUST pass the production API base URL using the `--dart-define` flag during the build process:

```bash
# Android
flutter build apk --release --dart-define=API_BASE=https://api.shoofha.com

# iOS
flutter build ipa --release --dart-define=API_BASE=https://api.shoofha.com
```

Make sure to replace `https://api.shoofha.com` with your actual production backend URL.

## 2. Payment Gateway (Stripe) Production Keys
Currently, the application uses a mock checkout flow. When integrating actual payments with Stripe for production:
- Obtain your Live Publishable Key and Live Secret Key from the Stripe Dashboard.
- Ensure the backend is configured with the Live Secret Key.
- Initialize Stripe in the Flutter app using your Live Publishable Key. Do not use test keys (`pk_test_...`) in production builds.

## 3. Firebase Configuration
Before releasing to the App Store or Google Play:
- Ensure `google-services.json` (Android) and `GoogleService-Info.plist` (iOS) are configured with the production Firebase project.
- The Firestore and Storage security rules have been hardened to restrict writes to authenticated owners only. Ensure your production Firebase project has these updated rules deployed.
- Ensure Firebase Crashlytics is enabled to track production crashes.

## 4. App Signing and Release
- For Android: Ensure you have a valid keystore and have configured `build.gradle` for release signing.
- For iOS: Ensure you have an Apple Developer account, an App Store distribution certificate, and the correct provisioning profile set in Xcode.
