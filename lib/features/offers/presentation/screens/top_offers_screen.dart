// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shoofha/app/theme/app_theme.dart';
// ignore: unused_import
import 'package:shoofha/core/theme/app_colors.dart' hide AppColors;

enum OffersFilter { all, today, week, near, online }

class TopOffersScreen extends StatefulWidget {
  const TopOffersScreen({super.key});

  @override
  State<TopOffersScreen> createState() => _TopOffersScreenState();
}

class _TopOffersScreenState extends State<TopOffersScreen>
    with TickerProviderStateMixin {
  OffersFilter _selected = OffersFilter.all;

  late final AnimationController _headerController;
  late final Animation<double> _headerOpacity;
  late final Animation<Offset> _headerSlide;

  late final AnimationController _contentController;
  late final Animation<double> _contentOpacity;
  late final Animation<Offset> _contentSlide;

  static const _offers = [
    _Offer(
      id: 'o1',
      storeName: 'Coffee Mood',
      title: 'خصم 30% على المشروبات الباردة',
      tag: 'اليوم فقط',
      percentOff: 30,
      isToday: true,
      isOnline: false,
      distanceKm: 1.2,
      category: 'مطاعم وكافيهات',
      color: Color(0xFF3E2723),
    ),
    _Offer(
      id: 'o2',
      storeName: 'FitZone Gym',
      title: '3 شهور بسعر شهرين',
      tag: 'اشتراك جديد',
      percentOff: 33,
      isToday: false,
      isOnline: false,
      distanceKm: 3.5,
      category: 'رياضة وصحة',
      color: Color(0xFF1B5E20),
    ),
    _Offer(
      id: 'o3',
      storeName: 'Tech Corner',
      title: 'حتى 40% على الإكسسوارات',
      tag: 'إلكترونيات',
      percentOff: 40,
      isToday: false,
      isOnline: true,
      distanceKm: 5.4,
      category: 'إلكترونيات',
      color: Color(0xFF0D47A1),
    ),
    _Offer(
      id: 'o4',
      storeName: 'Rose Home',
      title: 'خصومات على الديكورات الجديدة',
      tag: 'جديد',
      percentOff: 25,
      isToday: false,
      isOnline: false,
      distanceKm: 2.1,
      category: 'ديكور منزلي',
      color: Color(0xFFB23A48),
    ),
    _Offer(
      id: 'o5',
      storeName: 'Style Hub',
      title: 'تخفيضات نهاية الموسم',
      tag: 'ملابس',
      percentOff: 50,
      isToday: true,
      isOnline: true,
      distanceKm: 2.5,
      category: 'موضة وأزياء',
      color: Color(0xFF880E4F),
    ),
    _Offer(
      id: 'o6',
      storeName: 'Sweet Touch',
      title: 'اشتري 2 واحصل على 1 مجاناً',
      tag: 'حلويات',
      percentOff: 33,
      isToday: false,
      isOnline: false,
      distanceKm: 1.5,
      category: 'حلويات',
      color: Color(0xFFE65100),
    ),
  ];

  List<_Offer> get _filteredOffers {
    switch (_selected) {
      case OffersFilter.all:
        return _offers;
      case OffersFilter.today:
        return _offers.where((o) => o.isToday).toList();
      case OffersFilter.week:
        return _offers.where((o) => !o.isToday).toList();
      case OffersFilter.near:
        final near = _offers.where((o) => o.distanceKm <= 3.0).toList();
        near.sort((a, b) => a.distanceKm.compareTo(b.distanceKm));
        return near;
      case OffersFilter.online:
        return _offers.where((o) => o.isOnline).toList();
    }
  }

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
    _headerSlide =
        Tween<Offset>(begin: const Offset(-0.04, 0), end: Offset.zero).animate(
          CurvedAnimation(
            parent: _headerController,
            curve: Curves.easeOutCubic,
          ),
        );

    _contentController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _contentOpacity = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _contentController, curve: Curves.easeOut),
    );
    _contentSlide =
        Tween<Offset>(begin: const Offset(0, 0.04), end: Offset.zero).animate(
          CurvedAnimation(
            parent: _contentController,
            curve: Curves.easeOutCubic,
          ),
        );

    _startEntrance();
  }

  Future<void> _startEntrance() async {
    await Future<void>.delayed(const Duration(milliseconds: 100));
    if (!mounted) return;
    _headerController.forward();
    await Future<void>.delayed(const Duration(milliseconds: 250));
    if (!mounted) return;
    _contentController.forward();
  }

  @override
  void dispose() {
    _headerController.dispose();
    _contentController.dispose();
    super.dispose();
  }

  void _toast(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(text),
        duration: const Duration(milliseconds: 1100),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    // ignore: unused_local_variable
    final isLight = theme.brightness == Brightness.light;
    final shoofhaTheme = theme.extension<ShoofhaTheme>();
    final size = MediaQuery.sizeOf(context);
    final w = size.width;
    final h = size.height;
    final px = w * 0.05;

    final results = _filteredOffers;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: cs.surface,
        body: SafeArea(
          child: Column(
            children: [
              // ====== الهيدر ======
              Padding(
                padding: EdgeInsets.fromLTRB(px, h * 0.02, px, 0),
                child: SlideTransition(
                  position: _headerSlide,
                  child: FadeTransition(
                    opacity: _headerOpacity,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'أقوى العروض',
                          style: theme.textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        SizedBox(height: h * 0.005),
                        Text(
                          'خصومات وعروض مختارة لك',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: cs.onSurface.withOpacity(0.5),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              SizedBox(height: h * 0.015),

              // ====== الفلاتر ======
              SizedBox(
                height: h * 0.042,
                child: FadeTransition(
                  opacity: _headerOpacity,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: EdgeInsets.symmetric(horizontal: px),
                    children: [
                      for (final f in [
                        (OffersFilter.all, 'الكل'),
                        (OffersFilter.today, 'اليوم'),
                        (OffersFilter.week, 'هالأسبوع'),
                        (OffersFilter.near, 'قريب'),
                        (OffersFilter.online, 'أونلاين'),
                      ])
                        Padding(
                          padding: EdgeInsetsDirectional.only(end: w * 0.02),
                          child: _FilterChip(
                            label: f.$2,
                            selected: _selected == f.$1,
                            onTap: () {
                              HapticFeedback.selectionClick();
                              setState(() => _selected = f.$1);
                            },
                          ),
                        ),
                    ],
                  ),
                ),
              ),

              SizedBox(height: h * 0.012),

              // ====== المحتوى ======
              Expanded(
                child: SlideTransition(
                  position: _contentSlide,
                  child: FadeTransition(
                    opacity: _contentOpacity,
                    child: results.isEmpty
                        ? _EmptyOffers()
                        : ListView(
                            padding: EdgeInsets.fromLTRB(
                              px,
                              h * 0.005,
                              px,
                              h * 0.03,
                            ),
                            children: [
                              // البانر
                              _HeroBanner(
                                gradient:
                                    shoofhaTheme?.primaryButtonGradient ??
                                    const LinearGradient(
                                      colors: [
                                        AppColors.navy,
                                        AppColors.purple,
                                      ],
                                    ),
                                onTap: () => _toast('قريباً: صفحة عروض اليوم'),
                              ),

                              SizedBox(height: h * 0.025),

                              // عروض مختارة
                              Row(
                                children: [
                                  Text(
                                    'عروض مختارة',
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  const Spacer(),
                                  Text(
                                    '${results.length} عرض',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: cs.onSurface.withOpacity(0.4),
                                    ),
                                  ),
                                ],
                              ),
                              SizedBox(height: h * 0.012),

                              ...results.map(
                                (offer) => Padding(
                                  padding: EdgeInsets.only(bottom: h * 0.012),
                                  child: _OfferCard(
                                    offer: offer,
                                    onTap: () =>
                                        _toast('فتح: ${offer.storeName}'),
                                  ),
                                ),
                              ),

                              SizedBox(height: h * 0.02),

                              // عروض حسب الفئة
                              Text(
                                'حسب الفئة',
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              SizedBox(height: h * 0.012),

                              _CategoryGrid(
                                onTap: (cat) => _toast('فئة: $cat'),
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

class _FilterChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final h = MediaQuery.sizeOf(context).height;
    final w = MediaQuery.sizeOf(context).width;

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: EdgeInsets.symmetric(
          horizontal: w * 0.04,
          vertical: h * 0.008,
        ),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(h * 0.02),
          color: selected ? cs.secondary : Colors.transparent,
          border: Border.all(
            color: selected ? cs.secondary : cs.outline.withOpacity(0.2),
          ),
        ),
        child: Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(
            color: selected ? Colors.white : cs.onSurface.withOpacity(0.7),
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ),
    );
  }
}

class _HeroBanner extends StatefulWidget {
  final Gradient gradient;
  final VoidCallback onTap;
  const _HeroBanner({required this.gradient, required this.onTap});

  @override
  State<_HeroBanner> createState() => _HeroBannerState();
}

class _HeroBannerState extends State<_HeroBanner> {
  double _scale = 1.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final h = MediaQuery.sizeOf(context).height;
    final w = MediaQuery.sizeOf(context).width;

    return GestureDetector(
      onTapDown: (_) => setState(() => _scale = 0.97),
      onTapUp: (_) => setState(() => _scale = 1.0),
      onTapCancel: () => setState(() => _scale = 1.0),
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _scale,
        duration: const Duration(milliseconds: 120),
        child: Container(
          width: double.infinity,
          padding: EdgeInsets.all(w * 0.05),
          decoration: BoxDecoration(
            gradient: widget.gradient,
            borderRadius: BorderRadius.circular(h * 0.022),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.local_fire_department_rounded,
                    color: AppColors.orange,
                    size: h * 0.03,
                  ),
                  SizedBox(width: w * 0.02),
                  Text(
                    'عروض اليوم',
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
              SizedBox(height: h * 0.008),
              Text(
                'خصومات حصرية تنتهي الليلة — لا تفوّتها!',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: Colors.white.withOpacity(0.8),
                ),
              ),
              SizedBox(height: h * 0.015),
              Container(
                padding: EdgeInsets.symmetric(
                  horizontal: w * 0.04,
                  vertical: h * 0.008,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(h * 0.012),
                  border: Border.all(color: Colors.white.withOpacity(0.2)),
                ),
                child: Text(
                  'شوف العروض',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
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

class _OfferCard extends StatefulWidget {
  final _Offer offer;
  final VoidCallback onTap;
  const _OfferCard({required this.offer, required this.onTap});

  @override
  State<_OfferCard> createState() => _OfferCardState();
}

class _OfferCardState extends State<_OfferCard> {
  double _scale = 1.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isLight = theme.brightness == Brightness.light;
    final h = MediaQuery.sizeOf(context).height;
    final w = MediaQuery.sizeOf(context).width;
    final offer = widget.offer;

    return GestureDetector(
      onTapDown: (_) => setState(() => _scale = 0.98),
      onTapUp: (_) => setState(() => _scale = 1.0),
      onTapCancel: () => setState(() => _scale = 1.0),
      onTap: () {
        HapticFeedback.selectionClick();
        widget.onTap();
      },
      child: AnimatedScale(
        scale: _scale,
        duration: const Duration(milliseconds: 100),
        child: Container(
          padding: EdgeInsets.all(w * 0.035),
          decoration: BoxDecoration(
            color: isLight
                ? theme.cardColor
                : cs.surfaceContainerHighest.withOpacity(0.1),
            borderRadius: BorderRadius.circular(h * 0.018),
            border: Border.all(color: cs.outline.withOpacity(0.08)),
          ),
          child: Row(
            children: [
              // نسبة الخصم
              Container(
                width: h * 0.065,
                height: h * 0.065,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      offer.color.withOpacity(0.9),
                      offer.color.withOpacity(0.6),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(h * 0.016),
                ),
                alignment: Alignment.center,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      '${offer.percentOff}%',
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                        height: 1,
                      ),
                    ),
                    Text(
                      'خصم',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: Colors.white.withOpacity(0.85),
                        fontSize: h * 0.012,
                      ),
                    ),
                  ],
                ),
              ),

              SizedBox(width: w * 0.03),

              // المعلومات
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            offer.storeName,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: w * 0.02,
                            vertical: h * 0.003,
                          ),
                          decoration: BoxDecoration(
                            color: offer.isToday
                                ? AppColors.orange.withOpacity(0.12)
                                : cs.secondary.withOpacity(0.1),
                            borderRadius: BorderRadius.circular(h * 0.008),
                          ),
                          child: Text(
                            offer.tag,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: offer.isToday
                                  ? AppColors.orange
                                  : cs.secondary,
                              fontWeight: FontWeight.w700,
                              fontSize: h * 0.012,
                            ),
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: h * 0.004),
                    Text(
                      offer.title,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: cs.onSurface.withOpacity(0.6),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    SizedBox(height: h * 0.005),
                    Row(
                      children: [
                        Icon(
                          Icons.location_on_outlined,
                          size: h * 0.016,
                          color: cs.secondary,
                        ),
                        SizedBox(width: w * 0.008),
                        Text(
                          offer.isOnline
                              ? 'أونلاين'
                              : '${offer.distanceKm.toStringAsFixed(1)} كم',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: cs.onSurface.withOpacity(0.5),
                            fontSize: h * 0.013,
                          ),
                        ),
                      ],
                    ),
                  ],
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
      ),
    );
  }
}

class _CategoryGrid extends StatelessWidget {
  final ValueChanged<String> onTap;
  const _CategoryGrid({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // ignore: unused_local_variable
    final cs = theme.colorScheme;
    final h = MediaQuery.sizeOf(context).height;
    final w = MediaQuery.sizeOf(context).width;

    final cats = [
      (
        'مطاعم وكافيهات',
        'حتى 25%',
        Icons.restaurant_menu,
        const [AppColors.navy, AppColors.purple],
      ),
      (
        'موضة وأزياء',
        'حتى 50%',
        Icons.checkroom_outlined,
        [AppColors.teal, AppColors.purple.withOpacity(0.8)],
      ),
      (
        'إلكترونيات',
        'حتى 40%',
        Icons.devices_other,
        const [Color(0xFF0D47A1), AppColors.teal],
      ),
      (
        'جمال وعناية',
        'حتى 30%',
        Icons.brush_outlined,
        const [AppColors.purple, Color(0xFF880E4F)],
      ),
    ];

    return GridView.builder(
      physics: const NeverScrollableScrollPhysics(),
      shrinkWrap: true,
      itemCount: cats.length,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: w >= 900 ? 3 : 2,
        crossAxisSpacing: w * 0.025,
        mainAxisSpacing: h * 0.012,
        childAspectRatio: 1.4,
      ),
      itemBuilder: (_, i) {
        final (title, discount, icon, colors) = cats[i];
        return GestureDetector(
          onTap: () => onTap(title),
          child: Container(
            padding: EdgeInsets.all(w * 0.035),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: colors,
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(h * 0.018),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  icon,
                  color: Colors.white.withOpacity(0.85),
                  size: h * 0.028,
                ),
                const Spacer(),
                Text(
                  title,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                SizedBox(height: h * 0.003),
                Text(
                  discount,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: Colors.white.withOpacity(0.75),
                    fontSize: h * 0.012,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _EmptyOffers extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final h = MediaQuery.sizeOf(context).height;

    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.local_offer_outlined,
            size: h * 0.06,
            color: cs.onSurface.withOpacity(0.2),
          ),
          SizedBox(height: h * 0.015),
          Text(
            'ما في عروض حالياً',
            style: theme.textTheme.bodyLarge?.copyWith(
              fontWeight: FontWeight.w700,
              color: cs.onSurface.withOpacity(0.5),
            ),
          ),
          SizedBox(height: h * 0.008),
          Text(
            'جرب فلتر ثاني',
            style: theme.textTheme.bodySmall?.copyWith(
              color: cs.onSurface.withOpacity(0.35),
            ),
          ),
        ],
      ),
    );
  }
}

class _Offer {
  final String id, storeName, title, tag, category;
  final int percentOff;
  final bool isToday, isOnline;
  final double distanceKm;
  final Color color;

  const _Offer({
    required this.id,
    required this.storeName,
    required this.title,
    required this.tag,
    required this.percentOff,
    required this.isToday,
    required this.isOnline,
    required this.distanceKm,
    required this.category,
    required this.color,
  });
}
