import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shoofha/core/theme/app_colors.dart';
import 'package:shoofha/features/accounts/domain/account_models.dart';
import 'package:shoofha/features/accounts/application/active_account_notifier.dart';

class CreateAccountScreen extends ConsumerStatefulWidget {
  const CreateAccountScreen({super.key});

  @override
  ConsumerState<CreateAccountScreen> createState() => _CreateAccountScreenState();
}

class _CreateAccountScreenState extends ConsumerState<CreateAccountScreen> {
  final _formKey = GlobalKey<FormState>();
  final _displayNameCtrl = TextEditingController();
  final _usernameCtrl = TextEditingController();
  final _bioCtrl = TextEditingController();

  AccountType _selectedType = AccountType.personal;
  bool _switchToNew = true;
  bool _isLoading = false;
  String? _errorMessage;

  final _usernameRegex = RegExp(r'^[a-z0-9_]{3,30}$');

  @override
  void dispose() {
    _displayNameCtrl.dispose();
    _usernameCtrl.dispose();
    _bioCtrl.dispose();
    super.dispose();
  }

  String? _validateUsername(String? v) {
    if (v == null || v.trim().isEmpty) return 'يرجى إدخال اسم المستخدم';
    final trimmed = v.trim().toLowerCase();
    if (trimmed.length < 3) return 'يجب أن يكون اسم المستخدم 3 أحرف على الأقل';
    if (!_usernameRegex.hasMatch(trimmed)) {
      return 'اسم المستخدم غير صالح (حروف إنجليزية صغيرة، أرقام، وشرطة سفلية فقط)';
    }
    return null;
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    FocusScope.of(context).unfocus();

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    final notifier = ref.read(activeAccountProvider.notifier);
    final result = await notifier.createAccount(
      accountType: _selectedType.toSnakeCase(),
      displayName: _displayNameCtrl.text.trim(),
      username: _usernameCtrl.text.trim().toLowerCase(),
      bio: _bioCtrl.text.trim().isNotEmpty ? _bioCtrl.text.trim() : null,
      switchTo: _switchToNew,
    );

    if (!mounted) return;
    setState(() => _isLoading = false);

    if (result != null) {
      HapticFeedback.mediumImpact();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'تم إنشاء الحساب بنجاح (${result.displayName})',
            style: const TextStyle(fontFamily: 'Cairo'),
          ),
          backgroundColor: AppColors.teal,
        ),
      );
      Navigator.of(context).pop();
    } else {
      final state = ref.read(activeAccountProvider);
      setState(() {
        _errorMessage = state.lastError ?? 'فشل إنشاء الحساب، يرجى المحاولة لاحقاً';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('إنشاء حساب جديد', style: TextStyle(fontWeight: FontWeight.bold, fontFamily: 'Cairo')),
          centerTitle: true,
        ),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'نوع الحساب',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    fontFamily: 'Cairo',
                  ),
                ),
                const SizedBox(height: 10),

                // Account type selector
                Row(
                  children: [
                    _TypeCard(
                      type: AccountType.personal,
                      title: 'حساب شخصي',
                      subtitle: 'للتسوق والتفاعل',
                      icon: Icons.person_outline_rounded,
                      isSelected: _selectedType == AccountType.personal,
                      onTap: () => setState(() => _selectedType = AccountType.personal),
                    ),
                    const SizedBox(width: 10),
                    _TypeCard(
                      type: AccountType.business,
                      title: 'حساب تجاري',
                      subtitle: 'لإدارة متجر وعروض',
                      icon: Icons.storefront_outlined,
                      isSelected: _selectedType == AccountType.business,
                      onTap: () => setState(() => _selectedType = AccountType.business),
                    ),
                    const SizedBox(width: 10),
                    _TypeCard(
                      type: AccountType.creator,
                      title: 'حساب منشئ',
                      subtitle: 'لصناع المحتوى',
                      icon: Icons.video_library_outlined,
                      isSelected: _selectedType == AccountType.creator,
                      onTap: () => setState(() => _selectedType = AccountType.creator),
                    ),
                  ],
                ),

                const SizedBox(height: 24),

                // Display Name
                TextFormField(
                  controller: _displayNameCtrl,
                  decoration: InputDecoration(
                    labelText: 'اسم الحساب',
                    hintText: 'مثال: مؤسسة روتانا صبايا',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                    prefixIcon: const Icon(Icons.badge_outlined),
                  ),
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) return 'يرجى إدخال اسم الحساب';
                    return null;
                  },
                ),

                const SizedBox(height: 16),

                // Username
                TextFormField(
                  controller: _usernameCtrl,
                  textDirection: TextDirection.ltr,
                  decoration: InputDecoration(
                    labelText: 'اسم المستخدم',
                    hintText: 'rotana_sabaya',
                    prefixText: '@ ',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                    prefixIcon: const Icon(Icons.alternate_email_rounded),
                  ),
                  validator: _validateUsername,
                ),

                const SizedBox(height: 16),

                // Bio
                TextFormField(
                  controller: _bioCtrl,
                  maxLines: 2,
                  decoration: InputDecoration(
                    labelText: 'نبذة عن الحساب (اختياري)',
                    hintText: 'وصف قصير لنشاطك أو اهتماماتك...',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                    prefixIcon: const Icon(Icons.info_outline_rounded),
                  ),
                ),

                const SizedBox(height: 16),

                // Switch to new account checkbox
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'التبديل إلى الحساب الجديد فور إنشائه',
                    style: TextStyle(fontWeight: FontWeight.w600, fontFamily: 'Cairo'),
                  ),
                  value: _switchToNew,
                  activeColor: AppColors.teal,
                  onChanged: (val) => setState(() => _switchToNew = val),
                ),

                if (_errorMessage != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: cs.error.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: cs.error.withValues(alpha: 0.3)),
                    ),
                    child: Text(
                      _errorMessage!,
                      style: TextStyle(color: cs.error, fontWeight: FontWeight.bold, fontFamily: 'Cairo'),
                    ),
                  ),
                ],

                const SizedBox(height: 28),

                // Submit button
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: ElevatedButton(
                    onPressed: _isLoading ? null : _submit,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.navy,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    ),
                    child: _isLoading
                        ? const CircularProgressIndicator(color: Colors.white)
                        : const Text(
                            'إنشاء الحساب',
                            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white, fontFamily: 'Cairo'),
                          ),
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

class _TypeCard extends StatelessWidget {
  final AccountType type;
  final String title;
  final String subtitle;
  final IconData icon;
  final bool isSelected;
  final VoidCallback onTap;

  const _TypeCard({
    required this.type,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isLight = theme.brightness == Brightness.light;

    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: isSelected
                ? AppColors.teal.withValues(alpha: 0.12)
                : (isLight ? cs.surfaceContainerHighest.withValues(alpha: 0.3) : cs.surfaceContainerHighest.withValues(alpha: 0.1)),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isSelected ? AppColors.teal : cs.outline.withValues(alpha: 0.2),
              width: isSelected ? 2.0 : 1.0,
            ),
          ),
          child: Column(
            children: [
              Icon(icon, color: isSelected ? AppColors.teal : cs.onSurface.withValues(alpha: 0.6), size: 28),
              const SizedBox(height: 8),
              Text(
                title,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                  fontFamily: 'Cairo',
                  color: isSelected ? AppColors.teal : cs.onSurface,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 9,
                  fontFamily: 'Cairo',
                  color: cs.onSurface.withValues(alpha: 0.5),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
