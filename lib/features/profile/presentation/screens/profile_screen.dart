// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import 'package:shoofha/app/theme/app_theme.dart';
import 'package:shoofha/features/auth/application/auth_notifier.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen>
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
    return AnimatedBuilder(
      animation: authNotifier,
      builder: (context, _) {
        final theme = Theme.of(context);
        final cs = theme.colorScheme;
        // ignore: unused_local_variable
        final isLight = theme.brightness == Brightness.light;
        final shoofhaTheme = theme.extension<ShoofhaTheme>();
        final size = MediaQuery.sizeOf(context);
        final w = size.width;
        final h = size.height;
        final px = w * 0.05;

        final user = authNotifier.user;
        final isLoggedIn = authNotifier.isLoggedIn;

        final displayName = user?.name.isNotEmpty == true
            ? user!.name
            : 'مستخدم Shoofha';
        final email = user?.email ?? 'سجّل دخولك للوصول لكل المزايا';
        final initials = displayName.isNotEmpty
            ? displayName.trim()[0].toUpperCase()
            : 'S';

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
                      padding: EdgeInsets.fromLTRB(px, h * 0.02, px, h * 0.03),
                      decoration: BoxDecoration(
                        gradient:
                            shoofhaTheme?.primaryHeaderGradient ??
                            const LinearGradient(
                              colors: [AppColors.navy, AppColors.purple],
                              begin: Alignment.topRight,
                              end: Alignment.bottomLeft,
                            ),
                      ),
                      child: Column(
                        children: [
                          // أعلى الهيدر
                          Row(
                            children: [
                              Text(
                                'حسابي',
                                style: theme.textTheme.titleLarge?.copyWith(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const Spacer(),
                              Container(
                                padding: EdgeInsets.all(h * 0.008),
                                decoration: BoxDecoration(
                                  color: Colors.white.withOpacity(0.1),
                                  borderRadius: BorderRadius.circular(
                                    h * 0.012,
                                  ),
                                ),
                                child: Icon(
                                  Icons.settings_outlined,
                                  color: Colors.white.withOpacity(0.8),
                                  size: h * 0.024,
                                ),
                              ),
                            ],
                          ),

                          SizedBox(height: h * 0.025),

                          // معلومات المستخدم
                          Row(
                            children: [
                              // الأفاتار
                              Container(
                                width: h * 0.075,
                                height: h * 0.075,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: Colors.white.withOpacity(0.12),
                                  border: Border.all(
                                    color: Colors.white.withOpacity(0.3),
                                    width: 2,
                                  ),
                                ),
                                alignment: Alignment.center,
                                child: Container(
                                  width: h * 0.062,
                                  height: h * 0.062,
                                  decoration: const BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: Colors.white,
                                  ),
                                  alignment: Alignment.center,
                                  child: Text(
                                    initials,
                                    style: theme.textTheme.headlineSmall
                                        ?.copyWith(
                                          color: AppColors.navy,
                                          fontWeight: FontWeight.w800,
                                        ),
                                  ),
                                ),
                              ),

                              SizedBox(width: w * 0.04),

                              // الاسم والإيميل
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      displayName,
                                      style: theme.textTheme.titleMedium
                                          ?.copyWith(
                                            color: Colors.white,
                                            fontWeight: FontWeight.w700,
                                          ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    SizedBox(height: h * 0.004),
                                    Text(
                                      email,
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            color: Colors.white.withOpacity(
                                              0.7,
                                            ),
                                          ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),

                          // رسالة للزائر
                          if (!isLoggedIn) ...[
                            SizedBox(height: h * 0.015),
                            Container(
                              width: double.infinity,
                              padding: EdgeInsets.all(w * 0.03),
                              decoration: BoxDecoration(
                                color: Colors.white.withOpacity(0.08),
                                borderRadius: BorderRadius.circular(h * 0.012),
                              ),
                              child: Text(
                                'سجّل الدخول لتجربة مخصصة بالكامل',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: Colors.white.withOpacity(0.85),
                                ),
                              ),
                            ),
                          ],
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
                            // قسم الحساب
                            _SectionCard(
                              title: 'حسابي',
                              items: [
                                if (isLoggedIn)
                                  _TileData(
                                    Icons.receipt_long_outlined,
                                    'طلباتي',
                                    () => context.pushNamed('orders'),
                                  ),
                                _TileData(
                                  Icons.favorite_border,
                                  'المفضلة',
                                  () => context.pushNamed('favorites'),
                                ),
                              ],
                            ),

                            SizedBox(height: h * 0.015),

                            // قسم التطبيق
                            _SectionCard(
                              title: 'التطبيق',
                              items: [
                                _TileData(
                                  Icons.settings_outlined,
                                  'الإعدادات',
                                  () => context.pushNamed('settings'),
                                ),
                                _TileData(
                                  Icons.notifications_outlined,
                                  'الإشعارات',
                                  () => context.pushNamed('notifications'),
                                ),
                              ],
                            ),

                            SizedBox(height: h * 0.015),

                            // قسم الدعم
                            _SectionCard(
                              title: 'الدعم',
                              items: [
                                _TileData(
                                  Icons.help_outline_rounded,
                                  'مركز المساعدة',
                                  () {
                                    ScaffoldMessenger.of(
                                      context,
                                    ).clearSnackBars();
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(content: Text('قريباً')),
                                    );
                                  },
                                ),
                                _TileData(
                                  Icons.privacy_tip_outlined,
                                  'الخصوصية والشروط',
                                  () {},
                                ),
                              ],
                            ),

                            SizedBox(height: h * 0.025),

                            // زر تسجيل الدخول / الخروج
                            _AuthButton(
                              isLoggedIn: isLoggedIn,
                              onLogin: () => context.pushNamed('login'),
                              onLogout: () {
                                authNotifier.logOut();
                                context.goNamed('welcome');
                              },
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
//  WIDGETS
// ================================================================

class _TileData {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _TileData(this.icon, this.label, this.onTap);
}

class _SectionCard extends StatelessWidget {
  final String title;
  final List<_TileData> items;
  const _SectionCard({required this.title, required this.items});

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
          // عنوان القسم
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

          // العناصر
          ...items.map((item) {
            final isLast = item == items.last;
            return Column(
              children: [
                _ProfileTile(
                  icon: item.icon,
                  label: item.label,
                  onTap: item.onTap,
                ),
                if (!isLast)
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: w * 0.04),
                    child: Divider(
                      height: 1,
                      color: cs.outline.withOpacity(0.06),
                    ),
                  ),
              ],
            );
          }),

          SizedBox(height: h * 0.006),
        ],
      ),
    );
  }
}

class _ProfileTile extends StatefulWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _ProfileTile({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  State<_ProfileTile> createState() => _ProfileTileState();
}

class _ProfileTileState extends State<_ProfileTile> {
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
              child: Icon(widget.icon, size: h * 0.022, color: cs.secondary),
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

class _AuthButton extends StatefulWidget {
  final bool isLoggedIn;
  final VoidCallback onLogin;
  final VoidCallback onLogout;
  const _AuthButton({
    required this.isLoggedIn,
    required this.onLogin,
    required this.onLogout,
  });

  @override
  State<_AuthButton> createState() => _AuthButtonState();
}

class _AuthButtonState extends State<_AuthButton> {
  double _scale = 1.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final shoofhaTheme = theme.extension<ShoofhaTheme>();
    final h = MediaQuery.sizeOf(context).height;

    return GestureDetector(
      onTapDown: (_) => setState(() => _scale = 0.97),
      onTapUp: (_) => setState(() => _scale = 1.0),
      onTapCancel: () => setState(() => _scale = 1.0),
      onTap: () {
        HapticFeedback.lightImpact();
        widget.isLoggedIn ? widget.onLogout() : widget.onLogin();
      },
      child: AnimatedScale(
        scale: _scale,
        duration: const Duration(milliseconds: 100),
        child: Container(
          width: double.infinity,
          height: h * 0.058,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(h * 0.02),
            gradient: widget.isLoggedIn
                ? null
                : (shoofhaTheme?.primaryButtonGradient ??
                      const LinearGradient(
                        colors: [AppColors.navy, AppColors.purple],
                      )),
            border: widget.isLoggedIn
                ? Border.all(color: cs.error.withOpacity(0.6))
                : null,
          ),
          alignment: Alignment.center,
          child: Text(
            widget.isLoggedIn ? 'تسجيل الخروج' : 'تسجيل الدخول / إنشاء حساب',
            style: theme.textTheme.labelLarge?.copyWith(
              color: widget.isLoggedIn ? cs.error : Colors.white,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}
