import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:shoofha/core/services/analytics_service.dart';
import 'package:shoofha/core/theme/app_colors.dart';

import 'package:shoofha/features/auth/presentation/screens/splash_screen.dart';
import 'package:shoofha/features/auth/presentation/screens/welcome_screen.dart';
import 'package:shoofha/features/auth/presentation/screens/login_screen.dart';
import 'package:shoofha/features/auth/presentation/screens/signup_screen.dart';
import 'package:shoofha/features/auth/presentation/screens/otp_screen.dart';
import 'package:shoofha/features/auth/presentation/screens/choose_interests_screen.dart';
import 'package:shoofha/features/auth/presentation/screens/forgot_password_screen.dart';
import 'package:shoofha/features/auth/presentation/screens/reset_password_screen.dart';

import 'package:shoofha/features/main_shell/presentation/main_shell.dart';

import 'package:shoofha/features/settings/presentation/screens/settings_screen.dart';
import 'package:shoofha/features/settings/presentation/screens/notifications_settings_screen.dart';
import 'package:shoofha/features/settings/presentation/screens/terms_privacy_screen.dart';
import 'package:shoofha/features/messages/presentation/screens/notifications_screen.dart';
import 'package:shoofha/features/merchant/presentation/screens/store_profile_edit_screen.dart';

import 'package:shoofha/features/messages/presentation/screens/messages_inbox_screen.dart';
import 'package:shoofha/features/messages/presentation/screens/chat_screen.dart';

import 'package:shoofha/features/commerce/presentation/screens/checkout_screen.dart';
import 'package:shoofha/features/commerce/presentation/screens/order_success_screen.dart';
import 'package:shoofha/features/orders/presentation/orders_list_screen.dart';
import 'package:shoofha/features/orders/presentation/order_tracking_screen.dart';
import 'package:shoofha/features/commerce/presentation/screens/my_orders_screen.dart';

import 'package:shoofha/features/social/presentation/screens/favorites_screen.dart';
import 'package:shoofha/features/store/presentation/screens/store_reels_viewer_screen.dart';


import 'package:shoofha/features/store/presentation/screens/store_profile_screen.dart';
import 'package:shoofha/features/store/presentation/screens/product_details_screen.dart';
import 'package:shoofha/features/explore/presentation/screens/category_detail_screen.dart';
import 'package:shoofha/features/explore/presentation/screens/style_swipe_screen.dart';
import 'package:shoofha/features/explore/presentation/screens/radar_map_screen.dart';
import 'package:shoofha/features/explore/presentation/screens/ai_fitting_screen.dart';
import 'package:shoofha/features/explore/presentation/screens/ai_mystery_box_screen.dart';
import 'package:shoofha/features/explore/presentation/screens/ai_style_voice_advisor_screen.dart';

import 'package:shoofha/features/merchant/presentation/screens/add_product_screen.dart';
import 'package:shoofha/features/merchant/presentation/screens/add_reel_screen.dart';
import 'package:shoofha/features/merchant/presentation/screens/merchant_orders_screen.dart';
import 'package:shoofha/features/merchant/presentation/screens/merchant_analytics_screen.dart';
import 'package:shoofha/features/merchant/presentation/screens/merchant_dashboard_screen.dart';
import 'package:shoofha/features/merchant/presentation/screens/store_setup_screen.dart';
import 'package:shoofha/features/merchant/presentation/screens/store_verification_screen.dart';
import 'package:shoofha/features/merchant/presentation/screens/merchant_start_live_screen.dart';
import 'package:shoofha/features/merchant/presentation/screens/merchant_live_broadcast_screen.dart';
import 'package:shoofha/features/live/presentation/screens/live_stream_viewer_screen.dart';

import 'package:shoofha/features/auth/application/auth_notifier.dart';
import 'package:shoofha/features/support/presentation/screens/complaints_screen.dart';
import 'package:shoofha/features/admin/presentation/screens/admin_login_screen.dart';
import 'package:shoofha/features/admin/presentation/screens/admin_dashboard_screen.dart';

final GlobalKey<NavigatorState> rootNavigatorKey = GlobalKey<NavigatorState>(
  debugLabel: 'root',
);

final GoRouter appRouter = GoRouter(
  navigatorKey: rootNavigatorKey,
  initialLocation: '/splash',
  refreshListenable: authNotifier,
  observers: [AnalyticsService.observer],
  errorBuilder: (context, state) => Scaffold(
    backgroundColor: Colors.black,
    appBar: AppBar(
      backgroundColor: Colors.black,
      title: const Text('الصفحة غير موجودة', style: TextStyle(color: Colors.white)),
      leading: IconButton(
        icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
        onPressed: () => context.go('/app'),
      ),
    ),
    body: Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.error_outline_rounded, color: Colors.redAccent, size: 64),
          const SizedBox(height: 16),
          const Text('عذراً، الصفحة التي تبحث عنها غير موجودة.', style: TextStyle(color: Colors.white70, fontSize: 16)),
          const SizedBox(height: 24),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.teal,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            ),
            onPressed: () => context.go('/app'),
            child: const Text('العودة للرئيسية'),
          ),
        ],
      ),
    ),
  ),

  redirect: (context, state) {
    final isLoggedIn = authNotifier.isLoggedIn;
    final hasCompletedInterests = authNotifier.hasCompletedInterests;
    final hasCompletedStoreSetup = authNotifier.hasCompletedStoreSetup;
    final location = state.matchedLocation;

    final isAdmin = authNotifier.user?.isAdmin == true;
    final isMerchant = authNotifier.user?.isMerchant == true;

    const publicRoutes = <String>{
      '/splash',
      '/welcome',
      '/login',
      '/signup',
      '/otp',
      '/admin-login',
      '/forgot-password',
      '/reset-password',
    };

    const authFlowRoutes = <String>{
      '/welcome',
      '/login',
      '/signup',
      '/otp',
      '/choose-interests',
      '/store-setup',
      '/admin-login',
    };

    // Admin login page
    if (location == '/admin-login') {
      if (isLoggedIn && isAdmin) return '/admin';
      return null;
    }

    // Admin dashboard
    if (location == '/admin') {
      if (isLoggedIn && isAdmin) return null;
      return '/admin-login';
    }

    // Not logged in
    if (!isLoggedIn) {
      if (publicRoutes.contains(location)) return null;
      return '/welcome';
    }

    // Admin always goes to admin dashboard
    if (isAdmin) {
      if (location == '/admin') return null;
      return '/admin';
    }

    // Merchant flow: OTP → Store Setup → App
    if (isMerchant) {
      if (!hasCompletedInterests && !hasCompletedStoreSetup) {
        // Needs OTP first, then store setup
        if (location == '/otp') return null;
        if (location == '/store-setup') return null;
        return '/otp';
      }
      if (hasCompletedInterests && !hasCompletedStoreSetup) {
        // OTP done, needs store setup
        if (location == '/store-setup') return null;
        if (authFlowRoutes.contains(location)) return '/store-setup';
        return null;
      }
      // Store setup done
      if (authFlowRoutes.contains(location)) return '/app';
      return null;
    }

    // Regular user flow: OTP → Interests → App
    if (!hasCompletedInterests) {
      if (location == '/otp' || location == '/choose-interests') return null;
      return '/otp';
    }

    // A logged-in regular user *intentionally* opening /store-setup
    // (e.g. via the Profile "افتح متجرك على شوفها" entry) is allowed to
    // proceed — that's the merchant onboarding self-signup. Without this
    // exception, the catch-all below kicks them back to /app and the page
    // never opens.
    if (location == '/store-setup' || location == '/store-verification') {
      return null;
    }

    // Protect Merchant-only routes from regular users
    const merchantRoutes = <String>{
      '/add-product',
      '/add-reel',
      '/merchant-dashboard',
      '/merchant-orders',
      '/merchant-analytics',
      '/store-profile-edit',
    };

    if (!isMerchant && (merchantRoutes.contains(location) || location.startsWith('/merchant/'))) {
      return '/app'; // Bounce back normal users
    }

    // Protect private routes from guest users
    const guestProtectedRoutes = <String>{
      '/messages',
      '/notifications',
      '/notification-settings',
      '/complaints',
      '/orders',
      '/checkout',
      '/favorites',
    };

    if (authNotifier.isGuest && (guestProtectedRoutes.contains(location) || location.startsWith('/chat/'))) {
      return '/app';
    }

    // Done with onboarding — collapse stale auth-flow routes back to /app
    // so the user can't get stuck on /welcome or /signup after login.
    if (authFlowRoutes.contains(location)) {
      if (authNotifier.isGuest) return null;
      return '/app';
    }

    return null;
  },

  routes: [
    // ================= AUTH =================
    GoRoute(
      path: '/splash',
      name: 'splash',
      builder: (_, _) => const SplashScreen(),
    ),
    GoRoute(
      path: '/welcome',
      name: 'welcome',
      builder: (_, _) => const WelcomeScreen(),
    ),
    GoRoute(
      path: '/login',
      name: 'login',
      builder: (context, state) {
        final from = state.uri.queryParameters['from'];
        return LoginScreen(from: from);
      },
    ),
    GoRoute(
      path: '/signup',
      name: 'signup',
      builder: (context, state) {
        final from = state.uri.queryParameters['from'];
        return SignupScreen(from: from);
      },
    ),
    GoRoute(
      path: '/otp',
      name: 'otp',
      builder: (context, state) {
        final from = state.uri.queryParameters['from'];
        return OtpScreen(from: from);
      },
    ),
    GoRoute(
      path: '/forgot-password',
      name: 'forgot-password',
      builder: (_, _) => const ForgotPasswordScreen(),
    ),
    GoRoute(
      path: '/reset-password',
      name: 'reset-password',
      builder: (context, state) {
        final id = state.extra as String? ?? '';
        return ResetPasswordScreen(identifier: id);
      },
    ),
    GoRoute(
      path: '/choose-interests',
      name: 'choose-interests',
      builder: (_, _) => const ChooseInterestsScreen(),
    ),
    GoRoute(
      path: '/store-setup',
      name: 'store-setup',
      builder: (_, _) => const StoreSetupScreen(),
    ),
    GoRoute(
      path: '/store-verification',
      name: 'store-verification',
      builder: (_, _) => const StoreVerificationScreen(),
    ),

    // ================= ADMIN =================
    GoRoute(
      path: '/admin-login',
      name: 'admin-login',
      builder: (_, _) => const AdminLoginScreen(),
    ),
    GoRoute(
      path: '/admin',
      name: 'admin',
      builder: (_, _) => const AdminDashboardScreen(),
    ),

    // ================= MAIN =================
    GoRoute(path: '/app', name: 'app', builder: (_, _) => const MainShell()),

    // ================= SETTINGS / SOCIAL =================
    GoRoute(
      path: '/settings',
      name: 'settings',
      builder: (_, _) => const SettingsScreen(),
    ),
    GoRoute(
      path: '/favorites',
      name: 'favorites',
      builder: (_, _) => const FavoritesScreen(),
    ),
    GoRoute(
      path: '/notifications',
      name: 'notifications',
      builder: (_, _) => const NotificationsScreen(),
    ),

    GoRoute(
      path: '/notification-settings',
      name: 'notification-settings',
      builder: (_, _) => const NotificationSettingsScreen(),
    ),
    GoRoute(
      path: '/terms-privacy',
      name: 'terms-privacy',
      builder: (_, _) => const TermsPrivacyScreen(),
    ),
    GoRoute(
      path: '/complaints',
      name: 'complaints',
      builder: (_, _) => const ComplaintsScreen(),
    ),
    GoRoute(
      path: '/merchant/store-profile',
      name: 'merchant-store-profile',
      builder: (_, _) => const StoreProfileEditScreen(),
    ),

    // ================= MESSAGES =================
    GoRoute(
      path: '/messages',
      name: 'messages',
      builder: (_, _) => const MessagesInboxScreen(),
    ),
    GoRoute(
      path: '/chat/:id',
      name: 'chat',
      builder: (context, state) {
        final id = state.pathParameters['id'] ?? 'unknown';
        return ChatScreen(conversationId: id);
      },
    ),

    // ================= MERCHANT =================
    GoRoute(
      path: '/merchant/dashboard',
      name: 'merchant-dashboard',
      builder: (_, _) => const MerchantDashboardScreen(),
    ),
    GoRoute(
      path: '/merchant/add-product',
      name: 'merchant-add-product',
      builder: (_, _) => const AddProductScreen(),
    ),
    GoRoute(
      path: '/merchant/add-reel',
      name: 'merchant-add-reel',
      builder: (_, _) => const AddReelScreen(),
    ),
    GoRoute(
      path: '/merchant/orders',
      name: 'merchant-orders',
      builder: (_, _) => const MerchantOrdersScreen(),
    ),
    GoRoute(
      path: '/merchant/analytics',
      name: 'merchant-analytics',
      pageBuilder: (context, state) => buildPageWithTransition(
        context: context,
        state: state,
        child: const MerchantAnalyticsScreen(),
        direction: SlideDirection.left,
      ),
    ),
    GoRoute(
      path: '/merchant/live/start',
      name: 'merchant-live-start',
      builder: (_, _) => const MerchantStartLiveScreen(),
    ),
    GoRoute(
      path: '/merchant/live/broadcast/:id',
      name: 'merchant-live-broadcast',
      builder: (context, state) {
        final id = state.pathParameters['id'] ?? '';
        final extra = state.extra as Map<String, dynamic>?;
        return MerchantLiveBroadcastScreen(streamId: id, initialData: extra);
      },
    ),
    GoRoute(
      path: '/live/viewer/:id',
      name: 'live-viewer',
      pageBuilder: (context, state) {
        final id = state.pathParameters['id'] ?? '';
        return buildPageWithTransition(
          context: context,
          state: state,
          child: LiveStreamViewerScreen(streamId: id),
          direction: SlideDirection.up,
        );
      },
    ),

    // ================= CATEGORY =================
    GoRoute(
      path: '/category/:id',
      name: 'category',
      builder: (context, state) {
        final id = state.pathParameters['id'] ?? 'unknown';
        final extra = state.extra as Map<String, dynamic>? ?? {};
        final iconCode = extra['icon'] as int? ?? Icons.category.codePoint;
        final iconFamily = extra['iconFamily'] as String? ?? 'MaterialIcons';
        final colorValue = extra['color'] as int? ?? 0xFF3DB0A6;
        final subcategories = (extra['subcategories'] as List?)?.cast<String>() ?? [];
        return CategoryDetailScreen(
          categoryId: id,
          categoryName: extra['name'] as String? ?? id,
          categoryIcon: IconData(iconCode, fontFamily: iconFamily),
          categoryColor: Color(colorValue),
          subcategories: subcategories,
        );
      },
    ),

    // ================= STORE =================
    GoRoute(
      path: '/store/:id',
      name: 'store',
      pageBuilder: (context, state) {
        final id = state.pathParameters['id'] ?? 'unknown';
        return buildPageWithTransition(
          context: context,
          state: state,
          child: StoreProfileScreen(storeId: id),
          direction: SlideDirection.left,
        );
      },
    ),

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
      pageBuilder: (context, state) {
        final id = state.pathParameters['id'] ?? 'unknown';
        return buildPageWithTransition(
          context: context,
          state: state,
          child: ProductDetailsScreen(productId: id),
          direction: SlideDirection.up,
        );
      },
    ),

    // ================= ORDERS =================
    GoRoute(
      path: '/orders',
      name: 'orders',
      pageBuilder: (context, state) => buildPageWithTransition(
        context: context,
        state: state,
        child: const OrdersListScreen(),
        direction: SlideDirection.left,
      ),
    ),
    GoRoute(
      path: '/orders-legacy',
      name: 'orders-legacy',
      builder: (_, _) => const OrdersScreen(),
    ),
    GoRoute(
      path: '/orders/:id',
      name: 'order-tracking',
      builder: (context, state) {
        final id = state.pathParameters['id'] ?? 'unknown';
        return OrderTrackingScreen(orderId: id);
      },
    ),
    GoRoute(
      path: '/checkout',
      name: 'checkout',
      pageBuilder: (context, state) => buildPageWithTransition(
        context: context,
        state: state,
        child: const CheckoutScreen(),
        direction: SlideDirection.up,
      ),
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
    GoRoute(
      path: '/explore/style-swipe',
      name: 'style-swipe',
      builder: (_, _) => const StyleSwipeScreen(),
    ),
    GoRoute(
      path: '/explore/radar-map',
      name: 'radar-map',
      builder: (_, _) => const RadarMapScreen(),
    ),
    GoRoute(
      path: '/explore/ai-fitting',
      name: 'ai-fitting',
      builder: (_, _) => const AIFittingScreen(),
    ),
    GoRoute(
      path: '/explore/mystery-box',
      name: 'mystery-box',
      builder: (_, _) => const AIFittingMysteryBoxScreen(),
    ),
    GoRoute(
      path: '/explore/ai-voice-advisor',
      name: 'ai-voice-advisor',
      builder: (_, _) => const AIVoiceRoomAdvisorScreen(),
    ),
  ],
);

CustomTransitionPage<T> buildPageWithTransition<T>({
  required BuildContext context,
  required GoRouterState state,
  required Widget child,
  SlideDirection direction = SlideDirection.up,
}) {
  return CustomTransitionPage<T>(
    key: state.pageKey,
    child: child,
    transitionDuration: const Duration(milliseconds: 300),
    reverseTransitionDuration: const Duration(milliseconds: 200),
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      Offset begin;
      switch (direction) {
        case SlideDirection.up:
          begin = const Offset(0.0, 0.08);
          break;
        case SlideDirection.down:
          begin = const Offset(0.0, -0.08);
          break;
        case SlideDirection.right:
          begin = const Offset(-0.08, 0.0);
          break;
        case SlideDirection.left:
          begin = const Offset(0.08, 0.0);
          break;
      }
      
      final slideAnimation = Tween<Offset>(
        begin: begin,
        end: Offset.zero,
      ).animate(
        CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
        ),
      );

      final fadeAnimation = Tween<double>(
        begin: 0.0,
        end: 1.0,
      ).animate(
        CurvedAnimation(
          parent: animation,
          curve: Curves.easeOut,
        ),
      );

      return SlideTransition(
        position: slideAnimation,
        child: FadeTransition(
          opacity: fadeAnimation,
          child: child,
        ),
      );
    },
  );
}

enum SlideDirection { up, down, left, right }
