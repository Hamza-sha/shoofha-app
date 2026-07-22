import 'package:flutter/material.dart';
import 'package:shoofha/core/theme/app_colors.dart';
import 'package:shoofha/core/widgets/shoofha_buttons.dart';

enum ShoofhaShellAppBarVariant { standard, transparent, search, modal, commerce, ai }

/// Global Page Shell for top-level app screens in Shoofha V2
class ShoofhaPageShell extends StatelessWidget {
  final Widget body;
  final String? title;
  final Widget? titleWidget;
  final ShoofhaShellAppBarVariant appBarVariant;
  final List<Widget>? actions;
  final Widget? leading;
  final Widget? bottomNavigationBar;
  final Widget? floatingActionButton;
  final bool isLoading;
  final String? offlineMessage;
  final VoidCallback? onRefresh;
  final Color? backgroundColor;

  const ShoofhaPageShell({
    super.key,
    required this.body,
    this.title,
    this.titleWidget,
    this.appBarVariant = ShoofhaShellAppBarVariant.standard,
    this.actions,
    this.leading,
    this.bottomNavigationBar,
    this.floatingActionButton,
    this.isLoading = false,
    this.offlineMessage,
    this.onRefresh,
    this.backgroundColor,
  });

  @override
  Widget build(BuildContext context) {
    final isLight = Theme.of(context).brightness == Brightness.light;
    final defaultBg = isLight ? AppColors.surfacePrimaryLight : AppColors.surfacePrimaryDark;

    PreferredSizeWidget? appBar;

    if (appBarVariant != ShoofhaShellAppBarVariant.transparent) {
      appBar = AppBar(
        title: titleWidget ?? (title != null
            ? Text(
                title!,
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: isLight ? AppColors.navy : Colors.white,
                ),
              )
            : null),
        centerTitle: true,
        leading: leading ?? (Navigator.canPop(context)
            ? ShoofhaIconButton(
                icon: Icons.arrow_back_ios_new_rounded,
                size: 18,
                semanticLabel: 'رجوع',
                onPressed: () => Navigator.of(context).maybePop(),
              )
            : null),
        actions: actions,
        backgroundColor: appBarVariant == ShoofhaShellAppBarVariant.ai
            ? (isLight ? AppColors.navy : AppColors.surfaceSecondaryDark)
            : (isLight ? Colors.white : AppColors.surfacePrimaryDark),
        elevation: appBarVariant == ShoofhaShellAppBarVariant.modal ? 1 : 0,
      );
    }

    Widget content = body;
    if (onRefresh != null) {
      content = RefreshIndicator(
        onRefresh: () async => onRefresh!(),
        color: AppColors.teal,
        child: content,
      );
    }

    return Scaffold(
      backgroundColor: backgroundColor ?? defaultBg,
      appBar: appBar,
      body: Stack(
        children: [
          SafeArea(
            top: appBarVariant == ShoofhaShellAppBarVariant.transparent,
            bottom: bottomNavigationBar == null,
            child: content,
          ),
          if (offlineMessage != null)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: Material(
                color: AppColors.orange,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 16),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.wifi_off_rounded, color: Colors.white, size: 16),
                      const SizedBox(width: 8),
                      Text(
                        offlineMessage!,
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          if (isLoading)
            Positioned.fill(
              child: Container(
                color: Colors.black.withValues(alpha: 0.35),
                child: const Center(
                  child: CircularProgressIndicator(
                    valueColor: AlwaysStoppedAnimation<Color>(AppColors.teal),
                  ),
                ),
              ),
            ),
        ],
      ),
      bottomNavigationBar: bottomNavigationBar,
      floatingActionButton: floatingActionButton,
    );
  }
}
