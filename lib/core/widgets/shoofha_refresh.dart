import 'package:flutter/material.dart';
import 'package:shoofha/core/theme/app_colors.dart';

/// A premium-styled [RefreshIndicator] wrapper using Shoofha brand colors.
class ShoofhaRefreshIndicator extends StatelessWidget {
  const ShoofhaRefreshIndicator({
    super.key,
    required this.child,
    required this.onRefresh,
  });

  final Widget child;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    return RefreshIndicator(
      onRefresh: onRefresh,
      color: AppColors.teal,
      backgroundColor:
          brightness == Brightness.light ? Colors.white : AppColors.navy,
      displacement: 40,
      strokeWidth: 2.5,
      child: child,
    );
  }
}
