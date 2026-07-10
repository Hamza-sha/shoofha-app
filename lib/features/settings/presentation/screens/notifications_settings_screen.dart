import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:shoofha/core/theme/app_colors.dart';
import 'package:shoofha/core/localization/app_localizations.dart';

class NotificationSettingsScreen extends StatefulWidget {
  const NotificationSettingsScreen({super.key});

  @override
  State<NotificationSettingsScreen> createState() =>
      _NotificationSettingsScreenState();
}

class _NotificationSettingsScreenState extends State<NotificationSettingsScreen>
    with TickerProviderStateMixin {
  late final AnimationController _headerController;
  late final Animation<double> _headerOpacity;

  late final AnimationController _bodyController;
  late final Animation<double> _bodyOpacity;
  late final Animation<Offset> _bodySlide;

  // Toggle values
  bool _orderNotifications = true;
  bool _offerNotifications = true;
  bool _messageNotifications = true;
  bool _soundAlerts = true;
  bool _vibration = true;

  bool _loading = true;

  // SharedPreferences keys
  static const _kOrderNotif = 'notif_orders';
  static const _kOfferNotif = 'notif_offers';
  static const _kMessageNotif = 'notif_messages';
  static const _kSoundAlerts = 'notif_sound';
  static const _kVibration = 'notif_vibration';

  @override
  void initState() {
    super.initState();

    _headerController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _headerOpacity = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _headerController, curve: Curves.easeOut),
    );

    _bodyController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _bodyOpacity = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _bodyController, curve: Curves.easeOut),
    );
    _bodySlide = Tween<Offset>(begin: const Offset(0, 0.04), end: Offset.zero)
        .animate(
      CurvedAnimation(parent: _bodyController, curve: Curves.easeOutCubic),
    );

    _loadPreferences();
    _startEntrance();
  }

  Future<void> _loadPreferences() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _orderNotifications = prefs.getBool(_kOrderNotif) ?? true;
      _offerNotifications = prefs.getBool(_kOfferNotif) ?? true;
      _messageNotifications = prefs.getBool(_kMessageNotif) ?? true;
      _soundAlerts = prefs.getBool(_kSoundAlerts) ?? true;
      _vibration = prefs.getBool(_kVibration) ?? true;
      _loading = false;
    });
  }

  Future<void> _savePreference(String key, bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(key, value);
  }

  Future<void> _startEntrance() async {
    await Future<void>.delayed(const Duration(milliseconds: 100));
    if (!mounted) return;
    _headerController.forward();
    await Future<void>.delayed(const Duration(milliseconds: 250));
    if (!mounted) return;
    _bodyController.forward();
  }

  @override
  void dispose() {
    _headerController.dispose();
    _bodyController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final size = MediaQuery.sizeOf(context);
    final w = size.width;
    final h = size.height;
    final px = w * 0.05;

    return Directionality(
      textDirection: AppLocalizations.of(context).isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        backgroundColor: cs.surface,
        body: SafeArea(
          child: Column(
            children: [
              // ====== Header ======
              FadeTransition(
                opacity: _headerOpacity,
                child: Container(
                  width: double.infinity,
                  padding: EdgeInsets.fromLTRB(px, h * 0.015, px, h * 0.025),
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      colors: [AppColors.navy, AppColors.purple],
                      begin: Alignment.topRight,
                      end: Alignment.bottomLeft,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          GestureDetector(
                            onTap: () => Navigator.of(context).maybePop(),
                            child: Container(
                              padding: EdgeInsets.all(h * 0.01),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(h * 0.012),
                              ),
                              child: Icon(
                                Icons.arrow_back_ios_new_rounded,
                                color: Colors.white,
                                size: h * 0.022,
                              ),
                            ),
                          ),
                          const Spacer(),
                          Icon(
                            Icons.notifications_outlined,
                            color: Colors.white.withValues(alpha: 0.8),
                            size: h * 0.026,
                          ),
                        ],
                      ),
                      SizedBox(height: h * 0.02),
                      Text(
                        'الإشعارات',
                        style: theme.textTheme.titleLarge?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      SizedBox(height: h * 0.005),
                      Text(
                        'تحكّم في إشعارات التطبيق',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: Colors.white.withValues(alpha: 0.7),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // ====== Body ======
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : SlideTransition(
                        position: _bodySlide,
                        child: FadeTransition(
                          opacity: _bodyOpacity,
                          child: ListView(
                            padding: EdgeInsets.fromLTRB(
                              px,
                              h * 0.02,
                              px,
                              h * 0.03,
                            ),
                            children: [
                              _Section(
                                title: 'أنواع الإشعارات',
                                children: [
                                  _ToggleTile(
                                    label: 'إشعارات الطلبات',
                                    subtitle:
                                        'تحديثات حالة الطلبات والتوصيل',
                                    icon: Icons.shopping_bag_outlined,
                                    value: _orderNotifications,
                                    onChanged: (v) {
                                      HapticFeedback.selectionClick();
                                      setState(
                                          () => _orderNotifications = v);
                                      _savePreference(_kOrderNotif, v);
                                    },
                                  ),
                                  _ToggleTile(
                                    label: 'إشعارات العروض',
                                    subtitle:
                                        'عروض وخصومات من المتاجر المفضلة',
                                    icon: Icons.local_offer_outlined,
                                    value: _offerNotifications,
                                    onChanged: (v) {
                                      HapticFeedback.selectionClick();
                                      setState(
                                          () => _offerNotifications = v);
                                      _savePreference(_kOfferNotif, v);
                                    },
                                  ),
                                  _ToggleTile(
                                    label: 'إشعارات الرسائل',
                                    subtitle:
                                        'رسائل جديدة من المتاجر والمستخدمين',
                                    icon: Icons.chat_bubble_outline_rounded,
                                    value: _messageNotifications,
                                    onChanged: (v) {
                                      HapticFeedback.selectionClick();
                                      setState(
                                          () => _messageNotifications = v);
                                      _savePreference(_kMessageNotif, v);
                                    },
                                  ),
                                ],
                              ),
                              SizedBox(height: h * 0.015),
                              _Section(
                                title: 'التنبيهات',
                                children: [
                                  _ToggleTile(
                                    label: 'التنبيهات الصوتية',
                                    subtitle: 'تشغيل صوت عند وصول إشعار',
                                    icon: Icons.volume_up_outlined,
                                    value: _soundAlerts,
                                    onChanged: (v) {
                                      HapticFeedback.selectionClick();
                                      setState(() => _soundAlerts = v);
                                      _savePreference(_kSoundAlerts, v);
                                    },
                                  ),
                                  _ToggleTile(
                                    label: 'الاهتزاز',
                                    subtitle: 'اهتزاز الجهاز عند وصول إشعار',
                                    icon: Icons.vibration_rounded,
                                    value: _vibration,
                                    onChanged: (v) {
                                      HapticFeedback.selectionClick();
                                      setState(() => _vibration = v);
                                      _savePreference(_kVibration, v);
                                    },
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ================================================================

class _Section extends StatelessWidget {
  final String title;
  final List<Widget> children;
  const _Section({required this.title, required this.children});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isLight = theme.brightness == Brightness.light;
    final h = MediaQuery.sizeOf(context).height;
    final w = MediaQuery.sizeOf(context).width;

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: isLight
            ? theme.cardColor
            : cs.surfaceContainerHighest.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(h * 0.018),
        border: Border.all(color: cs.outline.withValues(alpha: 0.08)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(
              w * 0.04,
              h * 0.014,
              w * 0.04,
              h * 0.006,
            ),
            child: Text(
              title,
              style: theme.textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: cs.onSurface.withValues(alpha: 0.45),
                letterSpacing: w * 0.002,
              ),
            ),
          ),
          ...children.expand((child) sync* {
            yield child;
            if (child != children.last) {
              yield Padding(
                padding: EdgeInsets.symmetric(horizontal: w * 0.04),
                child: Divider(height: 1, color: cs.outline.withValues(alpha: 0.06)),
              );
            }
          }),
          SizedBox(height: h * 0.006),
        ],
      ),
    );
  }
}

class _ToggleTile extends StatelessWidget {
  final String label;
  final String subtitle;
  final IconData icon;
  final bool value;
  final ValueChanged<bool> onChanged;

  const _ToggleTile({
    required this.label,
    required this.subtitle,
    required this.icon,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final h = MediaQuery.sizeOf(context).height;
    final w = MediaQuery.sizeOf(context).width;

    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: w * 0.04,
        vertical: h * 0.012,
      ),
      child: Row(
        children: [
          Container(
            padding: EdgeInsets.all(h * 0.008),
            decoration: BoxDecoration(
              color: value
                  ? AppColors.teal.withValues(alpha: 0.12)
                  : cs.surfaceContainerHighest.withValues(alpha: 0.3),
              borderRadius: BorderRadius.circular(h * 0.01),
            ),
            child: Icon(
              icon,
              size: h * 0.02,
              color: value ? AppColors.teal : cs.onSurface.withValues(alpha: 0.5),
            ),
          ),
          SizedBox(width: w * 0.035),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                SizedBox(height: h * 0.002),
                Text(
                  subtitle,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: cs.onSurface.withValues(alpha: 0.45),
                    fontSize: h * 0.013,
                  ),
                ),
              ],
            ),
          ),
          SizedBox(width: w * 0.02),
          Switch.adaptive(
            value: value,
            onChanged: onChanged,
            activeTrackColor: AppColors.teal,
            activeThumbColor: Colors.white,
          ),
        ],
      ),
    );
  }
}
