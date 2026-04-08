// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:shoofha/core/theme/app_colors.dart';
import 'package:shoofha/features/settings/application/settings_controller.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen>
    with TickerProviderStateMixin {
  late final AnimationController _headerController;
  late final Animation<double> _headerOpacity;

  late final AnimationController _bodyController;
  late final Animation<double> _bodyOpacity;
  late final Animation<Offset> _bodySlide;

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
    _bodyOpacity = Tween<double>(
      begin: 0.0,
      end: 1.0,
    ).animate(CurvedAnimation(parent: _bodyController, curve: Curves.easeOut));
    _bodySlide = Tween<Offset>(begin: const Offset(0, 0.04), end: Offset.zero)
        .animate(
          CurvedAnimation(parent: _bodyController, curve: Curves.easeOutCubic),
        );

    _startEntrance();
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
    final settingsAsync = ref.watch(settingsControllerProvider);
    final controller = ref.read(settingsControllerProvider.notifier);

    return settingsAsync.when(
      loading: () =>
          const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (e, st) => const Scaffold(body: Center(child: Text('حدث خطأ'))),
      data: (settings) {
        final theme = Theme.of(context);
        final cs = theme.colorScheme;
        final isLight = theme.brightness == Brightness.light;
        final size = MediaQuery.sizeOf(context);
        final w = size.width;
        final h = size.height;
        final px = w * 0.05;

        return Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            backgroundColor: cs.surface,
            body: SafeArea(
              child: Column(
                children: [
                  // ====== الهيدر ======
                  FadeTransition(
                    opacity: _headerOpacity,
                    child: Container(
                      width: double.infinity,
                      padding: EdgeInsets.fromLTRB(
                        px,
                        h * 0.015,
                        px,
                        h * 0.025,
                      ),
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
                                    color: Colors.white.withOpacity(0.12),
                                    borderRadius: BorderRadius.circular(
                                      h * 0.012,
                                    ),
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
                                Icons.settings_outlined,
                                color: Colors.white.withOpacity(0.8),
                                size: h * 0.026,
                              ),
                            ],
                          ),
                          SizedBox(height: h * 0.02),
                          Text(
                            'الإعدادات',
                            style: theme.textTheme.titleLarge?.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          SizedBox(height: h * 0.005),
                          Text(
                            'خصص تجربتك في Shoofha',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: Colors.white.withOpacity(0.7),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  // ====== المحتوى ======
                  Expanded(
                    child: SlideTransition(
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
                            // المظهر
                            _Section(
                              title: 'المظهر',
                              children: [
                                _ThemeOption(
                                  label: 'حسب النظام',
                                  icon: Icons.brightness_auto_outlined,
                                  selected:
                                      settings.themeMode == ThemeMode.system,
                                  onTap: () {
                                    HapticFeedback.selectionClick();
                                    controller.updateThemeMode(
                                      ThemeMode.system,
                                    );
                                  },
                                ),
                                _ThemeOption(
                                  label: 'فاتح',
                                  icon: Icons.light_mode_outlined,
                                  selected:
                                      settings.themeMode == ThemeMode.light,
                                  onTap: () {
                                    HapticFeedback.selectionClick();
                                    controller.updateThemeMode(ThemeMode.light);
                                  },
                                ),
                                _ThemeOption(
                                  label: 'داكن',
                                  icon: Icons.dark_mode_outlined,
                                  selected:
                                      settings.themeMode == ThemeMode.dark,
                                  onTap: () {
                                    HapticFeedback.selectionClick();
                                    controller.updateThemeMode(ThemeMode.dark);
                                  },
                                ),
                              ],
                            ),

                            SizedBox(height: h * 0.015),

                            // اللغة
                            _Section(
                              title: 'اللغة',
                              children: [
                                _ThemeOption(
                                  label: 'العربية',
                                  icon: Icons.translate_rounded,
                                  selected:
                                      settings.locale.languageCode == 'ar',
                                  onTap: () {
                                    HapticFeedback.selectionClick();
                                    controller.updateLocale(const Locale('ar'));
                                  },
                                ),
                                _ThemeOption(
                                  label: 'English',
                                  icon: Icons.translate_rounded,
                                  selected:
                                      settings.locale.languageCode == 'en',
                                  onTap: () {
                                    HapticFeedback.selectionClick();
                                    controller.updateLocale(const Locale('en'));
                                  },
                                ),
                              ],
                            ),

                            SizedBox(height: h * 0.015),

                            // عام
                            _Section(
                              title: 'عام',
                              children: [
                                _SettingsTile(
                                  label: 'الإشعارات',
                                  icon: Icons.notifications_none_rounded,
                                  onTap: () {
                                    ScaffoldMessenger.of(
                                      context,
                                    ).clearSnackBars();
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(content: Text('قريباً')),
                                    );
                                  },
                                ),
                                _SettingsTile(
                                  label: 'الخصوصية والشروط',
                                  icon: Icons.privacy_tip_outlined,
                                  onTap: () {},
                                ),
                              ],
                            ),

                            SizedBox(height: h * 0.02),

                            // الإصدار
                            Center(
                              child: Text(
                                'Shoofha v1.0.0',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: cs.onSurface.withOpacity(0.3),
                                ),
                              ),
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
      },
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
            : cs.surfaceContainerHighest.withOpacity(0.1),
        borderRadius: BorderRadius.circular(h * 0.018),
        border: Border.all(color: cs.outline.withOpacity(0.08)),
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
                color: cs.onSurface.withOpacity(0.45),
                letterSpacing: w * 0.002,
              ),
            ),
          ),
          ...children.expand((child) sync* {
            yield child;
            if (child != children.last) {
              yield Padding(
                padding: EdgeInsets.symmetric(horizontal: w * 0.04),
                child: Divider(height: 1, color: cs.outline.withOpacity(0.06)),
              );
            }
          }),
          SizedBox(height: h * 0.006),
        ],
      ),
    );
  }
}

class _ThemeOption extends StatefulWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;
  const _ThemeOption({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  State<_ThemeOption> createState() => _ThemeOptionState();
}

class _ThemeOptionState extends State<_ThemeOption> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final h = MediaQuery.sizeOf(context).height;
    final w = MediaQuery.sizeOf(context).width;

    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) => setState(() => _pressed = false),
      onTapCancel: () => setState(() => _pressed = false),
      onTap: widget.onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 100),
        color: _pressed ? cs.secondary.withOpacity(0.04) : Colors.transparent,
        padding: EdgeInsets.symmetric(
          horizontal: w * 0.04,
          vertical: h * 0.014,
        ),
        child: Row(
          children: [
            Container(
              padding: EdgeInsets.all(h * 0.008),
              decoration: BoxDecoration(
                color: widget.selected
                    ? cs.secondary.withOpacity(0.12)
                    : cs.surfaceContainerHighest.withOpacity(0.3),
                borderRadius: BorderRadius.circular(h * 0.01),
              ),
              child: Icon(
                widget.icon,
                size: h * 0.02,
                color: widget.selected
                    ? cs.secondary
                    : cs.onSurface.withOpacity(0.5),
              ),
            ),
            SizedBox(width: w * 0.035),
            Expanded(
              child: Text(
                widget.label,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: widget.selected
                      ? FontWeight.w700
                      : FontWeight.w500,
                  color: widget.selected
                      ? cs.onSurface
                      : cs.onSurface.withOpacity(0.7),
                ),
              ),
            ),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              transitionBuilder: (child, anim) =>
                  ScaleTransition(scale: anim, child: child),
              child: widget.selected
                  ? Icon(
                      Icons.check_circle_rounded,
                      key: const ValueKey(true),
                      color: cs.secondary,
                      size: h * 0.024,
                    )
                  : Icon(
                      Icons.circle_outlined,
                      key: const ValueKey(false),
                      color: cs.outline.withOpacity(0.3),
                      size: h * 0.024,
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SettingsTile extends StatefulWidget {
  final String label;
  final IconData icon;
  final VoidCallback onTap;
  const _SettingsTile({
    required this.label,
    required this.icon,
    required this.onTap,
  });

  @override
  State<_SettingsTile> createState() => _SettingsTileState();
}

class _SettingsTileState extends State<_SettingsTile> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final h = MediaQuery.sizeOf(context).height;
    final w = MediaQuery.sizeOf(context).width;

    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) => setState(() => _pressed = false),
      onTapCancel: () => setState(() => _pressed = false),
      onTap: () {
        HapticFeedback.selectionClick();
        widget.onTap();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 100),
        color: _pressed ? cs.secondary.withOpacity(0.04) : Colors.transparent,
        padding: EdgeInsets.symmetric(
          horizontal: w * 0.04,
          vertical: h * 0.014,
        ),
        child: Row(
          children: [
            Container(
              padding: EdgeInsets.all(h * 0.008),
              decoration: BoxDecoration(
                color: cs.secondary.withOpacity(0.08),
                borderRadius: BorderRadius.circular(h * 0.01),
              ),
              child: Icon(widget.icon, size: h * 0.02, color: cs.secondary),
            ),
            SizedBox(width: w * 0.035),
            Expanded(
              child: Text(
                widget.label,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Icon(
              Icons.chevron_left,
              size: h * 0.022,
              color: cs.onSurface.withOpacity(0.25),
            ),
          ],
        ),
      ),
    );
  }
}
