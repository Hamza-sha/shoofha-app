// lib/main.dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'package:shoofha/app/router/app_router.dart';
import 'package:shoofha/app/theme/app_theme.dart';
import 'package:shoofha/core/api/api_client.dart';
import 'package:shoofha/core/localization/app_localizations.dart';
import 'package:shoofha/features/settings/application/settings_controller.dart';

// ✅ جديد: استرجاع حالة تسجيل الدخول والاهتمامات قبل تشغيل التطبيق
import 'package:shoofha/features/auth/application/auth_notifier.dart';

import 'package:shoofha/core/widgets/shoofha_error_widget.dart';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:shoofha/core/services/push_notif_service.dart';
import 'package:shoofha/core/services/stripe_service.dart';
import 'package:shoofha/core/services/crashlytics_service.dart';
import 'package:shoofha/core/services/analytics_service.dart';
import 'package:shoofha/core/services/remote_config_service.dart';
import 'package:shoofha/core/services/app_check_service.dart';
import 'package:shoofha/core/services/google_auth_service.dart';
import 'package:shoofha/core/services/firebase_auth_service.dart';
import 'package:shoofha/firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

    // P0-SEC-002 follow-up: sign out any anonymous session left behind by an
    // older build. Removing signInAnonymously() stops new ones, but Firebase
    // persists the token on device, so an upgrading user would otherwise keep
    // a valid anonymous identity indefinitely.
    //
    // Runs BEFORE the services below, since they may read Firebase identity.
    // Awaited separately rather than inside the Future.wait for that ordering.
    // It never throws and never blocks startup.
    await FirebaseAuthService.clearLegacyAnonymousSession();

    // Attach App Check tokens to outgoing API calls. Until this existed the
    // App Check SDK was initialized but its token was never fetched or sent, so
    // it gave the backend no protection whatsoever. Wired as a callback to keep
    // ApiClient free of any Firebase dependency.
    ApiClient.appCheckTokenProvider = AppCheckService.getToken;

    // Initialize Firebase services in parallel where possible
    await Future.wait([
      CrashlyticsService.initialize(),
      AppCheckService.initialize(),
      RemoteConfigService.initialize(),
      // P0-PAY-CONTAINMENT: no key literal here. StripeService.init() reads
      // the key from --dart-define and refuses to initialize without a valid
      // one, so a release build can never come up on a placeholder.
      StripeService.init(),
      GoogleAuthService.initialize(),   // ✅ Required for google_sign_in v7
      // NOTE(P0-SEC-002): no anonymous Firebase sign-in here. It previously
      // ran on every launch purely to satisfy `request.auth != null` in the
      // wide-open Firestore/Storage rules. Those rules are now fail-closed,
      // and an ambient anonymous identity is a liability, not a requirement.
    ]);

  } catch (e) {
    debugPrint('Firebase init error: $e');
  }

  // Unified Error Handling for Flutter errors
  ErrorWidget.builder = (FlutterErrorDetails details) {
    return ShoofhaErrorWidget(errorDetails: details);
  };

  // Hook the API client's 401 detector so a stale token (e.g. after a dev
  // DB reset or a SECRET_KEY rotation) triggers an automatic logout +
  // redirect to /welcome instead of leaving the user staring at endless
  // "توكن غير صالح" errors. The callback is set BEFORE restore() because
  // refreshFromBackend fires inside restore and might immediately 401.
  ApiClient.onUnauthorized = () async {
    if (authNotifier.user == null) return; // already logged out
    debugPrint('[auth] global 401 → forcing logout');
    await authNotifier.logOut();
  };

  // ✅ مهم: restore لحالة Auth قبل ما يشتغل router redirects
  await authNotifier.restore();

  // Sync Crashlytics & Analytics user context after auth restore
  if (authNotifier.isLoggedIn && authNotifier.user != null) {
    final user = authNotifier.user!;
    CrashlyticsService.setUserId(user.id);
    CrashlyticsService.setUserRole(user.role);
    AnalyticsService.setUserId(user.id);
    AnalyticsService.setUserRole(user.role);
  }

  // Initialize push notifications after auth is ready
  try {
    PushNotifService.navigatorKey = rootNavigatorKey;
    await PushNotifService.initialize();
  } catch (e) {
    debugPrint('Push notification init error: $e');
  }

  runApp(const ProviderScope(child: ShoofhaApp()));
}

class ShoofhaApp extends ConsumerWidget {
  const ShoofhaApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settingsAsync = ref.watch(settingsControllerProvider);

    return settingsAsync.when(
      loading: () {
        // مرحلة تحميل الإعدادات من SharedPreferences
        return MaterialApp(
          debugShowCheckedModeBanner: false,
          title: 'Shoofha',
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: ThemeMode.system,
          locale: const Locale('ar'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizationsDelegate(),
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: const _InitialLoadingScreen(),
        );
      },
      error: (error, stack) {
        // لو صار خطأ بتحميل الإعدادات
        return MaterialApp(
          debugShowCheckedModeBanner: false,
          title: 'Shoofha',
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: ThemeMode.system,
          locale: const Locale('ar'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizationsDelegate(),
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: _SettingsErrorScreen(error: error),
        );
      },
      data: (settings) {
        // الحالة الطبيعية بعد تحميل الإعدادات
        return MaterialApp.router(
          debugShowCheckedModeBanner: false,
          title: 'Shoofha',
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: settings.themeMode,
          locale: settings.locale,
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizationsDelegate(),
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          routerConfig: appRouter,
        );
      },
    );
  }
}

// شاشة بسيطة لمرحلة تحميل الإعدادات
class _InitialLoadingScreen extends StatelessWidget {
  const _InitialLoadingScreen();

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);

    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 16),
            Text(t.tr('loading_settings'), textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}

// شاشة بسيطة في حال فشل تحميل الإعدادات
class _SettingsErrorScreen extends StatelessWidget {
  final Object error;

  const _SettingsErrorScreen({required this.error});

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);

    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                t.tr('general_error'),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 12),
              Text(
                error.toString(),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
