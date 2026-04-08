// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shoofha/core/theme/app_colors.dart';
import 'package:shoofha/features/home/presentation/screens/home_screen.dart';
import 'package:shoofha/features/explore/presentation/screens/explore_screen.dart';
import 'package:shoofha/features/offers/presentation/screens/top_offers_screen.dart';
import 'package:shoofha/features/cart/presentation/screens/cart_screen.dart';
import 'package:shoofha/features/profile/presentation/screens/profile_screen.dart';

class MainShellTabs {
  static final ValueNotifier<int> index = ValueNotifier<int>(0);
  static void setIndex(int value) {
    if (value < 0 || value > 4 || index.value == value) return;
    index.value = value;
  }

  static int get current => index.value;
  static void goHome() => setIndex(0);
  static void goExplore() => setIndex(1);
  static void goOffers() => setIndex(2);
  static void goCart() => setIndex(3);
  static void goProfile() => setIndex(4);
  static void goOrdersHub() => goProfile();
  static void goOrders() {}
}

class MainShell extends StatefulWidget {
  final int? initialIndex;
  const MainShell({super.key, this.initialIndex});
  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  late final List<Widget> _screens;
  final PageStorageBucket _bucket = PageStorageBucket();
  final ValueNotifier<int> _unread = ValueNotifier<int>(3);

  @override
  void initState() {
    super.initState();
    _screens = const [
      HomeScreen(),
      ExploreScreen(),
      TopOffersScreen(),
      CartScreen(),
      ProfileScreen(),
    ];
    if (widget.initialIndex != null)
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => MainShellTabs.setIndex(widget.initialIndex!),
      );
  }

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    final body = ValueListenableBuilder<int>(
      valueListenable: MainShellTabs.index,
      builder: (_, i, __) => PageStorage(
        bucket: _bucket,
        child: IndexedStack(index: i, children: _screens),
      ),
    );

    if (w >= 900) {
      return ValueListenableBuilder<int>(
        valueListenable: MainShellTabs.index,
        builder: (_, i, __) => Scaffold(
          body: Row(
            children: [
              NavigationRail(
                selectedIndex: i,
                onDestinationSelected: (j) {
                  HapticFeedback.selectionClick();
                  MainShellTabs.setIndex(j);
                },
                labelType: NavigationRailLabelType.all,
                extended: w >= 1200,
                destinations: const [
                  NavigationRailDestination(
                    icon: Icon(Icons.home_outlined),
                    selectedIcon: Icon(Icons.home),
                    label: Text('الرئيسية'),
                  ),
                  NavigationRailDestination(
                    icon: Icon(Icons.explore_outlined),
                    selectedIcon: Icon(Icons.explore),
                    label: Text('استكشاف'),
                  ),
                  NavigationRailDestination(
                    icon: Icon(Icons.local_offer_outlined),
                    selectedIcon: Icon(Icons.local_offer),
                    label: Text('العروض'),
                  ),
                  NavigationRailDestination(
                    icon: Icon(Icons.shopping_bag_outlined),
                    selectedIcon: Icon(Icons.shopping_bag),
                    label: Text('السلة'),
                  ),
                  NavigationRailDestination(
                    icon: Icon(Icons.person_outline),
                    selectedIcon: Icon(Icons.person),
                    label: Text('حسابي'),
                  ),
                ],
              ),
              const VerticalDivider(width: 1),
              Expanded(child: body),
            ],
          ),
        ),
      );
    }

    return ValueListenableBuilder<int>(
      valueListenable: MainShellTabs.index,
      builder: (_, i, __) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          body: body,
          bottomNavigationBar: _BottomNav(
            current: i,
            unread: _unread,
            onTap: (j) {
              HapticFeedback.selectionClick();
              MainShellTabs.setIndex(j);
            },
          ),
        ),
      ),
    );
  }
}

class _BottomNav extends StatelessWidget {
  final int current;
  final ValueNotifier<int> unread;
  final ValueChanged<int> onTap;
  const _BottomNav({
    required this.current,
    required this.unread,
    required this.onTap,
  });
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isLight = Theme.of(context).brightness == Brightness.light;
    final h = MediaQuery.sizeOf(context).height;
    final bottomPad = MediaQuery.paddingOf(context).bottom;
    final items = [
      (Icons.home_outlined, Icons.home_rounded, 'الرئيسية'),
      (Icons.explore_outlined, Icons.explore_rounded, 'استكشاف'),
      (Icons.local_offer_outlined, Icons.local_offer_rounded, 'العروض'),
      (Icons.shopping_bag_outlined, Icons.shopping_bag_rounded, 'السلة'),
      (Icons.person_outline_rounded, Icons.person_rounded, 'حسابي'),
    ];
    return Container(
      padding: EdgeInsets.only(bottom: bottomPad),
      decoration: BoxDecoration(
        color: isLight ? const Color(0xFF0D0D12) : const Color(0xFF08080E),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.3),
            blurRadius: 20,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SizedBox(
        height: h * 0.072,
        child: Row(
          children: List.generate(
            5,
            (i) => Expanded(
              child: _Tab(
                icon: items[i].$1,
                activeIcon: items[i].$2,
                label: items[i].$3,
                selected: current == i,
                showBadge: i == 4,
                unread: i == 4 ? unread : null,
                onTap: () => onTap(i),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Tab extends StatefulWidget {
  final IconData icon, activeIcon;
  final String label;
  final bool selected, showBadge;
  final ValueNotifier<int>? unread;
  final VoidCallback onTap;
  const _Tab({
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.selected,
    this.showBadge = false,
    this.unread,
    required this.onTap,
  });
  @override
  State<_Tab> createState() => _TabState();
}

class _TabState extends State<_Tab> with SingleTickerProviderStateMixin {
  late final AnimationController _bounce;
  late final Animation<double> _scale;
  @override
  void initState() {
    super.initState();
    _bounce = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 250),
    );
    _scale = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 1.0, end: 0.85), weight: 30),
      TweenSequenceItem(tween: Tween(begin: 0.85, end: 1.1), weight: 35),
      TweenSequenceItem(tween: Tween(begin: 1.1, end: 1.0), weight: 35),
    ]).animate(_bounce);
  }

  @override
  void didUpdateWidget(covariant _Tab old) {
    super.didUpdateWidget(old);
    if (widget.selected && !old.selected) _bounce.forward(from: 0.0);
  }

  @override
  void dispose() {
    _bounce.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final h = MediaQuery.sizeOf(context).height;
    final w = MediaQuery.sizeOf(context).width;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onTap,
      child: AnimatedBuilder(
        animation: _bounce,
        builder: (_, child) =>
            Transform.scale(scale: _scale.value, child: child),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 200),
                  transitionBuilder: (c, a) =>
                      ScaleTransition(scale: a, child: c),
                  child: Icon(
                    widget.selected ? widget.activeIcon : widget.icon,
                    key: ValueKey(widget.selected),
                    size: h * 0.026,
                    color: widget.selected
                        ? AppColors.teal
                        : Colors.white.withOpacity(0.4),
                  ),
                ),
                if (widget.showBadge && widget.unread != null)
                  ValueListenableBuilder<int>(
                    valueListenable: widget.unread!,
                    builder: (_, c, __) => c <= 0
                        ? const SizedBox.shrink()
                        : Positioned(
                            top: -h * 0.004,
                            right: -w * 0.02,
                            child: Container(
                              padding: EdgeInsets.symmetric(
                                horizontal: w * 0.012,
                                vertical: h * 0.002,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.orange,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                c > 99 ? '99+' : '$c',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800,
                                  fontSize: h * 0.01,
                                ),
                              ),
                            ),
                          ),
                  ),
              ],
            ),
            SizedBox(height: h * 0.004),
            AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeOutCubic,
              width: widget.selected ? w * 0.04 : 0,
              height: h * 0.0025,
              decoration: BoxDecoration(
                color: AppColors.teal,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            SizedBox(height: h * 0.003),
            Text(
              widget.label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: widget.selected
                    ? AppColors.teal
                    : Colors.white.withOpacity(0.35),
                fontWeight: widget.selected ? FontWeight.w700 : FontWeight.w500,
                fontSize: h * 0.012,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
