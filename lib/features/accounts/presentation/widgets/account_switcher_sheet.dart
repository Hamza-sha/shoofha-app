import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shoofha/core/theme/app_colors.dart';
import 'package:shoofha/core/theme/design_system.dart';
import 'package:shoofha/features/accounts/domain/account_models.dart';
import 'package:shoofha/features/accounts/application/active_account_notifier.dart';
import 'package:shoofha/features/accounts/presentation/screens/create_account_screen.dart';
import 'package:shoofha/features/accounts/presentation/screens/manage_accounts_screen.dart';

Future<void> showAccountSwitcherSheet(BuildContext context) async {
  final isWide = MediaQuery.sizeOf(context).width >= 600;
  if (isWide) {
    await showDialog(
      context: context,
      builder: (_) => const Dialog(
        backgroundColor: Colors.transparent,
        child: SizedBox(
          width: 440,
          child: _AccountSwitcherContent(),
        ),
      ),
    );
  } else {
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const _AccountSwitcherContent(),
    );
  }
}

class _AccountSwitcherContent extends ConsumerWidget {
  const _AccountSwitcherContent();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isLight = theme.brightness == Brightness.light;
    final state = ref.watch(activeAccountProvider);
    final notifier = ref.read(activeAccountProvider.notifier);

    // Sort: active first, then by display name
    final sortedAccounts = List<AccountSummary>.from(state.accounts);
    sortedAccounts.sort((a, b) {
      if (a.isActive) return -1;
      if (b.isActive) return 1;
      return a.displayName.compareTo(b.displayName);
    });

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        decoration: BoxDecoration(
          color: isLight ? Colors.white : DesignSystem.surfaceGlassDark,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.2),
              blurRadius: 24,
              offset: const Offset(0, -4),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Handle bar
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: cs.onSurface.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Header
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'تبديل الحساب',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w900,
                        fontFamily: 'Cairo',
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'اختر الحساب الذي تريد استخدامه',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: cs.onSurface.withValues(alpha: 0.6),
                        fontFamily: 'Cairo',
                      ),
                    ),
                  ],
                ),
                IconButton(
                  icon: const Icon(Icons.settings_outlined),
                  tooltip: 'إدارة الحسابات',
                  onPressed: () {
                    Navigator.of(context).pop();
                    Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const ManageAccountsScreen()),
                    );
                  },
                ),
              ],
            ),
            const SizedBox(height: 16),

            if (state.lastError != null)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: cs.error.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: cs.error.withValues(alpha: 0.3)),
                ),
                child: Row(
                  children: [
                    Icon(Icons.error_outline, size: 18, color: cs.error),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        state.lastError!,
                        style: TextStyle(color: cs.error, fontSize: 12, fontFamily: 'Cairo'),
                      ),
                    ),
                  ],
                ),
              ),

            // Account list
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                physics: const BouncingScrollPhysics(),
                itemCount: sortedAccounts.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (context, i) {
                  final acct = sortedAccounts[i];
                  final isTargetSwitching = state.isSwitching && state.switchingAccountId == acct.id;

                  return _AccountRow(
                    account: acct,
                    isSwitching: isTargetSwitching,
                    isDisabled: state.isSwitching,
                    onTap: () async {
                      if (acct.isActive || state.isSwitching) return;
                      HapticFeedback.mediumImpact();
                      final ok = await notifier.switchAccount(acct.id);
                      if (ok && context.mounted) {
                        HapticFeedback.lightImpact();
                        Navigator.of(context).pop();
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              'تم التبديل إلى ${acct.displayName}',
                              style: const TextStyle(fontFamily: 'Cairo'),
                            ),
                            backgroundColor: AppColors.teal,
                            duration: const Duration(seconds: 2),
                          ),
                        );
                      }
                    },
                  );
                },
              ),
            ),

            const SizedBox(height: 16),
            const Divider(height: 1),
            const SizedBox(height: 12),

            // Action buttons
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () {
                      Navigator.of(context).pop();
                      Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const CreateAccountScreen()),
                      );
                    },
                    icon: const Icon(Icons.add_circle_outline_rounded, color: AppColors.teal),
                    label: const Text(
                      'إضافة حساب',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontFamily: 'Cairo',
                        color: AppColors.teal,
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: AppColors.teal),
                      minimumSize: const Size.fromHeight(48),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () {
                      Navigator.of(context).pop();
                      Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const ManageAccountsScreen()),
                      );
                    },
                    icon: const Icon(Icons.manage_accounts_outlined, color: Colors.white),
                    label: const Text(
                      'إدارة الحسابات',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontFamily: 'Cairo',
                        color: Colors.white,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.navy,
                      minimumSize: const Size.fromHeight(48),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}

class _AccountRow extends StatelessWidget {
  final AccountSummary account;
  final bool isSwitching;
  final bool isDisabled;
  final VoidCallback onTap;

  const _AccountRow({
    required this.account,
    required this.isSwitching,
    required this.isDisabled,
    required this.onTap,
  });

  String _typeLabel(AccountType type) {
    switch (type) {
      case AccountType.personal:
        return 'حساب شخصي';
      case AccountType.business:
        return 'حساب تجاري';
      case AccountType.creator:
        return 'حساب منشئ';
      default:
        return 'حساب';
    }
  }

  String _roleLabel(MembershipRole role) {
    switch (role) {
      case MembershipRole.owner:
        return 'مالك';
      case MembershipRole.admin:
        return 'مسؤول';
      case MembershipRole.manager:
        return 'مدير';
      case MembershipRole.staff:
        return 'موظف';
      case MembershipRole.viewer:
        return 'مشاهد';
      default:
        return '';
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isLight = theme.brightness == Brightness.light;

    final isSuspended = account.status == 'suspended';
    final isDeleted = account.status == 'deleted';

    return InkWell(
      onTap: (isDisabled || isSuspended || isDeleted) ? null : onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        constraints: const BoxConstraints(minHeight: 56),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: account.isActive
              ? (isLight ? AppColors.teal.withValues(alpha: 0.08) : AppColors.teal.withValues(alpha: 0.15))
              : (isLight ? cs.surfaceContainerHighest.withValues(alpha: 0.3) : cs.surfaceContainerHighest.withValues(alpha: 0.1)),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: account.isActive ? AppColors.teal : cs.outline.withValues(alpha: 0.1),
            width: account.isActive ? 1.5 : 1.0,
          ),
        ),
        child: Row(
          children: [
            // Avatar
            Stack(
              children: [
                CircleAvatar(
                  radius: 22,
                  backgroundColor: account.isBusiness ? AppColors.navy : AppColors.purple,
                  backgroundImage: (account.avatarUrl != null && account.avatarUrl!.isNotEmpty)
                      ? NetworkImage(account.avatarUrl!)
                      : null,
                  child: (account.avatarUrl == null || account.avatarUrl!.isEmpty)
                      ? Text(
                          account.displayName.isNotEmpty ? account.displayName[0].toUpperCase() : 'A',
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                        )
                      : null,
                ),
                if (account.isVerified)
                  Positioned(
                    right: 0,
                    bottom: 0,
                    child: Container(
                      padding: const EdgeInsets.all(2),
                      decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                      child: const Icon(Icons.verified, size: 14, color: AppColors.teal),
                    ),
                  ),
              ],
            ),
            const SizedBox(width: 12),

            // Account Name & Details
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          account.displayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                            fontFamily: 'Cairo',
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      // Account Type Badge
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: account.isBusiness
                              ? AppColors.navy.withValues(alpha: 0.12)
                              : AppColors.purple.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          _typeLabel(account.accountType),
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            fontFamily: 'Cairo',
                            color: account.isBusiness ? AppColors.navy : AppColors.purple,
                          ),
                        ),
                      ),
                      if (!account.isOwner && _roleLabel(account.membershipRole).isNotEmpty) ...[
                        const SizedBox(width: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: cs.onSurface.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            _roleLabel(account.membershipRole),
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              fontFamily: 'Cairo',
                              color: cs.onSurface.withValues(alpha: 0.7),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Text(
                        '@${account.username}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: cs.onSurface.withValues(alpha: 0.5),
                          fontSize: 11,
                        ),
                      ),
                      if (isSuspended) ...[
                        const SizedBox(width: 8),
                        const Text(
                          'هذا الحساب موقوف',
                          style: TextStyle(color: Colors.redAccent, fontSize: 11, fontWeight: FontWeight.bold, fontFamily: 'Cairo'),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),

            // Unread indicators
            if (account.unreadMessagesCount > 0 || account.unreadNotificationsCount > 0) ...[
              const SizedBox(width: 6),
              Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  if (account.unreadMessagesCount > 0)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: AppColors.orange,
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Text(
                        '${account.unreadMessagesCount}',
                        style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                      ),
                    ),
                ],
              ),
              const SizedBox(width: 8),
            ],

            // Active / Switching State Indicator
            if (isSwitching)
              const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.teal),
              )
            else if (account.isActive)
              Container(
                padding: const EdgeInsets.all(4),
                decoration: const BoxDecoration(color: AppColors.teal, shape: BoxShape.circle),
                child: const Icon(Icons.check, size: 16, color: Colors.white),
              ),
          ],
        ),
      ),
    );
  }
}
