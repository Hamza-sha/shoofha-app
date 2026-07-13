import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shoofha/core/theme/app_colors.dart';
import 'package:shoofha/features/accounts/domain/account_models.dart';
import 'package:shoofha/features/accounts/application/active_account_notifier.dart';
import 'package:shoofha/features/accounts/presentation/screens/create_account_screen.dart';

class ManageAccountsScreen extends ConsumerWidget {
  const ManageAccountsScreen({super.key});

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
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final state = ref.watch(activeAccountProvider);
    final notifier = ref.read(activeAccountProvider.notifier);

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('إدارة الحسابات', style: TextStyle(fontWeight: FontWeight.bold, fontFamily: 'Cairo')),
          centerTitle: true,
          actions: [
            IconButton(
              icon: const Icon(Icons.add),
              tooltip: 'إضافة حساب',
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const CreateAccountScreen()),
                );
              },
            ),
          ],
        ),
        body: RefreshIndicator(
          onRefresh: () => notifier.restoreAndFetch(),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                'الحسابات التي تديرها أو تنتمي إليها',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  fontFamily: 'Cairo',
                ),
              ),
              const SizedBox(height: 12),

              if (state.isLoading)
                const Center(child: Padding(padding: EdgeInsets.all(32), child: CircularProgressIndicator()))
              else if (state.accounts.isEmpty)
                Center(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Column(
                      children: [
                        const Icon(Icons.account_circle_outlined, size: 64, color: AppColors.greyText),
                        const SizedBox(height: 12),
                        const Text('لا توجد حسابات', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                        const SizedBox(height: 16),
                        ElevatedButton(
                          onPressed: () {
                            Navigator.of(context).push(
                              MaterialPageRoute(builder: (_) => const CreateAccountScreen()),
                            );
                          },
                          style: ElevatedButton.styleFrom(backgroundColor: AppColors.navy),
                          child: const Text('إنشاء حساب جديد', style: TextStyle(color: Colors.white, fontFamily: 'Cairo')),
                        ),
                      ],
                    ),
                  ),
                )
              else
                ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: state.accounts.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 12),
                  itemBuilder: (context, i) {
                    final acct = state.accounts[i];
                    final isSwitchingThis = state.isSwitching && state.switchingAccountId == acct.id;

                    return Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: acct.isActive
                            ? AppColors.teal.withValues(alpha: 0.08)
                            : cs.surfaceContainerHighest.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: acct.isActive ? AppColors.teal : cs.outline.withValues(alpha: 0.15),
                          width: acct.isActive ? 1.5 : 1.0,
                        ),
                      ),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 26,
                            backgroundColor: acct.isBusiness ? AppColors.navy : AppColors.purple,
                            backgroundImage: (acct.avatarUrl != null && acct.avatarUrl!.isNotEmpty)
                                ? NetworkImage(acct.avatarUrl!)
                                : null,
                            child: (acct.avatarUrl == null || acct.avatarUrl!.isEmpty)
                                ? Text(
                                    acct.displayName.isNotEmpty ? acct.displayName[0].toUpperCase() : 'A',
                                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18),
                                  )
                                : null,
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Text(
                                      acct.displayName,
                                      style: theme.textTheme.titleMedium?.copyWith(
                                        fontWeight: FontWeight.bold,
                                        fontFamily: 'Cairo',
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    if (acct.isActive)
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: AppColors.teal,
                                          borderRadius: BorderRadius.circular(6),
                                        ),
                                        child: const Text(
                                          'الحساب الحالي',
                                          style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold, fontFamily: 'Cairo'),
                                        ),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text('@${acct.username}', style: TextStyle(color: cs.onSurface.withValues(alpha: 0.6), fontSize: 12)),
                                const SizedBox(height: 6),
                                Row(
                                  children: [
                                    Chip(
                                      label: Text(_typeLabel(acct.accountType), style: const TextStyle(fontSize: 10, fontFamily: 'Cairo')),
                                      visualDensity: VisualDensity.compact,
                                      padding: EdgeInsets.zero,
                                    ),
                                    const SizedBox(width: 6),
                                    Chip(
                                      label: Text(_roleLabel(acct.membershipRole), style: const TextStyle(fontSize: 10, fontFamily: 'Cairo')),
                                      visualDensity: VisualDensity.compact,
                                      padding: EdgeInsets.zero,
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          if (acct.isActive)
                            const Icon(Icons.check_circle, color: AppColors.teal, size: 28)
                          else
                            ElevatedButton(
                              onPressed: isSwitchingThis || state.isSwitching
                                  ? null
                                  : () async {
                                      HapticFeedback.selectionClick();
                                      final ok = await notifier.switchAccount(acct.id);
                                      if (ok && context.mounted) {
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          SnackBar(
                                            content: Text('تم التبديل إلى ${acct.displayName}', style: const TextStyle(fontFamily: 'Cairo')),
                                            backgroundColor: AppColors.teal,
                                          ),
                                        );
                                      }
                                    },
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.navy,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                              child: isSwitchingThis
                                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                                  : const Text('تبديل', style: TextStyle(color: Colors.white, fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                            ),
                        ],
                      ),
                    );
                  },
                ),

              const SizedBox(height: 24),
              ElevatedButton.icon(
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const CreateAccountScreen()),
                  );
                },
                icon: const Icon(Icons.add_circle_outline, color: Colors.white),
                label: const Text('إنشاء حساب جديد', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontFamily: 'Cairo')),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.teal,
                  minimumSize: const Size.fromHeight(52),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
