// ignore_for_file: use_build_context_synchronously
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:shoofha/features/auth/application/auth_notifier.dart';
import 'package:shoofha/core/localization/app_localizations.dart';

/// يرجّع true لو اليوزر مسجّل دخول (مش Guest)، false لو Guest/مش مسجّل.
/// لو Guest/مش مسجّل: يفتح BottomSheet يخيّره بين Login / Signup.
Future<bool> requireLogin(BuildContext context) async {
  // ✅ مسجل دخول فعلي (مش ضيف)
  if (authNotifier.isLoggedIn && !authNotifier.isGuest) {
    return true;
  }

  final theme = Theme.of(context);

  final result = await showModalBottomSheet<_GuestAction>(
    context: context,
    isScrollControlled: true, // ✅ مهم
    backgroundColor: theme.colorScheme.surface,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(MediaQuery.sizeOf(context).height * 0.03),
      ),
    ),
    builder: (context) {
      final size = MediaQuery.sizeOf(context);
      final h = size.height;
      final w = size.width;

      return SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            w * 0.06,
            h * 0.02,
            w * 0.06,
            h * 0.02 + MediaQuery.of(context).viewPadding.bottom,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: w * 0.12,
                    height: h * 0.006,
                    margin: EdgeInsets.only(bottom: h * 0.02),
                    decoration: BoxDecoration(
                      color: theme.dividerColor.withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
                Text(
                  AppLocalizations.of(context).tr('need_account_to_continue'),
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                SizedBox(height: h * 0.01),
                Text(
                  AppLocalizations.of(context).tr('login_to_use_feature'),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.textTheme.bodyMedium?.color?.withValues(alpha: 0.8),
                  ),
                ),
                SizedBox(height: h * 0.025),
                SizedBox(
                  width: double.infinity,
                  height: h * 0.06,
                  child: FilledButton(
                    onPressed: () =>
                        Navigator.of(context).pop(_GuestAction.login),
                    child: Text(AppLocalizations.of(context).tr('login')),
                  ),
                ),
                SizedBox(height: h * 0.012),
                SizedBox(
                  width: double.infinity,
                  height: h * 0.06,
                  child: OutlinedButton(
                    onPressed: () =>
                        Navigator.of(context).pop(_GuestAction.signup),
                    child: Text(AppLocalizations.of(context).tr('signup')),
                  ),
                ),
                SizedBox(height: h * 0.012),
                Center(
                  child: TextButton(
                    onPressed: () =>
                        Navigator.of(context).pop(_GuestAction.cancel),
                    child: Text(AppLocalizations.of(context).tr('cancel')),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );

  // ✅ Navigation (بدون goNamed عشان ما نغلب على أسماء الراوتس)
  switch (result) {
    case _GuestAction.login:
      final currentLoc = GoRouterState.of(context).matchedLocation;
      context.push('/login?from=${Uri.encodeComponent(currentLoc)}');
      return false;
    case _GuestAction.signup:
      final currentLoc = GoRouterState.of(context).matchedLocation;
      context.push('/signup?from=${Uri.encodeComponent(currentLoc)}');
      return false;
    case _GuestAction.cancel:
    case null:
      return false;
  }
}

enum _GuestAction { login, signup, cancel }
