import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import 'package:shoofha/app/theme/app_theme.dart';
import 'package:shoofha/core/api/store_api.dart';
import 'package:shoofha/core/localization/app_localizations.dart';
import 'package:shoofha/core/widgets/premium_dialog.dart';
import 'package:shoofha/core/widgets/premium_snackbar.dart';
import 'package:shoofha/features/auth/application/auth_notifier.dart';
import 'package:shoofha/core/auth/guest_guard.dart';
import 'package:shoofha/features/accounts/presentation/widgets/account_switcher_sheet.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  @override
  void initState() {
    super.initState();
    _loadStoreStatus();
  }

  // Verification status of the user's store, if any. Used by the Profile
  // entry section to show "متجري قيد التوثيق" for users in draft/pending,
  // hide the "open store" CTA when one exists, and surface rejection
  // reasons inline. `null` means we're either still loading or the user
  // doesn't have a store yet.
  String? _storeStatus;

  Future<void> _loadStoreStatus() async {
    try {
      final res = await StoreApi.getVerificationStatus();
      if (!mounted) return;
      setState(() => _storeStatus = (res['verification_status'] ?? '').toString());
    } catch (_) {
      // 404 = no store, expected for most users. Silently ignore.
    }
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
            : AppLocalizations.of(context).tr('shoofha_user');
        final email = user?.email ?? AppLocalizations.of(context).tr('login_to_access_features');
        final initials = displayName.isNotEmpty
            ? displayName.trim()[0].toUpperCase()
            : 'S';

        return Directionality(
          textDirection: AppLocalizations.of(context).isArabic ? TextDirection.rtl : TextDirection.ltr,
          child: Scaffold(
            backgroundColor: cs.surface,
            body: CustomScrollView(
              physics: const BouncingScrollPhysics(),
              slivers: [
                // ====== Collapsing Header ======
                SliverAppBar(
                  expandedHeight: h * 0.28,
                  pinned: true,
                  stretch: true,
                  backgroundColor: AppColors.navy,
                  flexibleSpace: FlexibleSpaceBar(
                    stretchModes: const [StretchMode.zoomBackground],
                    background: Container(
                      decoration: BoxDecoration(
                        gradient: shoofhaTheme?.primaryHeaderGradient ??
                            const LinearGradient(
                              colors: [AppColors.navy, AppColors.purple],
                              begin: Alignment.topRight,
                              end: Alignment.bottomLeft,
                            ),
                      ),
                      child: Stack(
                        children: [
                          // User Info
                          Padding(
                            padding: EdgeInsets.fromLTRB(px, h * 0.08, px, h * 0.03),
                            child: InkWell(
                              onTap: () {
                                HapticFeedback.selectionClick();
                                showAccountSwitcherSheet(context);
                              },
                              borderRadius: BorderRadius.circular(16),
                              child: Row(
                                children: [
                                  // Avatar
                                  Hero(
                                    tag: 'profile-avatar',
                                    child: Container(
                                      width: h * 0.09,
                                      height: h * 0.09,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: Colors.white.withValues(alpha: 0.15),
                                        border: Border.all(color: Colors.white.withValues(alpha: 0.4), width: 2),
                                      ),
                                      alignment: Alignment.center,
                                      child: Container(
                                        width: h * 0.075,
                                        height: h * 0.075,
                                        decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.white),
                                        alignment: Alignment.center,
                                        child: Text(
                                          initials,
                                          style: theme.textTheme.headlineSmall?.copyWith(
                                            color: AppColors.navy,
                                            fontWeight: FontWeight.w900,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  SizedBox(width: w * 0.045),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                displayName,
                                                style: theme.textTheme.titleLarge?.copyWith(
                                                  color: Colors.white,
                                                  fontWeight: FontWeight.w800,
                                                ),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                            const Icon(Icons.swap_vert_rounded, color: Colors.white70, size: 20),
                                          ],
                                        ),
                                        SizedBox(height: h * 0.004),
                                        Text(
                                          email,
                                          style: theme.textTheme.bodySmall?.copyWith(
                                            color: Colors.white.withValues(alpha: 0.75),
                                            fontWeight: FontWeight.w500,
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  actions: [
                    IconButton(
                      onPressed: () => context.pushNamed('settings'),
                      icon: const Icon(Icons.settings_outlined, color: Colors.white),
                    ),
                  ],
                ),
                // ====== Content ======
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(px, h * 0.02, px, h * 0.04),
                  sliver: SliverList(
                    delegate: SliverChildListDelegate([
                      if (!isLoggedIn || user?.isGuest == true)
                        _GuestBanner(w: w, h: h, theme: theme),

                      SizedBox(height: h * 0.02),

                      _SectionCard(
                        title: AppLocalizations.of(context).tr('commerce_section'),
                        items: [
                          if (isLoggedIn && user?.isGuest == false)
                            _TileData(Icons.receipt_long_outlined, AppLocalizations.of(context).tr('my_orders'), () => context.pushNamed('orders')),
                          _TileData(
                            Icons.favorite_border,
                            AppLocalizations.of(context).tr('favorites'),
                            () async {
                              final ok = await requireLogin(context);
                              if (ok && context.mounted) {
                                context.pushNamed('favorites');
                              }
                            },
                          ),
                          if (user?.isMerchant == true) ...[
                            _TileData(Icons.dashboard_customize_outlined, AppLocalizations.of(context).tr('manage_my_store'), () => context.push('/merchant/dashboard')),
                            _TileData(
                              Icons.storefront_outlined,
                              AppLocalizations.of(context).tr('view_my_store_as_customer'),
                              () async {
                                // The /store/:id route needs the *store* ID, not
                                // the user ID — passing user.id used to land on
                                // the screen with a 404 ("بيانات غلط"). Fetch
                                // the merchant's store first, then route with
                                // its real ID.
                                try {
                                  final res = await StoreApi.getMyStore();
                                  final storeId = (res['id'] ?? '').toString();
                                  if (!context.mounted || storeId.isEmpty) return;
                                  context.pushNamed('store', pathParameters: {'id': storeId});
                                } catch (_) {
                                  if (!context.mounted) return;
                                  PremiumSnackBar.show(
                                    context,
                                    message: AppLocalizations.of(context).tr('store_open_error'),
                                    type: SnackBarType.error,
                                  );
                                }
                              },
                            ),
                          ] else if (isLoggedIn && user?.isGuest == false) ...[
                            // Three states for a logged-in non-merchant:
                            //   1. No store yet  → "افتح متجرك" CTA (creates draft).
                            //   2. Store in draft/pending/rejected → status entry
                            //      that links back into the verification wizard.
                            //   3. Store approved → admin will have already
                            //      flipped role to "merchant" so we never get here.
                            // Until the user is fully verified, the rest of the
                            // app stays in "customer" mode — no merchant
                            // dashboard, no merchant analytics, regular feed.
                            //
                            // Guest accounts are explicitly excluded — opening a
                            // store requires a real account so KYC + push
                            // notifications + payouts can attach to a real user.
                            if (_storeStatus == null)
                              _TileData(
                                Icons.storefront_rounded,
                                AppLocalizations.of(context).tr('open_store_on_shoofha'),
                                () => context.push('/store-setup'),
                              )
                            else if (_storeStatus == 'pending')
                              _TileData(
                                Icons.hourglass_top_rounded,
                                AppLocalizations.of(context).tr('store_pending_review'),
                                () => context.push('/store-verification'),
                              )
                            else if (_storeStatus == 'rejected')
                              _TileData(
                                Icons.error_outline_rounded,
                                AppLocalizations.of(context).tr('store_needs_review'),
                                () => context.push('/store-verification'),
                              )
                            else
                              _TileData(
                                Icons.verified_outlined,
                                AppLocalizations.of(context).tr('store_complete_verification'),
                                () => context.push('/store-verification'),
                              ),
                          ],
                        ],
                      ),

                      SizedBox(height: h * 0.015),

                      _SectionCard(
                        title: AppLocalizations.of(context).tr('communication_settings'),
                        items: [
                          _TileData(
                            Icons.forum_outlined,
                            AppLocalizations.of(context).tr('messages'),
                            () async {
                              final ok = await requireLogin(context);
                              if (ok && context.mounted) {
                                context.pushNamed('messages');
                              }
                            },
                          ),
                          _TileData(
                            Icons.notifications_outlined,
                            AppLocalizations.of(context).tr('notifications'),
                            () async {
                              final ok = await requireLogin(context);
                              if (ok && context.mounted) {
                                context.pushNamed('notifications');
                              }
                            },
                          ),
                          _TileData(Icons.settings_outlined, AppLocalizations.of(context).tr('settings'), () => context.pushNamed('settings')),
                        ],
                      ),

                      SizedBox(height: h * 0.015),

                      _SectionCard(
                        title: AppLocalizations.of(context).tr('about_shoofha'),
                        items: [
                          _TileData(Icons.help_outline_rounded, AppLocalizations.of(context).tr('help_center'), () => context.push('/terms-privacy')),
                          _TileData(Icons.privacy_tip_outlined, AppLocalizations.of(context).tr('privacy_terms'), () => context.push('/terms-privacy')),
                        ],
                      ),

                      SizedBox(height: h * 0.04),

                      _AuthButton(
                        isLoggedIn: isLoggedIn && user?.isGuest == false,
                        onLogin: () => context.pushNamed('login'),
                        // Logout is destructive — wipes tokens, cart,
                        // pending state. Confirm-before-action is the
                        // norm in any production app (Instagram, Talabat).
                        onLogout: () async {
                          final confirmed = await PremiumDialog.showConfirm<bool>(
                            context,
                            title: AppLocalizations.of(context).tr('logout'),
                            content: AppLocalizations.of(context).tr('logout_confirm'),
                            confirmLabel: AppLocalizations.of(context).tr('logout'),
                            cancelLabel: AppLocalizations.of(context).tr('cancel'),
                            icon: Icons.logout_rounded,
                            isDestructive: true,
                          );
                          if (confirmed == true && context.mounted) {
                            await authNotifier.logOut();
                            if (context.mounted) context.goNamed('welcome');
                          }
                        },
                      ),
                      
                      SizedBox(height: h * 0.03),
                      
                      Center(
                        child: Text(
                          'Shoofha v1.0.0 Global',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: cs.onSurface.withValues(alpha: 0.3),
                            letterSpacing: 0.5,
                          ),
                        ),
                      ),
                    ]),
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

// ================================================================
class _GuestBanner extends StatelessWidget {
  final double w;
  final double h;
  final ThemeData theme;
  const _GuestBanner({required this.w, required this.h, required this.theme});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(w * 0.04),
      decoration: BoxDecoration(
        color: AppColors.teal.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(h * 0.016),
        border: Border.all(color: AppColors.teal.withValues(alpha: 0.2)),
      ),
      child: Row(
        children: [
          Icon(Icons.info_outline, color: AppColors.teal),
          SizedBox(width: w * 0.03),
          Expanded(
            child: Text(
              AppLocalizations.of(context).tr('guest_browse_prompt'),
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.navy,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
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
            : cs.surfaceContainerHighest.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(h * 0.018),
        border: Border.all(color: cs.outline.withValues(alpha: 0.08)),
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
                color: cs.onSurface.withValues(alpha: 0.45),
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
                      color: cs.outline.withValues(alpha: 0.06),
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
        color: _pressed ? cs.secondary.withValues(alpha: 0.04) : Colors.transparent,
        padding: EdgeInsets.symmetric(
          horizontal: w * 0.04,
          vertical: h * 0.014,
        ),
        child: Row(
          children: [
            Container(
              padding: EdgeInsets.all(h * 0.008),
              decoration: BoxDecoration(
                color: cs.secondary.withValues(alpha: 0.08),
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
              Icons.chevron_left_rounded,
              size: h * 0.022,
              color: cs.onSurface.withValues(alpha: 0.25),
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
                ? Border.all(color: cs.error.withValues(alpha: 0.6))
                : null,
          ),
          alignment: Alignment.center,
          child: Text(
            widget.isLoggedIn
                ? AppLocalizations.of(context).tr('logout')
                : AppLocalizations.of(context).tr('login_or_signup'),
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
