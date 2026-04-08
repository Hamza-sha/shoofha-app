import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:shoofha/features/auth/presentation/screens/splash_screen.dart';
import 'package:shoofha/features/auth/presentation/screens/welcome_screen.dart';
import 'package:shoofha/features/auth/presentation/screens/login_screen.dart';
import 'package:shoofha/features/auth/presentation/screens/signup_screen.dart';
import 'package:shoofha/features/auth/presentation/screens/otp_screen.dart';
import 'package:shoofha/features/auth/presentation/screens/choose_interests_screen.dart';

import 'package:shoofha/features/main_shell/presentation/main_shell.dart';

import 'package:shoofha/features/settings/presentation/screens/settings_screen.dart';
import 'package:shoofha/features/messaging/presentation/screens/notifications_screen.dart';

import 'package:shoofha/features/messages/presentation/screens/messages_inbox_screen.dart';
import 'package:shoofha/features/messages/presentation/screens/chat_screen.dart';

import 'package:shoofha/features/commerce/presentation/screens/checkout_screen.dart';
import 'package:shoofha/features/commerce/presentation/screens/order_success_screen.dart';
import 'package:shoofha/features/orders/presentation/orders_list_screen.dart';
import 'package:shoofha/features/commerce/presentation/screens/my_orders_screen.dart';

import 'package:shoofha/features/social/presentation/screens/favorites_screen.dart';
import 'package:shoofha/features/store/presentation/screens/screens/store_reels_viewer_screen.dart';

import 'package:shoofha/features/store/presentation/screens/store_profile_screen.dart';
import 'package:shoofha/features/store/presentation/screens/product_details_screen.dart';

import 'package:shoofha/features/auth/application/auth_notifier.dart';

final GlobalKey<NavigatorState> _rootNavigatorKey = GlobalKey<NavigatorState>(
  debugLabel: 'root',
);

final GoRouter appRouter = GoRouter(
  navigatorKey: _rootNavigatorKey,
  initialLocation: '/splash',
  refreshListenable: authNotifier,

  redirect: (context, state) {
    final isLoggedIn = authNotifier.isLoggedIn;
    final hasCompletedInterests = authNotifier.hasCompletedInterests;
    final location = state.matchedLocation;

    const publicRoutes = <String>{
      '/splash',
      '/welcome',
      '/login',
      '/signup',
      '/otp',
    };

    const authFlowRoutes = <String>{
      '/welcome',
      '/login',
      '/signup',
      '/otp',
      '/choose-interests',
    };

    // ❌ مش مسجل
    if (!isLoggedIn) {
      if (publicRoutes.contains(location)) return null;
      return '/welcome';
    }

    // ⏳ مسجل بس لسا ما اختار اهتمامات
    if (isLoggedIn && !hasCompletedInterests) {
      if (location == '/otp' || location == '/choose-interests') return null;
      return '/otp';
    }

    // ✅ خلص onboarding
    if (isLoggedIn &&
        hasCompletedInterests &&
        authFlowRoutes.contains(location)) {
      return '/app';
    }

    return null;
  },

  routes: [
    // ================= AUTH =================
    GoRoute(
      path: '/splash',
      name: 'splash',
      builder: (_, __) => const SplashScreen(),
    ),
    GoRoute(
      path: '/welcome',
      name: 'welcome',
      builder: (_, __) => const WelcomeScreen(),
    ),
    GoRoute(
      path: '/login',
      name: 'login',
      builder: (_, __) => const LoginScreen(),
    ),
    GoRoute(
      path: '/signup',
      name: 'signup',
      builder: (_, __) => const SignupScreen(),
    ),
    GoRoute(path: '/otp', name: 'otp', builder: (_, __) => const OtpScreen()),
    GoRoute(
      path: '/choose-interests',
      name: 'choose-interests',
      builder: (_, __) => const ChooseInterestsScreen(),
    ),

    // ================= MAIN =================
    GoRoute(path: '/app', name: 'app', builder: (_, __) => const MainShell()),

    // ================= SETTINGS / SOCIAL =================
    GoRoute(
      path: '/settings',
      name: 'settings',
      builder: (_, __) => const SettingsScreen(),
    ),
    GoRoute(
      path: '/favorites',
      name: 'favorites',
      builder: (_, __) => const FavoritesScreen(),
    ),
    GoRoute(
      path: '/notifications',
      name: 'notifications',
      builder: (_, __) => const NotificationsScreen(),
    ),

    // ================= MESSAGES =================
    GoRoute(
      path: '/messages',
      name: 'messages',
      builder: (_, __) => const MessagesInboxScreen(),
    ),
    GoRoute(
      path: '/chat/:id',
      name: 'chat',
      builder: (context, state) {
        final id = state.pathParameters['id'] ?? 'unknown';
        return ChatScreen(conversationId: id);
      },
    ),

    // ================= STORE =================
    GoRoute(
      path: '/store/:id',
      name: 'store',
      builder: (context, state) {
        final id = state.pathParameters['id'] ?? 'unknown';
        return StoreProfileScreen(storeId: id);
      },
    ),

    // ✅ Store Reels Viewer
    GoRoute(
      path: '/store/:id/reels',
      name: 'store-reels',
      builder: (context, state) {
        final storeId = state.pathParameters['id'] ?? 'unknown';
        final indexStr = state.uri.queryParameters['i'];
        final initialIndex = int.tryParse(indexStr ?? '') ?? 0;

        return StoreReelsViewerScreen(
          storeId: storeId,
          initialIndex: initialIndex,
        );
      },
    ),

    // ================= PRODUCT =================
    GoRoute(
      path: '/product/:id',
      name: 'product',
      builder: (context, state) {
        final id = state.pathParameters['id'] ?? 'unknown';
        return ProductDetailsScreen(productId: id);
      },
    ),

    // ================= ORDERS =================
    GoRoute(
      path: '/orders',
      name: 'orders',
      builder: (_, __) => const OrdersListScreen(),
    ),
    GoRoute(
      path: '/orders-legacy',
      name: 'orders-legacy',
      builder: (_, __) => const OrdersScreen(),
    ),
    GoRoute(
      path: '/checkout',
      name: 'checkout',
      builder: (_, __) => const CheckoutScreen(),
    ),
    GoRoute(
      path: '/order-success',
      name: 'order-success',
      builder: (context, state) {
        final extra = state.extra;
        final args = extra is OrderSuccessArgs
            ? extra
            : const OrderSuccessArgs(orderId: 'SH-UNKNOWN', total: 0);

        return OrderSuccessScreen(args: args);
      },
    ),
  ],
);
