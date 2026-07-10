import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:shoofha/core/responsive/responsive.dart';
import 'package:shoofha/core/theme/app_colors.dart';
import 'package:shoofha/core/widgets/empty_state.dart';
import 'package:shoofha/features/main_shell/presentation/main_shell.dart';

// ✅ Real stores + favorites provider
import 'package:shoofha/core/api/store_api.dart';
import 'package:shoofha/features/store/domain/store_models.dart';
import 'package:shoofha/features/social/application/reactions_controller.dart';
import 'package:shoofha/core/localization/app_localizations.dart';

class FavoritesScreen extends ConsumerStatefulWidget {
  const FavoritesScreen({super.key});

  @override
  ConsumerState<FavoritesScreen> createState() => _FavoritesScreenState();
}

class _FavoritesScreenState extends ConsumerState<FavoritesScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  String _query = '';

  // Real followed stores fetched from the backend. The old code filtered
  // the local mock `kStores` list against `favoriteStoreIds`, which never
  // matched real backend store UUIDs — so following any real store left
  // the favorites tab empty. This holds the actual server-side list.
  List<StoreModel> _followedStores = const [];
  bool _loadingFollowed = true;

  @override
  void initState() {
    super.initState();
    // Down to 1 tab — only "Stores" is wired to real data. The other two
    // (Offers / Products) were `_dummyOffers` / `_dummyProducts` mock
    // lists that would have shipped fake data to users. Hidden until a
    // real wishlist API exists for products and an offers feed lands.
    _tabController = TabController(length: 1, vsync: this);
    _loadFollowed();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadFollowed() async {
    try {
      final res = await StoreApi.getMyFollowing();
      final list = (res['stores'] as List? ?? []).cast<dynamic>();
      if (!mounted) return;
      setState(() {
        _followedStores = list
            .map((s) => StoreModel.fromApi(s as Map<String, dynamic>))
            .toList();
        _loadingFollowed = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingFollowed = false);
    }
  }

  void _safeBack(BuildContext context) {
    final router = GoRouter.of(context);
    if (router.canPop()) {
      router.pop();
      return;
    }
    MainShellTabs.goProfile();
    context.go('/app');
  }

  @override
  Widget build(BuildContext context) {
    final w = Responsive.width(context);
    final h = Responsive.height(context);
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    // Watch the IDs so a follow/unfollow elsewhere triggers a refetch and
    // the visible list keeps in sync. The actual store objects come from
    // the backend (see `_loadFollowed`) — `kStores` was mock data that
    // never matched real UUIDs.
    final favoriteStoreIds = ref.watch(
      reactionsControllerProvider.select((s) => s.favoriteStoreIds),
    );

    // If the backend list is shorter than the optimistic local set, the
    // user just unfollowed something and we need a refresh — but only
    // if we're not already loading. (Re-watching IDs triggers rebuild.)
    if (!_loadingFollowed &&
        favoriteStoreIds.length != _followedStores.length) {
      // Schedule out of build to avoid setState-in-build warning.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _loadFollowed();
      });
    }

    final favStores = _followedStores;

    bool matches(String text) {
      final q = _query.trim().toLowerCase();
      if (q.isEmpty) return true;
      return text.toLowerCase().contains(q);
    }

    final filteredStores = favStores.where((s) {
      return matches(s.name) || matches(s.category);
    }).toList();

    return Directionality(
      textDirection: AppLocalizations.of(context).isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        backgroundColor: theme.scaffoldBackgroundColor,
        body: SafeArea(
          child: Column(
            children: [
              _FavoritesHeader(
                title: AppLocalizations.of(context).tr('favorites'),
                subtitle: AppLocalizations.of(context).tr('favorites_subtitle'),
                onBack: () => _safeBack(context),
              ),

              Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: w * 0.06,
                  vertical: h * 0.014,
                ),
                child: _SearchBar(
                  hintText: AppLocalizations.of(context).tr('search_favorites'),
                  onChanged: (v) => setState(() => _query = v),
                ),
              ),

              Padding(
                padding: EdgeInsets.symmetric(horizontal: w * 0.06),
                child: Container(
                  decoration: BoxDecoration(
                    color: theme.cardColor,
                    borderRadius: BorderRadius.circular(h * 0.020),
                    border: Border.all(color: cs.outline.withValues(alpha: 0.18)),
                  ),
                  child: TabBar(
                    controller: _tabController,
                    dividerColor: Colors.transparent,
                    indicatorSize: TabBarIndicatorSize.tab,
                    indicator: BoxDecoration(
                      color: cs.secondary.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(h * 0.018),
                    ),
                    labelStyle: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                    unselectedLabelStyle: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                    tabs: [
                      // Offers + Products tabs hidden until real wishlist
                      // / offers APIs exist (see TabController length=1).
                      Tab(text: AppLocalizations.of(context).tr('followed_stores_tab')),
                    ],
                  ),
                ),
              ),

              SizedBox(height: h * 0.012),

              Expanded(
                child: TabBarView(
                  controller: _tabController,
                  children: [
                    // Stores is the only tab now — see TabController length=1
                    // comment above. Offers + Products tab content removed
                    // because both were powered by mock data.

                    // ===== Stores (✅ حقيقي) =====
                    // Pull-to-refresh re-hits /stores/me/following so a
                    // follow/unfollow done elsewhere shows up immediately
                    // when the user comes back to this tab.
                    RefreshIndicator(
                      color: AppColors.teal,
                      onRefresh: _loadFollowed,
                      child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: w * 0.06,
                        vertical: h * 0.010,
                      ),
                      child: filteredStores.isEmpty
                          ? ListView(
                              physics: const AlwaysScrollableScrollPhysics(),
                              children: [
                                SizedBox(height: h * 0.06),
                                ShoofhaEmptyState.favorites(),
                              ],
                            )
                          : ListView.separated(
                              physics: const AlwaysScrollableScrollPhysics(),
                              itemCount: filteredStores.length,
                              separatorBuilder: (_, index) =>
                                  SizedBox(height: h * 0.012),
                              itemBuilder: (context, index) {
                                final store = filteredStores[index];
                                return _StoreTile(store: store);
                              },
                            ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FavoritesHeader extends StatelessWidget {
  final String title;
  final String subtitle;
  final VoidCallback onBack;

  const _FavoritesHeader({
    required this.title,
    required this.subtitle,
    required this.onBack,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final size = MediaQuery.sizeOf(context);
    final w = size.width;
    final h = size.height;

    final headerHeight = h * 0.18;

    return Container(
      height: headerHeight,
      width: double.infinity,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [AppColors.navy, AppColors.purple],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: w * 0.06, vertical: h * 0.02),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _BackButton(onPressed: onBack),
                Icon(
                  Icons.favorite_rounded,
                  color: Colors.white.withValues(alpha: 0.92),
                  size: h * 0.032,
                ),
              ],
            ),
            const Spacer(),
            Text(
              title,
              style: theme.textTheme.titleLarge?.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.w800,
                fontSize: h * 0.030,
              ),
            ),
            SizedBox(height: h * 0.006),
            Text(
              subtitle,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: Colors.white.withValues(alpha: 0.86),
                height: 1.35,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BackButton extends StatelessWidget {
  final VoidCallback onPressed;

  const _BackButton({required this.onPressed});

  @override
  Widget build(BuildContext context) {
    final h = MediaQuery.sizeOf(context).height;

    return Container(
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: .15),
        borderRadius: BorderRadius.circular(h * 0.014),
      ),
      child: IconButton(
        icon: const Icon(Icons.arrow_back_ios_new, color: Colors.white),
        onPressed: onPressed,
      ),
    );
  }
}

class _SearchBar extends StatelessWidget {
  final String hintText;
  final ValueChanged<String> onChanged;

  const _SearchBar({required this.hintText, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final w = Responsive.width(context);
    final h = Responsive.height(context);
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Container(
      padding: EdgeInsets.symmetric(horizontal: w * 0.03, vertical: h * 0.006),
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(h * 0.02),
        border: Border.all(color: cs.outline.withValues(alpha: 0.22)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 
              theme.brightness == Brightness.light ? 0.03 : 0.18,
            ),
            blurRadius: h * 0.014,
            offset: Offset(0, h * 0.006),
          ),
        ],
      ),
      child: Row(
        children: [
          Icon(Icons.search, color: theme.hintColor),
          SizedBox(width: w * 0.02),
          Expanded(
            child: TextField(
              onChanged: onChanged,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: hintText,
                border: InputBorder.none,
                isDense: true,
              ),
            ),
          ),
          SizedBox(width: w * 0.01),
          Icon(Icons.tune_rounded, color: theme.hintColor),
        ],
      ),
    );
  }
}



// ======================= Stores (✅ حقيقي) =======================

class _StoreTile extends StatelessWidget {
  final StoreModel store;

  const _StoreTile({required this.store});

  @override
  Widget build(BuildContext context) {
    final w = Responsive.width(context);
    final cs = Theme.of(context).colorScheme;

    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => context.pushNamed('store', pathParameters: {'id': store.id}),
      child: Ink(
        padding: EdgeInsets.all(w * 0.03),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          color: cs.surface,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          children: [
            CircleAvatar(
              radius: w * 0.055,
              child: Text(
                store.name.isNotEmpty ? store.name.characters.first : '?',
                style: TextStyle(
                  fontSize: w * 0.05,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            SizedBox(width: w * 0.03),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    store.name,
                    style: TextStyle(
                      fontSize: w * 0.038,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  SizedBox(height: w * 0.005),
                  Row(
                    children: [
                      Text(
                        store.category,
                        style: TextStyle(
                          fontSize: w * 0.032,
                          color: cs.onSurface.withValues(alpha: 0.7),
                        ),
                      ),
                      // Only render the distance chip when we actually have a
                      // meaningful value (> 0 km). Avoids the misleading
                      // "0.0 كم" placeholder before the user's GPS fix lands
                      // or when the store has no coordinates on record.
                      if (store.distanceKm > 0.0) ...[
                        SizedBox(width: w * 0.02),
                        Icon(
                          Icons.location_on_outlined,
                          size: w * 0.04,
                          color: cs.onSurface.withValues(alpha: 0.7),
                        ),
                        Text(
                          '${store.distanceKm.toStringAsFixed(1)} كم',
                          style: TextStyle(
                            fontSize: w * 0.032,
                            color: cs.onSurface.withValues(alpha: 0.7),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
