// ignore_for_file: deprecated_member_use

import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import 'package:shoofha/app/theme/app_theme.dart';
import 'package:shoofha/features/auth/application/auth_notifier.dart';

class InterestCategory {
  final String id, title;
  final IconData icon;
  final List<String> subs;
  const InterestCategory({
    required this.id,
    required this.title,
    required this.icon,
    required this.subs,
  });
}

class ChooseInterestsScreen extends StatefulWidget {
  const ChooseInterestsScreen({super.key});
  @override
  State<ChooseInterestsScreen> createState() => _ChooseInterestsScreenState();
}

class _ChooseInterestsScreenState extends State<ChooseInterestsScreen>
    with TickerProviderStateMixin {
  static const _min = 3;

  final _cats = const [
    InterestCategory(
      id: 'fashion',
      title: 'موضة وأزياء',
      icon: Icons.checkroom_outlined,
      subs: [
        'Outfit of the Day',
        'Fashion Photography',
        'Tailoring & Sewing',
        'Fashion Design',
        'Clothing Reviews',
        'Body Shape Styling',
      ],
    ),
    InterestCategory(
      id: 'accessories',
      title: 'إكسسوارات',
      icon: Icons.watch_outlined,
      subs: [
        'Fashion Accessories',
        'Personal Accessories',
        'Style Accessories',
        'Trendy Accessories',
        'Everyday Accessories',
      ],
    ),
    InterestCategory(
      id: 'home',
      title: 'بيت وديكور',
      icon: Icons.chair_outlined,
      subs: [
        'Home Decoration',
        'Furniture',
        'Lighting',
        'Smart Home',
        'Kitchen & Dining',
      ],
    ),
    InterestCategory(
      id: 'electronics',
      title: 'إلكترونيات',
      icon: Icons.devices_other_outlined,
      subs: [
        'Smartphones',
        'Laptops',
        'Cameras',
        'Gaming',
        'Audio & Headphones',
      ],
    ),
    InterestCategory(
      id: 'beauty',
      title: 'جمال وعناية',
      icon: Icons.brush_outlined,
      subs: ['Makeup', 'Skin Care', 'Hair Care', 'Perfumes', 'Nails'],
    ),
    InterestCategory(
      id: 'sports',
      title: 'رياضة وصحة',
      icon: Icons.fitness_center_outlined,
      subs: [
        'Gym & Workout',
        'Running',
        'Yoga & Meditation',
        'Healthy Lifestyle',
      ],
    ),
    InterestCategory(
      id: 'food',
      title: 'أكل ومطاعم',
      icon: Icons.restaurant_outlined,
      subs: [
        'Restaurants',
        'Street Food',
        'Healthy Food',
        'Desserts',
        'Cooking & Recipes',
      ],
    ),
    InterestCategory(
      id: 'gifts',
      title: 'هدايا',
      icon: Icons.card_giftcard_outlined,
      subs: [
        'Birthday Gifts',
        'Occasion Gifts',
        'Customized Gifts',
        'Surprise Ideas',
      ],
    ),
  ];

  late String _selectedCatId;
  final Set<String> _selected = {};
  bool _loading = false;

  late final AnimationController _bgController;
  late final AnimationController _logoController;
  late final Animation<double> _logoScale, _logoOpacity;
  late final AnimationController _formController;
  late final AnimationController _chipsController;

  InterestCategory get _cat => _cats.firstWhere((c) => c.id == _selectedCatId);
  bool get _canConfirm => !_loading && _selected.length >= _min;

  @override
  void initState() {
    super.initState();
    _selectedCatId = _cats.first.id;

    _bgController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 8),
    )..repeat(reverse: true);
    _logoController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
    _logoScale = Tween<double>(begin: 0.7, end: 1.0).animate(
      CurvedAnimation(parent: _logoController, curve: Curves.easeOutBack),
    );
    _logoOpacity = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _logoController,
        curve: const Interval(0.0, 0.6, curve: Curves.easeOut),
      ),
    );
    _formController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
    _chipsController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );

    _startEntrance();
  }

  Future<void> _startEntrance() async {
    await Future<void>.delayed(const Duration(milliseconds: 200));
    if (!mounted) return;
    _logoController.forward();
    await Future<void>.delayed(const Duration(milliseconds: 400));
    if (!mounted) return;
    _formController.forward();
    await Future<void>.delayed(const Duration(milliseconds: 300));
    if (!mounted) return;
    _chipsController.forward();
  }

  @override
  void dispose() {
    _bgController.dispose();
    _logoController.dispose();
    _formController.dispose();
    _chipsController.dispose();
    super.dispose();
  }

  Future<void> _onConfirm() async {
    if (_loading || _selected.length < _min) return;
    setState(() => _loading = true);
    HapticFeedback.mediumImpact();
    try {
      await Future<void>.delayed(const Duration(milliseconds: 400));
      authNotifier.completeInterests();
      if (mounted) context.go('/app');
    } catch (e) {
      debugPrint('Interests error: $e');
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('صار خطأ، حاول مرة ثانية')),
        );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Animation<double> _so(int i, int t) {
    final s = (i / t) * 0.5;
    final e = (s + 0.5).clamp(0.0, 1.0);
    return Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _formController,
        curve: Interval(s, e, curve: Curves.easeOut),
      ),
    );
  }

  Animation<Offset> _ss(int i, int t) {
    final s = (i / t) * 0.5;
    final e = (s + 0.5).clamp(0.0, 1.0);
    return Tween<Offset>(
      begin: const Offset(0, 0.06),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _formController,
        curve: Interval(s, e, curve: Curves.easeOutCubic),
      ),
    );
  }

  Widget _stag(int i, int t, {required Widget child}) => AnimatedBuilder(
    animation: _formController,
    builder: (_, __) => SlideTransition(
      position: _ss(i, t),
      child: FadeTransition(opacity: _so(i, t), child: child),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isLight = theme.brightness == Brightness.light;
    final size = MediaQuery.sizeOf(context);
    final w = size.width;
    final h = size.height;
    const total = 5;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        body: Stack(
          children: [
            Positioned.fill(
              child: AnimatedBuilder(
                animation: _bgController,
                builder: (_, __) => CustomPaint(
                  painter: _BgPainter(
                    progress: _bgController.value,
                    brightness: theme.brightness,
                  ),
                ),
              ),
            ),

            SafeArea(
              child: Column(
                children: [
                  // القسم العلوي (scrollable)
                  Expanded(
                    child: SingleChildScrollView(
                      padding: EdgeInsets.symmetric(horizontal: w * 0.07),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(height: h * 0.05),
                          Center(
                            child: FadeTransition(
                              opacity: _logoOpacity,
                              child: ScaleTransition(
                                scale: _logoScale,
                                child: Container(
                                  width: h * 0.08,
                                  height: h * 0.08,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: isLight ? Colors.white : cs.surface,
                                    boxShadow: [
                                      BoxShadow(
                                        color: AppColors.navy.withOpacity(
                                          isLight ? 0.12 : 0.4,
                                        ),
                                        blurRadius: h * 0.04,
                                        offset: Offset(0, h * 0.015),
                                      ),
                                      BoxShadow(
                                        color: AppColors.teal.withOpacity(0.1),
                                        blurRadius: h * 0.06,
                                        spreadRadius: h * 0.005,
                                      ),
                                    ],
                                  ),
                                  child: Padding(
                                    padding: EdgeInsets.all(h * 0.015),
                                    child: Image.asset(
                                      'assets/logo/shoofha_icon.png',
                                      fit: BoxFit.contain,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),

                          SizedBox(height: h * 0.03),
                          _stag(
                            0,
                            total,
                            child: Text(
                              'اختر اهتماماتك',
                              style: theme.textTheme.headlineMedium?.copyWith(
                                fontWeight: FontWeight.w900,
                                letterSpacing: -0.5,
                              ),
                            ),
                          ),
                          SizedBox(height: h * 0.006),
                          _stag(
                            0,
                            total,
                            child: Text(
                              'اختر $_min على الأقل عشان نخصص المحتوى لك',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: cs.onSurface.withOpacity(0.5),
                              ),
                            ),
                          ),
                          SizedBox(height: h * 0.008),
                          _stag(
                            0,
                            total,
                            child: Row(
                              children: [
                                Container(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: w * 0.025,
                                    vertical: h * 0.004,
                                  ),
                                  decoration: BoxDecoration(
                                    color: _selected.length >= _min
                                        ? AppColors.teal.withOpacity(0.12)
                                        : cs.error.withOpacity(0.08),
                                    borderRadius: BorderRadius.circular(
                                      h * 0.008,
                                    ),
                                  ),
                                  child: Text(
                                    '${_selected.length} / $_min',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: _selected.length >= _min
                                          ? AppColors.teal
                                          : cs.error,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                                SizedBox(width: w * 0.02),
                                Text(
                                  _selected.length >= _min
                                      ? 'ممتاز! اختر أكثر لو حابب'
                                      : 'اختر ${_min - _selected.length} كمان',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: cs.onSurface.withOpacity(0.45),
                                  ),
                                ),
                              ],
                            ),
                          ),

                          SizedBox(height: h * 0.025),

                          // التصنيفات
                          _stag(
                            1,
                            total,
                            child: SizedBox(
                              height: h * 0.055,
                              child: ListView.separated(
                                scrollDirection: Axis.horizontal,
                                itemCount: _cats.length,
                                separatorBuilder: (_, __) =>
                                    SizedBox(width: w * 0.02),
                                itemBuilder: (_, i) {
                                  final cat = _cats[i];
                                  final sel = cat.id == _selectedCatId;
                                  return GestureDetector(
                                    onTap: () {
                                      HapticFeedback.selectionClick();
                                      setState(() => _selectedCatId = cat.id);
                                      _chipsController.forward(from: 0.0);
                                    },
                                    child: AnimatedContainer(
                                      duration: const Duration(
                                        milliseconds: 200,
                                      ),
                                      padding: EdgeInsets.symmetric(
                                        horizontal: w * 0.035,
                                      ),
                                      decoration: BoxDecoration(
                                        color: sel
                                            ? AppColors.navy
                                            : (isLight
                                                  ? cs.surfaceContainerHighest
                                                        .withOpacity(0.4)
                                                  : cs.surfaceContainerHighest
                                                        .withOpacity(0.12)),
                                        borderRadius: BorderRadius.circular(
                                          h * 0.028,
                                        ),
                                        border: Border.all(
                                          color: sel
                                              ? AppColors.navy
                                              : cs.outline.withOpacity(0.1),
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            cat.icon,
                                            size: h * 0.02,
                                            color: sel
                                                ? Colors.white
                                                : cs.onSurface.withOpacity(0.6),
                                          ),
                                          SizedBox(width: w * 0.015),
                                          Text(
                                            cat.title,
                                            style: theme.textTheme.bodySmall
                                                ?.copyWith(
                                                  color: sel
                                                      ? Colors.white
                                                      : cs.onSurface
                                                            .withOpacity(0.7),
                                                  fontWeight: sel
                                                      ? FontWeight.w700
                                                      : FontWeight.w500,
                                                ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                          ),

                          SizedBox(height: h * 0.025),

                          // الـ Sub Interests
                          _stag(
                            2,
                            total,
                            child: Text(
                              _cat.title,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          SizedBox(height: h * 0.012),

                          FadeTransition(
                            opacity: CurvedAnimation(
                              parent: _chipsController,
                              curve: Curves.easeOut,
                            ),
                            child: Wrap(
                              spacing: w * 0.025,
                              runSpacing: h * 0.01,
                              children: _cat.subs.map((label) {
                                final sel = _selected.contains(label);
                                return GestureDetector(
                                  onTap: () {
                                    HapticFeedback.selectionClick();
                                    setState(() {
                                      sel
                                          ? _selected.remove(label)
                                          : _selected.add(label);
                                    });
                                  },
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 180),
                                    padding: EdgeInsets.symmetric(
                                      horizontal: w * 0.035,
                                      vertical: h * 0.011,
                                    ),
                                    decoration: BoxDecoration(
                                      color: sel
                                          ? AppColors.teal.withOpacity(
                                              isLight ? 0.12 : 0.18,
                                            )
                                          : (isLight
                                                ? cs.surfaceContainerHighest
                                                      .withOpacity(0.35)
                                                : cs.surfaceContainerHighest
                                                      .withOpacity(0.12)),
                                      borderRadius: BorderRadius.circular(
                                        h * 0.025,
                                      ),
                                      border: Border.all(
                                        color: sel
                                            ? AppColors.teal.withOpacity(0.7)
                                            : cs.outline.withOpacity(0.08),
                                      ),
                                    ),
                                    child: Text(
                                      label,
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            color: sel
                                                ? AppColors.teal
                                                : cs.onSurface.withOpacity(0.7),
                                            fontWeight: sel
                                                ? FontWeight.w700
                                                : FontWeight.w500,
                                          ),
                                    ),
                                  ),
                                );
                              }).toList(),
                            ),
                          ),

                          SizedBox(height: h * 0.03),
                        ],
                      ),
                    ),
                  ),

                  // الزر السفلي
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      w * 0.07,
                      0,
                      w * 0.07,
                      h * 0.025,
                    ),
                    child: _stag(
                      4,
                      total,
                      child: _SubmitBtn(
                        loading: _loading,
                        enabled: _canConfirm,
                        label: 'تأكيد',
                        onTap: _onConfirm,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // زر الرجوع
            Positioned(
              top: MediaQuery.paddingOf(context).top + h * 0.01,
              right: w * 0.04,
              child: FadeTransition(
                opacity: _logoOpacity,
                child: GestureDetector(
                  onTap: () {
                    final r = GoRouter.of(context);
                    r.canPop() ? r.pop() : r.go('/welcome');
                  },
                  child: Container(
                    padding: EdgeInsets.all(h * 0.01),
                    decoration: BoxDecoration(
                      color: cs.surface.withOpacity(isLight ? 0.7 : 0.2),
                      borderRadius: BorderRadius.circular(h * 0.012),
                      border: Border.all(color: cs.outline.withOpacity(0.1)),
                    ),
                    child: Icon(
                      Icons.arrow_back_ios_new_rounded,
                      size: h * 0.022,
                      color: cs.onSurface.withOpacity(0.7),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SubmitBtn extends StatefulWidget {
  final bool loading, enabled;
  final String label;
  final VoidCallback onTap;
  const _SubmitBtn({
    required this.loading,
    required this.enabled,
    required this.label,
    required this.onTap,
  });
  @override
  State<_SubmitBtn> createState() => _SubmitBtnState();
}

class _SubmitBtnState extends State<_SubmitBtn>
    with SingleTickerProviderStateMixin {
  double _scale = 1.0;
  late final AnimationController _shimmer;
  @override
  void initState() {
    super.initState();
    _shimmer = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2000),
    )..repeat();
  }

  @override
  void dispose() {
    _shimmer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final h = MediaQuery.sizeOf(context).height;
    final ok = widget.enabled && !widget.loading;
    return GestureDetector(
      onTapDown: ok ? (_) => setState(() => _scale = 0.96) : null,
      onTapUp: ok ? (_) => setState(() => _scale = 1.0) : null,
      onTapCancel: ok ? () => setState(() => _scale = 1.0) : null,
      onTap: ok
          ? () {
              HapticFeedback.mediumImpact();
              widget.onTap();
            }
          : null,
      child: AnimatedScale(
        scale: _scale,
        duration: const Duration(milliseconds: 100),
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 200),
          opacity: ok ? 1.0 : 0.5,
          child: Container(
            width: double.infinity,
            height: h * 0.065,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(h * 0.018),
              gradient: const LinearGradient(
                colors: [AppColors.navy, AppColors.purple],
                begin: Alignment.centerRight,
                end: Alignment.centerLeft,
              ),
              boxShadow: ok
                  ? [
                      BoxShadow(
                        color: AppColors.navy.withOpacity(0.3),
                        blurRadius: h * 0.025,
                        offset: Offset(0, h * 0.01),
                      ),
                    ]
                  : null,
            ),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: widget.loading
                  ? SizedBox(
                      key: const ValueKey('l'),
                      width: h * 0.028,
                      height: h * 0.028,
                      child: const CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2.5,
                      ),
                    )
                  : AnimatedBuilder(
                      key: const ValueKey('t'),
                      animation: _shimmer,
                      builder: (_, __) {
                        final sx = -1.0 + (_shimmer.value * 3.0);
                        return ShaderMask(
                          shaderCallback: (b) => LinearGradient(
                            begin: Alignment(sx, 0),
                            end: Alignment(sx + 1, 0),
                            colors: [
                              Colors.white,
                              Colors.white.withOpacity(0.6),
                              Colors.white,
                            ],
                            stops: const [0.0, 0.5, 1.0],
                          ).createShader(b),
                          blendMode: BlendMode.srcIn,
                          child: Text(
                            widget.label,
                            style: theme.textTheme.titleSmall?.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.5,
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BgPainter extends CustomPainter {
  final double progress;
  final Brightness brightness;
  _BgPainter({required this.progress, required this.brightness});
  @override
  void paint(Canvas canvas, Size size) {
    final isLight = brightness == Brightness.light;
    final w = size.width;
    final h = size.height;
    canvas.drawRect(
      Rect.fromLTWH(0, 0, w, h),
      Paint()..color = isLight ? Colors.white : const Color(0xFF050816),
    );
    final bx = w * (0.8 + sin(progress * pi) * 0.07);
    final by = h * (0.05 + sin(progress * pi * 0.6) * 0.03);
    canvas.drawCircle(
      Offset(bx, by),
      w * 0.4,
      Paint()
        ..shader =
            RadialGradient(
              colors: [
                AppColors.navy.withOpacity(isLight ? 0.05 : 0.1),
                Colors.transparent,
              ],
            ).createShader(
              Rect.fromCircle(center: Offset(bx, by), radius: w * 0.4),
            ),
    );
    final b2x = w * (0.15 + cos(progress * pi * 0.5) * 0.05);
    final b2y = h * (0.6 + sin(progress * pi * 0.3) * 0.04);
    canvas.drawCircle(
      Offset(b2x, b2y),
      w * 0.35,
      Paint()
        ..shader =
            RadialGradient(
              colors: [
                AppColors.teal.withOpacity(isLight ? 0.04 : 0.06),
                Colors.transparent,
              ],
            ).createShader(
              Rect.fromCircle(center: Offset(b2x, b2y), radius: w * 0.35),
            ),
    );
    final dp = Paint()
      ..color = AppColors.teal.withOpacity(isLight ? 0.06 : 0.04);
    final rng = Random(42);
    for (int i = 0; i < 5; i++)
      canvas.drawCircle(
        Offset(rng.nextDouble() * w, rng.nextDouble() * h * 0.3),
        w * (0.004 + rng.nextDouble() * 0.006),
        dp,
      );
  }

  @override
  bool shouldRepaint(covariant _BgPainter o) =>
      o.progress != progress || o.brightness != brightness;
}
