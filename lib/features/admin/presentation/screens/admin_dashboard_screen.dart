import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shoofha/core/api/admin_api.dart';
import 'package:shoofha/core/theme/app_colors.dart';
import 'package:shoofha/core/utils/time_format.dart';
import 'package:shoofha/core/api/upload_api.dart';
import 'package:shoofha/core/widgets/empty_state.dart';
import 'package:shoofha/core/widgets/premium_snackbar.dart';
import 'package:shoofha/core/widgets/shimmer_loading.dart';
import 'package:shoofha/features/auth/application/auth_notifier.dart';
import 'package:shoofha/core/localization/app_localizations.dart';

// =============================================================================
// Admin Dashboard Screen
// =============================================================================

class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen>
    with TickerProviderStateMixin {
  int _currentTab = 0;

  late final AnimationController _staggerController;

  @override
  void initState() {
    super.initState();
    _staggerController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..forward();
  }

  @override
  void dispose() {
    _staggerController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final h = MediaQuery.sizeOf(context).height;
    final bottomPad = MediaQuery.paddingOf(context).bottom;

    return Directionality(
      textDirection: AppLocalizations.of(context).isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        backgroundColor: AppColors.greyLight,
        appBar: AppBar(
          backgroundColor: AppColors.navy,
          foregroundColor: Colors.white,
          elevation: 0,
          centerTitle: true,
          title: Text(
            AppLocalizations.of(context).tr('admin_dashboard_title'),
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: h * 0.022,
            ),
          ),
          actions: [
            IconButton(
              icon: const Icon(Icons.logout_rounded),
              onPressed: () async {
                await authNotifier.logOut();
              },
            ),
          ],
        ),
        body: IndexedStack(
          index: _currentTab,
          children: [
            _DashboardStatsTab(staggerController: _staggerController),
            const _StoresTab(),
            const _VerificationsTab(),
            const _UsersTab(),
            const _ActivityTab(),
          ],
        ),
        bottomNavigationBar: Container(
          padding: EdgeInsets.only(bottom: bottomPad),
          decoration: BoxDecoration(
            color: Colors.white,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.08),
                blurRadius: 12,
                offset: const Offset(0, -2),
              ),
            ],
          ),
          child: SizedBox(
            height: h * 0.072,
            child: Row(
              children: [
                _buildNavItem(0, Icons.dashboard_outlined, Icons.dashboard_rounded, AppLocalizations.of(context).tr('admin_nav_home')),
                _buildNavItem(1, Icons.storefront_outlined, Icons.storefront_rounded, AppLocalizations.of(context).tr('admin_nav_stores')),
                _buildNavItem(2, Icons.verified_outlined, Icons.verified_rounded, AppLocalizations.of(context).tr('admin_nav_verifications')),
                _buildNavItem(3, Icons.people_outline_rounded, Icons.people_rounded, AppLocalizations.of(context).tr('admin_nav_users')),
                _buildNavItem(4, Icons.timeline_rounded, Icons.timeline_rounded, AppLocalizations.of(context).tr('admin_nav_activity')),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildNavItem(int index, IconData icon, IconData activeIcon, String label) {
    final h = MediaQuery.sizeOf(context).height;
    final selected = _currentTab == index;

    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          HapticFeedback.selectionClick();
          setState(() => _currentTab = index);
        },
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              selected ? activeIcon : icon,
              size: h * 0.026,
              color: selected ? AppColors.navy : AppColors.greyText,
            ),
            SizedBox(height: h * 0.004),
            Text(
              label,
              style: TextStyle(
                color: selected ? AppColors.navy : AppColors.greyText,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                fontSize: h * 0.012,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// =============================================================================
// Tab 1: Dashboard Stats
// =============================================================================

class _DashboardStatsTab extends StatefulWidget {
  final AnimationController staggerController;
  const _DashboardStatsTab({required this.staggerController});

  @override
  State<_DashboardStatsTab> createState() => _DashboardStatsTabState();
}

class _DashboardStatsTabState extends State<_DashboardStatsTab> {
  Map<String, dynamic>? _data;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _fetchDashboard();
  }

  Future<void> _fetchDashboard() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await AdminApi.getDashboard();
      if (mounted) setState(() { _data = res; _loading = false; });
    } catch (e) {
      if (mounted) setState(() { _error = e.toString(); _loading = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final h = MediaQuery.sizeOf(context).height;
    final w = MediaQuery.sizeOf(context).width;

    if (_loading) {
      return SingleChildScrollView(
        padding: EdgeInsets.all(w * 0.04),
        child: Column(
          children: [
            ShimmerGrid(
              crossAxisCount: 2,
              itemCount: 6,
              childAspectRatio: 1.3,
              padding: EdgeInsets.zero,
            ),
          ],
        ),
      );
    }

    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.error_outline, size: 48, color: AppColors.greyText),
            SizedBox(height: 12),
            Text(AppLocalizations.of(context).tr('admin_error_loading'), style: TextStyle(color: AppColors.greyText, fontSize: h * 0.018)),
            SizedBox(height: 8),
            TextButton.icon(
              onPressed: _fetchDashboard,
              icon: const Icon(Icons.refresh),
              label: Text(AppLocalizations.of(context).tr('general_retry')),
            ),
          ],
        ),
      );
    }

    final users = _data?['users'] as Map<String, dynamic>? ?? {};
    final stores = _data?['stores'] as Map<String, dynamic>? ?? {};
    final products = _data?['products'] as Map<String, dynamic>? ?? {};
    final reels = _data?['reels'] as Map<String, dynamic>? ?? {};
    final orders = _data?['orders'] as Map<String, dynamic>? ?? {};

    final stats = <_StatItem>[
      _StatItem(AppLocalizations.of(context).tr('admin_stats_users'), users['total'] ?? 0, Icons.people_rounded, AppColors.navy),
      _StatItem(AppLocalizations.of(context).tr('admin_stats_stores'), stores['total'] ?? 0, Icons.storefront_rounded, AppColors.teal),
      _StatItem(AppLocalizations.of(context).tr('admin_stats_products'), products['total'] ?? 0, Icons.inventory_2_rounded, AppColors.purple),
      _StatItem(AppLocalizations.of(context).tr('admin_stats_reels'), reels['total'] ?? 0, Icons.videocam_rounded, AppColors.orange),
      _StatItem(AppLocalizations.of(context).tr('admin_stats_orders'), orders['total'] ?? 0, Icons.receipt_long_rounded, const Color(0xFFBF360C)),
      _StatItem(AppLocalizations.of(context).tr('admin_stats_revenue'), orders['total_revenue'] ?? 0, Icons.payments_rounded, const Color(0xFF2E7D32)),
    ];

    final reelViews = reels['total_views'] ?? 0;
    final reelLikes = reels['total_likes'] ?? 0;
    final reelSaves = reels['total_saves'] ?? 0;
    final newUsersWeek = users['new_last_7_days'] ?? 0;

    return RefreshIndicator(
      onRefresh: _fetchDashboard,
      color: AppColors.navy,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.all(w * 0.04),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Stats grid
            GridView.builder(
              physics: const NeverScrollableScrollPhysics(),
              shrinkWrap: true,
              itemCount: stats.length,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: w * 0.03,
                crossAxisSpacing: w * 0.03,
                childAspectRatio: 1.4,
              ),
              itemBuilder: (context, index) {
                final delay = index * 0.12;
                final animation = CurvedAnimation(
                  parent: widget.staggerController,
                  curve: Interval(delay.clamp(0.0, 0.7), (delay + 0.3).clamp(0.0, 1.0), curve: Curves.easeOutCubic),
                );
                return FadeTransition(
                  opacity: animation,
                  child: SlideTransition(
                    position: Tween<Offset>(
                      begin: const Offset(0, 0.3),
                      end: Offset.zero,
                    ).animate(animation),
                    child: _StatCard(stat: stats[index]),
                  ),
                );
              },
            ),

            SizedBox(height: h * 0.025),

            // Engagement summary
            Container(
              width: double.infinity,
              padding: EdgeInsets.all(w * 0.04),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.04),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    AppLocalizations.of(context).tr('admin_reel_engagement'),
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: h * 0.018,
                      color: AppColors.navy,
                    ),
                  ),
                  SizedBox(height: h * 0.015),
                  Row(
                    children: [
                      _EngagementChip(icon: Icons.visibility_rounded, label: AppLocalizations.of(context).tr('admin_views'), value: '$reelViews'),
                      SizedBox(width: w * 0.03),
                      _EngagementChip(icon: Icons.favorite_rounded, label: AppLocalizations.of(context).tr('admin_likes'), value: '$reelLikes'),
                      SizedBox(width: w * 0.03),
                      _EngagementChip(icon: Icons.bookmark_rounded, label: AppLocalizations.of(context).tr('admin_saves'), value: '$reelSaves'),
                    ],
                  ),
                ],
              ),
            ),

            SizedBox(height: h * 0.015),

            // New users this week
            Container(
              width: double.infinity,
              padding: EdgeInsets.symmetric(horizontal: w * 0.04, vertical: h * 0.015),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.04),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Icon(Icons.person_add_rounded, color: AppColors.teal, size: h * 0.028),
                  SizedBox(width: w * 0.03),
                  Expanded(
                    child: Text(
                      AppLocalizations.of(context).tr('admin_new_users_week').replaceAll('%n', '$newUsersWeek'),
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: h * 0.016,
                        color: AppColors.navy,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            SizedBox(height: h * 0.03),
          ],
        ),
      ),
    );
  }
}

class _StatItem {
  final String label;
  final dynamic value;
  final IconData icon;
  final Color color;
  const _StatItem(this.label, this.value, this.icon, this.color);
}

class _StatCard extends StatelessWidget {
  final _StatItem stat;
  const _StatCard({required this.stat});

  @override
  Widget build(BuildContext context) {
    final h = MediaQuery.sizeOf(context).height;

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [stat.color, stat.color.withValues(alpha: 0.7)],
        ),
        boxShadow: [
          BoxShadow(
            color: stat.color.withValues(alpha: 0.3),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      padding: EdgeInsets.all(h * 0.016),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Icon(stat.icon, color: Colors.white.withValues(alpha: 0.9), size: h * 0.032),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${stat.value}',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w900,
                  fontSize: h * 0.028,
                ),
              ),
              SizedBox(height: h * 0.002),
              Text(
                stat.label,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.85),
                  fontWeight: FontWeight.w600,
                  fontSize: h * 0.014,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _EngagementChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  const _EngagementChip({required this.icon, required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final h = MediaQuery.sizeOf(context).height;

    return Expanded(
      child: Container(
        padding: EdgeInsets.symmetric(vertical: h * 0.01),
        decoration: BoxDecoration(
          color: AppColors.greyLight,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
            Icon(icon, size: h * 0.022, color: AppColors.navy),
            SizedBox(height: h * 0.004),
            Text(value, style: TextStyle(fontWeight: FontWeight.w800, fontSize: h * 0.016, color: AppColors.navy)),
            Text(label, style: TextStyle(fontSize: h * 0.011, color: AppColors.greyText)),
          ],
        ),
      ),
    );
  }
}

// =============================================================================
// Tab 2: Stores
// =============================================================================

class _StoresTab extends StatefulWidget {
  const _StoresTab();

  @override
  State<_StoresTab> createState() => _StoresTabState();
}

class _StoresTabState extends State<_StoresTab> {
  List<dynamic>? _stores;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _fetchStores();
  }

  Future<void> _fetchStores() async {
    setState(() { _loading = true; _error = null; });
    try {
      final res = await AdminApi.getStores();
      if (mounted) setState(() { _stores = res['data'] as List<dynamic>? ?? []; _loading = false; });
    } catch (e) {
      if (mounted) setState(() { _error = e.toString(); _loading = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final h = MediaQuery.sizeOf(context).height;
    final w = MediaQuery.sizeOf(context).width;

    if (_loading) {
      return ListView.separated(
        padding: EdgeInsets.all(w * 0.04),
        itemCount: 5,
        separatorBuilder: (_, _) => SizedBox(height: h * 0.015),
        itemBuilder: (_, _) => const ShimmerStoreCard(),
      );
    }

    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.error_outline, size: 48, color: AppColors.greyText),
            SizedBox(height: 12),
            Text(AppLocalizations.of(context).tr('general_error'), style: TextStyle(color: AppColors.greyText)),
            TextButton.icon(onPressed: _fetchStores, icon: const Icon(Icons.refresh), label: Text(AppLocalizations.of(context).tr('general_retry'))),
          ],
        ),
      );
    }

    if (_stores == null || _stores!.isEmpty) {
      return Center(child: Text(AppLocalizations.of(context).tr('admin_no_stores'), style: TextStyle(color: AppColors.greyText, fontSize: h * 0.018)));
    }

    return RefreshIndicator(
      onRefresh: _fetchStores,
      color: AppColors.navy,
      child: ListView.separated(
        padding: EdgeInsets.all(w * 0.04),
        itemCount: _stores!.length,
        separatorBuilder: (_, _) => SizedBox(height: h * 0.012),
        itemBuilder: (_, i) {
          final store = _stores![i] as Map<String, dynamic>;
          return _StoreCard(store: store);
        },
      ),
    );
  }
}

class _StoreCard extends StatelessWidget {
  final Map<String, dynamic> store;
  const _StoreCard({required this.store});

  @override
  Widget build(BuildContext context) {
    final h = MediaQuery.sizeOf(context).height;
    final w = MediaQuery.sizeOf(context).width;

    final name = store['name'] ?? 'متجر';
    final category = store['category'] ?? '';
    final ownerName = store['owner_name'] ?? '';
    final productsCount = store['products_count'] ?? 0;
    final reelsCount = store['reels_count'] ?? 0;
    final followers = store['followers'] ?? 0;
    final revenue = store['revenue'] ?? 0;
    final isActive = store['is_active'] == true;
    final isFeatured = store['is_featured'] == true;
    final rating = (store['rating'] ?? 0).toDouble();

    return Container(
      padding: EdgeInsets.all(w * 0.04),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Name + badges
          Row(
            children: [
              Expanded(
                child: Text(
                  name,
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: h * 0.018, color: AppColors.navy),
                ),
              ),
              if (isActive)
                _Badge(label: AppLocalizations.of(context).tr('admin_active'), color: AppColors.teal),
              if (isFeatured) ...[
                SizedBox(width: w * 0.015),
                _Badge(label: AppLocalizations.of(context).tr('admin_featured'), color: AppColors.orange),
              ],
            ],
          ),
          SizedBox(height: h * 0.005),
          if (category.isNotEmpty || ownerName.isNotEmpty)
            Text(
              [if (category.isNotEmpty) category, if (ownerName.isNotEmpty) ownerName].join(' - '),
              style: TextStyle(color: AppColors.greyText, fontSize: h * 0.014),
            ),

          SizedBox(height: h * 0.012),

          // Metrics row
          Row(
            children: [
              _MetricChip(icon: Icons.inventory_2_outlined, value: '$productsCount'),
              SizedBox(width: w * 0.03),
              _MetricChip(icon: Icons.videocam_outlined, value: '$reelsCount'),
              SizedBox(width: w * 0.03),
              _MetricChip(icon: Icons.people_outline, value: '$followers'),
              SizedBox(width: w * 0.03),
              _MetricChip(icon: Icons.payments_outlined, value: '$revenue'),
              const Spacer(),
              // Rating
              Row(
                children: List.generate(5, (s) {
                  return Icon(
                    s < rating.round() ? Icons.star_rounded : Icons.star_border_rounded,
                    size: h * 0.018,
                    color: AppColors.orange,
                  );
                }),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  final String label;
  final Color color;
  const _Badge({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    final h = MediaQuery.sizeOf(context).height;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: h * 0.012),
      ),
    );
  }
}

class _MetricChip extends StatelessWidget {
  final IconData icon;
  final String value;
  const _MetricChip({required this.icon, required this.value});

  @override
  Widget build(BuildContext context) {
    final h = MediaQuery.sizeOf(context).height;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: h * 0.016, color: AppColors.greyText),
        SizedBox(width: 3),
        Text(value, style: TextStyle(fontSize: h * 0.013, fontWeight: FontWeight.w600, color: AppColors.navy)),
      ],
    );
  }
}

// =============================================================================
// Tab 3: Users
// =============================================================================

class _UsersTab extends StatefulWidget {
  const _UsersTab();

  @override
  State<_UsersTab> createState() => _UsersTabState();
}

class _UsersTabState extends State<_UsersTab> {
  List<dynamic>? _users;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _fetchUsers();
  }

  Future<void> _fetchUsers() async {
    setState(() { _loading = true; _error = null; });
    try {
      final res = await AdminApi.getUsers();
      if (mounted) setState(() { _users = res['data'] as List<dynamic>? ?? []; _loading = false; });
    } catch (e) {
      if (mounted) setState(() { _error = e.toString(); _loading = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final h = MediaQuery.sizeOf(context).height;
    final w = MediaQuery.sizeOf(context).width;

    if (_loading) {
      return ListView.separated(
        padding: EdgeInsets.all(w * 0.04),
        itemCount: 6,
        separatorBuilder: (_, _) => SizedBox(height: h * 0.012),
        itemBuilder: (_, _) => const ShimmerStoreCard(),
      );
    }

    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.error_outline, size: 48, color: AppColors.greyText),
            SizedBox(height: 12),
            Text(AppLocalizations.of(context).tr('general_error'), style: TextStyle(color: AppColors.greyText)),
            TextButton.icon(onPressed: _fetchUsers, icon: const Icon(Icons.refresh), label: Text(AppLocalizations.of(context).tr('general_retry'))),
          ],
        ),
      );
    }

    if (_users == null || _users!.isEmpty) {
      return Center(child: Text(AppLocalizations.of(context).tr('no_data'), style: TextStyle(color: AppColors.greyText, fontSize: h * 0.018)));
    }

    return RefreshIndicator(
      onRefresh: _fetchUsers,
      color: AppColors.navy,
      child: ListView.separated(
        padding: EdgeInsets.all(w * 0.04),
        itemCount: _users!.length,
        separatorBuilder: (_, _) => SizedBox(height: h * 0.012),
        itemBuilder: (_, i) {
          final user = _users![i] as Map<String, dynamic>;
          return _UserCard(user: user);
        },
      ),
    );
  }
}

class _UserCard extends StatelessWidget {
  final Map<String, dynamic> user;
  const _UserCard({required this.user});

  @override
  Widget build(BuildContext context) {
    final h = MediaQuery.sizeOf(context).height;
    final w = MediaQuery.sizeOf(context).width;

    final name = user['name'] ?? '';
    final email = user['email'] ?? '';
    final phone = user['phone'] ?? '';
    final role = user['role'] ?? 'user';
    final isVerified = user['is_verified'] == true;
    final joinDate = user['created_at'] ?? '';

    return Container(
      padding: EdgeInsets.all(w * 0.04),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          // Avatar
          CircleAvatar(
            radius: h * 0.025,
            backgroundColor: AppColors.navy.withValues(alpha: 0.1),
            child: Text(
              name.isNotEmpty ? name[0].toUpperCase() : '?',
              style: TextStyle(
                color: AppColors.navy,
                fontWeight: FontWeight.w800,
                fontSize: h * 0.02,
              ),
            ),
          ),
          SizedBox(width: w * 0.03),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        name,
                        style: TextStyle(fontWeight: FontWeight.w700, fontSize: h * 0.016, color: AppColors.navy),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    _Badge(
                      label: role == 'admin'
                          ? AppLocalizations.of(context).tr('admin_role_admin')
                          : role == 'merchant'
                              ? AppLocalizations.of(context).tr('admin_role_merchant')
                              : AppLocalizations.of(context).tr('admin_role_user'),
                      color: role == 'admin' ? AppColors.purple : role == 'merchant' ? AppColors.teal : AppColors.navy,
                    ),
                    if (isVerified) ...[
                      SizedBox(width: 4),
                      Icon(Icons.verified_rounded, size: h * 0.018, color: AppColors.teal),
                    ],
                  ],
                ),
                SizedBox(height: h * 0.004),
                if (email.isNotEmpty)
                  Text(email, style: TextStyle(color: AppColors.greyText, fontSize: h * 0.013), overflow: TextOverflow.ellipsis),
                if (phone.isNotEmpty)
                  Text(phone, style: TextStyle(color: AppColors.greyText, fontSize: h * 0.013)),
                if (joinDate.isNotEmpty)
                  Text(
                    AppLocalizations.of(context).tr('admin_joined').replaceAll('%s', joinDate),
                    style: TextStyle(color: AppColors.greyText.withValues(alpha: 0.7), fontSize: h * 0.011),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// Tab 4: Activity Feed
// =============================================================================

class _ActivityTab extends StatefulWidget {
  const _ActivityTab();

  @override
  State<_ActivityTab> createState() => _ActivityTabState();
}

class _ActivityTabState extends State<_ActivityTab> {
  List<dynamic>? _activities;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _fetchActivity();
  }

  Future<void> _fetchActivity() async {
    setState(() { _loading = true; _error = null; });
    try {
      final res = await AdminApi.getActivity();
      if (mounted) setState(() { _activities = res['data'] as List<dynamic>? ?? []; _loading = false; });
    } catch (e) {
      if (mounted) setState(() { _error = e.toString(); _loading = false; });
    }
  }

  IconData _iconForType(String type) {
    switch (type) {
      case 'user_registered': return Icons.person_add_rounded;
      case 'store_created': return Icons.storefront_rounded;
      case 'product_added': return Icons.inventory_2_rounded;
      case 'reel_uploaded': return Icons.videocam_rounded;
      case 'order_placed': return Icons.receipt_long_rounded;
      case 'order_completed': return Icons.check_circle_rounded;
      case 'review_added': return Icons.star_rounded;
      default: return Icons.circle;
    }
  }

  Color _colorForType(String type) {
    switch (type) {
      case 'user_registered': return AppColors.navy;
      case 'store_created': return AppColors.teal;
      case 'product_added': return AppColors.purple;
      case 'reel_uploaded': return AppColors.orange;
      case 'order_placed': return const Color(0xFFBF360C);
      case 'order_completed': return const Color(0xFF2E7D32);
      case 'review_added': return AppColors.orange;
      default: return AppColors.greyText;
    }
  }

  String _relativeTime(String? timestamp) {
    if (timestamp == null || timestamp.isEmpty) return '';
    final dt = parseBackendTime(timestamp);
    if (dt == null) return timestamp;
    final diff = DateTime.now().difference(dt);
    if (diff.isNegative || diff.inSeconds < 60) return 'الآن';
    if (diff.inMinutes < 60) return 'منذ ${diff.inMinutes} دقيقة';
    if (diff.inHours < 24) return 'منذ ${diff.inHours} ساعة';
    if (diff.inDays < 7) return 'منذ ${diff.inDays} يوم';
    return 'منذ ${(diff.inDays / 7).floor()} أسبوع';
  }

  @override
  Widget build(BuildContext context) {
    final h = MediaQuery.sizeOf(context).height;
    final w = MediaQuery.sizeOf(context).width;

    if (_loading) {
      return ListView.separated(
        padding: EdgeInsets.all(w * 0.04),
        itemCount: 6,
        separatorBuilder: (_, _) => SizedBox(height: h * 0.012),
        itemBuilder: (_, _) => const ShimmerStoreCard(),
      );
    }

    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.error_outline, size: 48, color: AppColors.greyText),
            SizedBox(height: 12),
            Text(AppLocalizations.of(context).tr('general_error'), style: TextStyle(color: AppColors.greyText)),
            TextButton.icon(onPressed: _fetchActivity, icon: const Icon(Icons.refresh), label: Text(AppLocalizations.of(context).tr('general_retry'))),
          ],
        ),
      );
    }

    if (_activities == null || _activities!.isEmpty) {
      return Center(child: Text(AppLocalizations.of(context).tr('admin_no_activity'), style: TextStyle(color: AppColors.greyText, fontSize: h * 0.018)));
    }

    return RefreshIndicator(
      onRefresh: _fetchActivity,
      color: AppColors.navy,
      child: ListView.builder(
        padding: EdgeInsets.all(w * 0.04),
        itemCount: _activities!.length,
        itemBuilder: (_, i) {
          final activity = _activities![i] as Map<String, dynamic>;
          final type = (activity['type'] ?? '').toString();
          final title = activity['title'] ?? '';
          final subtitle = activity['subtitle'] ?? '';
          final time = _relativeTime(activity['created_at']?.toString());
          final isLast = i == _activities!.length - 1;

          return IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Timeline line + icon
                SizedBox(
                  width: w * 0.1,
                  child: Column(
                    children: [
                      Container(
                        width: h * 0.04,
                        height: h * 0.04,
                        decoration: BoxDecoration(
                          color: _colorForType(type).withValues(alpha: 0.15),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(_iconForType(type), size: h * 0.02, color: _colorForType(type)),
                      ),
                      if (!isLast)
                        Expanded(
                          child: Container(
                            width: 2,
                            color: AppColors.greyLight,
                          ),
                        ),
                    ],
                  ),
                ),
                SizedBox(width: w * 0.03),
                // Content
                Expanded(
                  child: Container(
                    margin: EdgeInsets.only(bottom: h * 0.015),
                    padding: EdgeInsets.all(w * 0.035),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.03),
                          blurRadius: 6,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: TextStyle(fontWeight: FontWeight.w700, fontSize: h * 0.015, color: AppColors.navy),
                        ),
                        if (subtitle.isNotEmpty) ...[
                          SizedBox(height: h * 0.003),
                          Text(
                            subtitle,
                            style: TextStyle(color: AppColors.greyText, fontSize: h * 0.013),
                          ),
                        ],
                        if (time.isNotEmpty) ...[
                          SizedBox(height: h * 0.005),
                          Text(
                            time,
                            style: TextStyle(color: AppColors.greyText.withValues(alpha: 0.6), fontSize: h * 0.011),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

// ────────────────────────────────────────────────────────────────────
//  Verifications Tab — admin reviews pending KYC submissions and either
//  approves (store goes live) or rejects with a reason (merchant re-submits).
// ────────────────────────────────────────────────────────────────────

class _VerificationsTab extends StatefulWidget {
  const _VerificationsTab();
  @override
  State<_VerificationsTab> createState() => _VerificationsTabState();
}

class _VerificationsTabState extends State<_VerificationsTab> {
  List<Map<String, dynamic>> _pending = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await AdminApi.getPendingVerifications();
      if (mounted) {
        setState(() {
          _pending = (res['stores'] as List? ?? []).cast<Map<String, dynamic>>();
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _approve(Map<String, dynamic> store) async {
    try {
      await AdminApi.approveStore(store['id'] as String);
      if (!mounted) return;
      PremiumSnackBar.show(
        context,
        message: 'تم توثيق ${store['name']} ✅',
        type: SnackBarType.success,
      );
      await _load();
    } catch (e) {
      if (!mounted) return;
      PremiumSnackBar.show(
        context,
        message: 'فشل: $e',
        type: SnackBarType.error,
      );
    }
  }

  Future<void> _reject(Map<String, dynamic> store) async {
    final reasonCtrl = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => Directionality(
        textDirection: AppLocalizations.of(context).isArabic ? TextDirection.rtl : TextDirection.ltr,
        child: AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Text(AppLocalizations.of(context).isArabic ? 'رفض ${store['name']}' : 'Reject ${store['name']}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(AppLocalizations.of(context).isArabic ? 'سبب الرفض (سيراه التاجر):' : 'Rejection Reason (will be shown to merchant):'),
              const SizedBox(height: 12),
              TextField(
                controller: reasonCtrl,
                maxLines: 3,
                autofocus: true,
                decoration: InputDecoration(
                  hintText: AppLocalizations.of(context).isArabic ? 'مثال: صورة السجل التجاري غير واضحة' : 'e.g. Commercial register image is not clear',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx, false),
              child: Text(AppLocalizations.of(context).tr('cancel')),
            ),
            FilledButton(
              onPressed: () {
                if (reasonCtrl.text.trim().length < 5) return;
                Navigator.pop(dialogCtx, true);
              },
              style: FilledButton.styleFrom(backgroundColor: Colors.red),
              child: Text(AppLocalizations.of(context).tr('admin_reject')),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true) return;
    try {
      await AdminApi.rejectStore(store['id'] as String, reason: reasonCtrl.text.trim());
      if (!mounted) return;
      PremiumSnackBar.show(
        context,
        message: 'تم رفض ${store['name']} ⚠️',
        type: SnackBarType.info,
      );
      await _load();
    } catch (e) {
      if (!mounted) return;
      PremiumSnackBar.show(
        context,
        message: 'فشل: $e',
        type: SnackBarType.error,
      );
    }
  }

  void _viewImage(String url, String label) {
    showDialog<void>(
      context: context,
      builder: (_) => Dialog(
        backgroundColor: Colors.black,
        insetPadding: const EdgeInsets.all(8),
        child: Stack(
          children: [
            InteractiveViewer(
              child: Image.network(
                UploadApi.fullUrl(url),
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) => const Padding(
                  padding: EdgeInsets.all(40),
                  child: Text('فشل تحميل الصورة', style: TextStyle(color: Colors.white)),
                ),
              ),
            ),
            Positioned(
              top: 8, right: 8,
              child: IconButton(
                icon: const Icon(Icons.close, color: Colors.white),
                onPressed: () => Navigator.pop(context),
                style: IconButton.styleFrom(backgroundColor: Colors.black54),
              ),
            ),
            Positioned(
              top: 12, left: 12,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.black54,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(label, style: const TextStyle(color: Colors.white)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: 4,
        separatorBuilder: (_, _) => const SizedBox(height: 12),
        itemBuilder: (_, _) => const ShimmerStoreCard(),
      );
    }
    if (_pending.isEmpty) {
      return RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          children: [
            const SizedBox(height: 100),
            ShoofhaEmptyState(
              icon: Icons.verified_outlined,
              title: AppLocalizations.of(context).tr('admin_verifications_empty'),
              subtitle: AppLocalizations.of(context).tr('admin_verifications_empty_subtitle'),
              iconColor: AppColors.teal,
            ),
          ],
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: _pending.length,
        separatorBuilder: (_, _) => const SizedBox(height: 12),
        itemBuilder: (_, i) {
          final store = _pending[i];
          return _VerificationCard(
            store: store,
            onApprove: () => _approve(store),
            onReject: () => _reject(store),
            onViewImage: _viewImage,
          );
        },
      ),
    );
  }
}

class _VerificationCard extends StatelessWidget {
  final Map<String, dynamic> store;
  final VoidCallback onApprove;
  final VoidCallback onReject;
  final void Function(String url, String label) onViewImage;

  const _VerificationCard({
    required this.store,
    required this.onApprove,
    required this.onReject,
    required this.onViewImage,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final commercial = store['commercial_register_url']?.toString() ?? '';
    final id = store['national_id_url']?.toString() ?? '';
    final iban = store['iban']?.toString() ?? '';
    final holder = store['iban_holder_name']?.toString() ?? '';
    final submitted = store['submitted_at']?.toString() ?? '';

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header — store name + category + submission time
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      store['name']?.toString() ?? '—',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: AppColors.navy,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      AppLocalizations.of(context).isArabic
                          ? 'الفئة: ${store['category'] ?? '—'} • أُرسل: ${_formatTime(submitted)}'
                          : 'Category: ${store['category'] ?? '—'} • Sent: ${_formatTime(submitted)}',
                      style: theme.textTheme.bodySmall?.copyWith(color: AppColors.greyText),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFFE69500).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  AppLocalizations.of(context).tr('admin_pending_review'),
                  style: const TextStyle(
                    color: Color(0xFFE69500),
                    fontWeight: FontWeight.w700,
                    fontSize: 11,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          // Doc thumbnails
          Row(
            children: [
              Expanded(
                child: _DocThumb(
                  label: AppLocalizations.of(context).tr('admin_commercial_register'),
                  url: commercial,
                  onTap: () => onViewImage(commercial, AppLocalizations.of(context).tr('admin_commercial_register')),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _DocThumb(
                  label: AppLocalizations.of(context).tr('admin_national_id'),
                  url: id,
                  onTap: () => onViewImage(id, AppLocalizations.of(context).tr('admin_national_id')),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // IBAN block
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.greyLight,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(AppLocalizations.of(context).tr('admin_iban_holder').replaceAll('%s', holder), style: theme.textTheme.bodySmall),
                const SizedBox(height: 4),
                Text(
                  'IBAN: $iban',
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontFamily: 'monospace',
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          // Action buttons
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: onReject,
                  icon: const Icon(Icons.close, size: 18),
                  label: Text(AppLocalizations.of(context).tr('admin_reject')),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.red,
                    side: const BorderSide(color: Colors.red),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.icon(
                  onPressed: onApprove,
                  icon: const Icon(Icons.check, size: 18),
                  label: Text(AppLocalizations.of(context).tr('admin_approve')),
                  style: FilledButton.styleFrom(backgroundColor: AppColors.teal),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _formatTime(String iso) {
    if (iso.isEmpty) return '—';
    final dt = parseBackendTime(iso);
    if (dt == null) return iso;
    final diff = DateTime.now().difference(dt);
    if (diff.isNegative || diff.inSeconds < 60) return 'الآن';
    if (diff.inMinutes < 60) return 'قبل ${diff.inMinutes}د';
    if (diff.inHours < 24) return 'قبل ${diff.inHours}س';
    return 'قبل ${diff.inDays}ي';
  }
}

class _DocThumb extends StatelessWidget {
  final String label;
  final String url;
  final VoidCallback onTap;

  const _DocThumb({required this.label, required this.url, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: url.isEmpty ? null : onTap,
      child: Container(
        height: 100,
        decoration: BoxDecoration(
          color: AppColors.greyLight,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppColors.navy.withValues(alpha: 0.1)),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (url.isNotEmpty)
              ClipRRect(
                borderRadius: BorderRadius.circular(9),
                child: Image.network(
                  UploadApi.fullUrl(url),
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => Center(
                    child: Icon(Icons.broken_image_outlined,
                        color: AppColors.greyText, size: 28),
                  ),
                ),
              )
            else
              const Center(child: Icon(Icons.image_outlined, color: AppColors.greyText)),
            Positioned(
              bottom: 0, left: 0, right: 0,
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 4),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter, end: Alignment.topCenter,
                    colors: [Colors.black.withValues(alpha: 0.7), Colors.transparent],
                  ),
                ),
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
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
