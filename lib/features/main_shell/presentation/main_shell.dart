import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shoofha/core/localization/app_localizations.dart';
import 'package:shoofha/core/theme/design_system.dart';
import 'package:shoofha/features/accounts/presentation/widgets/account_switcher_sheet.dart';
import 'package:shoofha/features/auth/application/auth_notifier.dart';
import 'package:shoofha/features/cart/application/cart_controller.dart';
import 'package:shoofha/features/cart/presentation/screens/cart_screen.dart';
import 'package:shoofha/features/explore/presentation/screens/explore_screen.dart';
import 'package:shoofha/features/home/presentation/screens/home_screen.dart';
import 'package:shoofha/features/merchant/presentation/screens/merchant_dashboard_screen.dart';
import 'package:shoofha/features/merchant/presentation/screens/merchant_orders_screen.dart';
import 'package:shoofha/features/messages/application/messages_controller.dart';
import 'package:shoofha/features/messages/presentation/screens/messages_inbox_screen.dart';
import 'package:shoofha/features/offers/presentation/screens/top_offers_screen.dart';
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

class MainShell extends ConsumerStatefulWidget {
  final int? initialIndex;
  const MainShell({super.key, this.initialIndex});
  @override
  ConsumerState<MainShell> createState() => _MainShellState();
}

class _MainShellState extends ConsumerState<MainShell> {
  late final List<Widget> _screens;
  late final bool _isMerchant;
  final PageStorageBucket _bucket = PageStorageBucket();

  @override
  void initState() {
    super.initState();
    _isMerchant = authNotifier.user?.isMerchant == true;

    _screens = _isMerchant
        ? const [
            MerchantDashboardScreen(),
            ExploreScreen(),
            MerchantOrdersScreen(),
            MessagesInboxScreen(),
            ProfileScreen(),
          ]
        : const [
            HomeScreen(),
            ExploreScreen(),
            TopOffersScreen(),
            CartScreen(),
            ProfileScreen(),
          ];

    if (widget.initialIndex != null) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => MainShellTabs.setIndex(widget.initialIndex!),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    final unreadCount = ref.watch(messagesControllerProvider).conversations.fold<int>(0, (sum, c) => sum + c.unreadCount);
    final cartItemCount = ref.watch(cartControllerProvider).items.fold<int>(0, (sum, item) => sum + item.quantity);

    final body = ValueListenableBuilder<int>(
      valueListenable: MainShellTabs.index,
      builder: (_, i, _) => PageStorage(
        bucket: _bucket,
        child: IndexedStack(index: i, children: _screens),
      ),
    );

    if (w >= 900) {
      return ValueListenableBuilder<int>(
        valueListenable: MainShellTabs.index,
        builder: (_, i, _) => Scaffold(
          backgroundColor: DesignSystem.backgroundDeepVelvet,
          body: Row(
            children: [
              NavigationRail(
                selectedIndex: i,
                onDestinationSelected: (j) {
                  HapticFeedback.selectionClick();
                  MainShellTabs.setIndex(j);
                },
                backgroundColor: DesignSystem.backgroundDeepVelvet,
                labelType: NavigationRailLabelType.all,
                extended: w >= 1200,
                destinations: [
                  NavigationRailDestination(
                    icon: const Icon(Icons.home_outlined, color: Colors.white60),
                    selectedIcon: const Icon(Icons.home, color: AppColors.teal),
                    label: Text(AppLocalizations.of(context).tr('home'), style: const TextStyle(color: Colors.white70, fontFamily: 'Cairo')),
                  ),
                  NavigationRailDestination(
                    icon: const Icon(Icons.explore_outlined, color: Colors.white60),
                    selectedIcon: const Icon(Icons.explore, color: AppColors.teal),
                    label: Text(AppLocalizations.of(context).tr('explore'), style: const TextStyle(color: Colors.white70, fontFamily: 'Cairo')),
                  ),
                  NavigationRailDestination(
                    icon: const Icon(Icons.local_offer_outlined, color: Colors.white60),
                    selectedIcon: const Icon(Icons.local_offer, color: AppColors.teal),
                    label: Text(AppLocalizations.of(context).tr('offers'), style: const TextStyle(color: Colors.white70, fontFamily: 'Cairo')),
                  ),
                  NavigationRailDestination(
                    icon: const Icon(Icons.shopping_bag_outlined, color: Colors.white60),
                    selectedIcon: const Icon(Icons.shopping_bag, color: AppColors.teal),
                    label: Text(AppLocalizations.of(context).tr('cart'), style: const TextStyle(color: Colors.white70, fontFamily: 'Cairo')),
                  ),
                  NavigationRailDestination(
                    icon: const Icon(Icons.person_outline, color: Colors.white60),
                    selectedIcon: const Icon(Icons.person, color: AppColors.teal),
                    label: Text(AppLocalizations.of(context).tr('profile'), style: const TextStyle(color: Colors.white70, fontFamily: 'Cairo')),
                  ),
                ],
              ),
              const VerticalDivider(width: 1, color: Colors.white10),
              Expanded(child: body),
            ],
          ),
        ),
      );
    }

    return ValueListenableBuilder<int>(
      valueListenable: MainShellTabs.index,
      builder: (_, i, _) => Directionality(
        textDirection: AppLocalizations.of(context).isArabic ? TextDirection.rtl : TextDirection.ltr,
        child: Scaffold(
          extendBody: true,
          backgroundColor: DesignSystem.backgroundDeepVelvet,
          body: body,
          bottomNavigationBar: _BottomNav(
            current: i,
            unread: unreadCount,
            cartCount: cartItemCount,
            isMerchant: _isMerchant,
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
  final int unread;
  final int cartCount;
  final ValueChanged<int> onTap;
  final bool isMerchant;

  const _BottomNav({
    required this.current,
    required this.unread,
    required this.cartCount,
    required this.onTap,
    this.isMerchant = false,
  });

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final bottomPad = MediaQuery.paddingOf(context).bottom;
    final isLight = Theme.of(context).brightness == Brightness.light;

    final items = isMerchant
        ? [
            (Icons.dashboard_outlined, Icons.dashboard_rounded, t.tr('dashboard')),
            (Icons.explore_outlined, Icons.explore_rounded, t.tr('explore')),
            (Icons.receipt_long_outlined, Icons.receipt_long_rounded, t.tr('orders')),
            (Icons.chat_bubble_outline_rounded, Icons.chat_bubble_rounded, t.tr('messages')),
            (Icons.person_outline_rounded, Icons.person_rounded, t.tr('profile')),
          ]
        : [
            (Icons.home_outlined, Icons.home_rounded, t.tr('home')),
            (Icons.explore_outlined, Icons.explore_rounded, t.tr('explore')),
            (Icons.local_offer_outlined, Icons.local_offer_rounded, t.tr('offers')),
            (Icons.shopping_bag_outlined, Icons.shopping_bag_rounded, t.tr('cart')),
            (Icons.person_outline_rounded, Icons.person_rounded, t.tr('profile')),
          ];

    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 0, 16, bottomPad > 0 ? bottomPad * 0.35 : 12),
        child: Container(
          height: 64,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            boxShadow: isLight
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.08),
                      blurRadius: 20,
                      offset: const Offset(0, 8),
                    ),
                  ]
                : null,
          ),
          child: GlassContainer(
            borderRadius: BorderRadius.circular(22),
            blur: 24,
            opacity: isLight ? 0.88 : 0.08,
            color: isLight ? Colors.white : Colors.white,
            border: Border.all(
              color: isLight
                  ? AppColors.navy.withValues(alpha: 0.12)
                  : Colors.white.withValues(alpha: 0.1),
              width: isLight ? 1.5 : 1.2,
            ),
            child: LayoutBuilder(
              builder: (ctx, constraints) {
                final tabWidth = constraints.maxWidth / 5;

                return Stack(
                  children: [
                    // Animated sliding selection background indicator.
                    // The sibling Row reverses its children under RTL (tab 0
                    // sits at the far right), so the indicator must sit at the
                    // mirrored physical slot to line up with the active tab.
                    // A directional `start` resolved to the wrong edge here and
                    // left the pill under the opposite tab, so compute the
                    // physical `left` slot explicitly from the text direction.
                    AnimatedPositioned(
                      duration: AppMotion.duration(context, AppMotion.fast),
                      curve: AppMotion.curveStandard,
                      top: 4,
                      bottom: 4,
                      left: tabWidth *
                          (Directionality.of(context) == TextDirection.rtl
                              ? (items.length - 1 - current)
                              : current),
                      width: tabWidth,
                      child: Container(
                        decoration: BoxDecoration(
                          color: AppColors.teal.withValues(alpha: isLight ? 0.12 : 0.18),
                          borderRadius: BorderRadius.circular(18),
                        ),
                      ),
                    ),
                    Row(
                      children: List.generate(
                        5,
                        (i) {
                          final isTargetTab = i == 3;
                          final numberToDisplay = isMerchant ? unread : cartCount;

                          return Expanded(
                            child: _Tab(
                              icon: items[i].$1,
                              activeIcon: items[i].$2,
                              label: items[i].$3,
                              selected: current == i,
                              showBadge: isTargetTab,
                              unread: isTargetTab ? numberToDisplay : 0,
                              isLight: isLight,
                              onTap: () => onTap(i),
                              onLongPress: i == 4 ? () => showAccountSwitcherSheet(context) : null,
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                );
              },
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
  final int unread;
  final bool isLight;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  const _Tab({
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.selected,
    this.showBadge = false,
    this.unread = 0,
    required this.isLight,
    required this.onTap,
    this.onLongPress,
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
      duration: AppMotion.fast,
    );
    _scale = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 1.0, end: 0.88), weight: 30),
      TweenSequenceItem(tween: Tween(begin: 0.88, end: 1.08), weight: 35),
      TweenSequenceItem(tween: Tween(begin: 1.08, end: 1.0), weight: 35),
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
    final unselectedColor = widget.isLight ? Colors.black45 : Colors.white38;

    return Semantics(
      button: true,
      selected: widget.selected,
      label: widget.label,
      child: Tooltip(
        message: widget.onLongPress != null ? '${widget.label} (اضغط مطولاً للتبديل بين الحسابات)' : widget.label,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          onLongPress: widget.onLongPress,
          child: AnimatedBuilder(
            animation: _bounce,
            builder: (_, child) => Transform.scale(scale: _scale.value, child: child),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    AnimatedSwitcher(
                      duration: AppMotion.duration(context, AppMotion.fast),
                      transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
                      child: Icon(
                        widget.selected ? widget.activeIcon : widget.icon,
                        key: ValueKey(widget.selected),
                        size: 22,
                        color: widget.selected ? AppColors.teal : unselectedColor,
                      ),
                    ),
                    if (widget.showBadge && widget.unread > 0)
                      PositionedDirectional(
                        top: -5,
                        end: -8,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                          decoration: BoxDecoration(
                            color: AppColors.orange,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            widget.unread > 99 ? '99+' : '${widget.unread}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w900,
                              fontSize: 9,
                              fontFamily: 'Cairo',
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: widget.selected ? AppColors.teal : unselectedColor,
                    fontWeight: widget.selected ? FontWeight.w800 : FontWeight.w500,
                    fontSize: 10,
                    fontFamily: 'Cairo',
                    height: 1.2,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
