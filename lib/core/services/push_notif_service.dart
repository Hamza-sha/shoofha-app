import 'package:flutter/material.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:shoofha/core/api/auth_api.dart';
import 'package:shoofha/features/auth/application/auth_notifier.dart';
import 'package:shoofha/core/localization/app_localizations.dart';

class PushNotifService {
  static final FirebaseMessaging _messaging = FirebaseMessaging.instance;

  /// Global navigator key — set from main.dart or app_router.dart
  static GlobalKey<NavigatorState>? navigatorKey;

  static Future<void> initialize() async {
    // 1. Request permissions
    final NotificationSettings settings = await _messaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );

    if (settings.authorizationStatus != AuthorizationStatus.authorized) {
      debugPrint('Push notifications: permission denied');
      return;
    }

    // 2. Get & sync FCM token
    await _syncToken();

    // 3. Listen for token refresh
    _messaging.onTokenRefresh.listen((newToken) async {
      debugPrint('FCM Token refreshed: $newToken');
      if (authNotifier.isLoggedIn) {
        try {
          await AuthApi.updateFcmToken(newToken);
        } catch (_) {}
      }
    });

    // 4. Foreground messages → show in-app overlay
    FirebaseMessaging.onMessage.listen(_handleForegroundMessage);

    // 5. User tapped notification while app was in background
    FirebaseMessaging.onMessageOpenedApp.listen(_handleNotificationTap);

    // 6. Check if app was opened from a terminated-state notification
    final initialMessage = await _messaging.getInitialMessage();
    if (initialMessage != null) {
      // Delay slightly so router is ready
      Future.delayed(const Duration(milliseconds: 800), () {
        _handleNotificationTap(initialMessage);
      });
    }
  }

  /// Re-sync token (call after login)
  static Future<void> syncTokenAfterLogin() async {
    await _syncToken();
  }

  static Future<void> _syncToken() async {
    try {
      final String? token = await _messaging.getToken();
      debugPrint('FCM Token: $token');
      if (token != null && authNotifier.isLoggedIn) {
        await AuthApi.updateFcmToken(token);
      }
    } catch (e) {
      debugPrint('FCM Token sync failed: $e');
    }
  }

  /// Show an in-app banner when a foreground message arrives
  static void _handleForegroundMessage(RemoteMessage message) {
    debugPrint('Foreground message: ${message.data}');

    final notification = message.notification;
    if (notification == null) return;

    final context = navigatorKey?.currentContext;
    if (context == null) return;

    final overlay = Overlay.of(context, rootOverlay: true);
    late OverlayEntry entry;

    entry = OverlayEntry(
      builder: (ctx) => _NotificationBanner(
        title: notification.title ?? '',
        body: notification.body ?? '',
        onTap: () {
          entry.remove();
          _navigateFromData(message.data);
        },
        onDismiss: () => entry.remove(),
      ),
    );

    overlay.insert(entry);

    // Auto-dismiss after 4 seconds
    Future.delayed(const Duration(seconds: 4), () {
      if (entry.mounted) entry.remove();
    });
  }

  /// Navigate when user taps a notification
  static void _handleNotificationTap(RemoteMessage message) {
    debugPrint('Notification tap: ${message.data}');
    _navigateFromData(message.data);
  }

  /// Route to the correct screen based on notification payload
  static void _navigateFromData(Map<String, dynamic> data) {
    final nav = navigatorKey?.currentState;
    if (nav == null) return;

    final type = data['type'] as String? ?? '';
    final id = data['id'] as String? ?? '';

    switch (type) {
      case 'order':
        nav.pushNamed('/orders/$id');
        break;
      case 'message':
      case 'chat':
        nav.pushNamed('/chat/$id');
        break;
      case 'store':
        nav.pushNamed('/store/$id');
        break;
      case 'product':
        nav.pushNamed('/product/$id');
        break;
      default:
        // For generic notifications, go to notifications screen
        if (id.isNotEmpty) {
          nav.pushNamed('/notifications');
        }
    }
  }
}

// Background handler — must be a top-level function
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  debugPrint('Background message: ${message.messageId}');
}

/// In-app notification banner widget
class _NotificationBanner extends StatefulWidget {
  final String title;
  final String body;
  final VoidCallback onTap;
  final VoidCallback onDismiss;

  const _NotificationBanner({
    required this.title,
    required this.body,
    required this.onTap,
    required this.onDismiss,
  });

  @override
  State<_NotificationBanner> createState() => _NotificationBannerState();
}

class _NotificationBannerState extends State<_NotificationBanner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<Offset> _slide;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 350),
    );
    _slide = Tween<Offset>(
      begin: const Offset(0, -1),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOutCubic));
    _ctrl.forward();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final topPadding = MediaQuery.of(context).padding.top;

    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: SlideTransition(
        position: _slide,
        child: GestureDetector(
          onTap: widget.onTap,
          onVerticalDragEnd: (details) {
            if (details.primaryVelocity != null && details.primaryVelocity! < 0) {
              widget.onDismiss();
            }
          },
          child: Container(
            padding: EdgeInsets.fromLTRB(16, topPadding + 12, 16, 14),
            decoration: BoxDecoration(
              color: const Color(0xFF1B2757),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.2),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Directionality(
              textDirection: AppLocalizations.of(context).isArabic ? TextDirection.rtl : TextDirection.ltr,
              child: Row(
                children: [
                  const Icon(
                    Icons.notifications_active,
                    color: Color(0xFF3DB0A6),
                    size: 28,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (widget.title.isNotEmpty)
                          Text(
                            widget.title,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        if (widget.body.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            widget.body,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.85),
                              fontSize: 13,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ],
                    ),
                  ),
                  IconButton(
                    icon: Icon(
                      Icons.close,
                      color: Colors.white.withValues(alpha: 0.7),
                      size: 20,
                    ),
                    onPressed: widget.onDismiss,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
