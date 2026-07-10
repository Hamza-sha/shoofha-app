import 'dart:ui';

import 'package:flutter/material.dart';

/// Shows a modal bottom sheet with a frosted-glass (glassmorphism) effect.
///
/// The sheet uses a [BackdropFilter] for blur and a semi-transparent background
/// that adapts to light / dark mode.
Future<T?> showGlassBottomSheet<T>({
  required BuildContext context,
  required Widget Function(BuildContext) builder,
  bool isScrollControlled = false,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: isScrollControlled,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: 0.3),
    builder: (ctx) {
      final brightness = Theme.of(ctx).brightness;
      final bgColor = brightness == Brightness.light
          ? Colors.white.withValues(alpha: 0.85)
          : const Color(0xFF1B2757).withValues(alpha: 0.8);

      return ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
          child: Container(
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(24)),
              border: Border(
                top: BorderSide(
                  color: Colors.white.withValues(alpha: 0.2),
                  width: 0.5,
                ),
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 12),
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: (brightness == Brightness.light
                            ? Colors.black
                            : Colors.white)
                        .withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
                const SizedBox(height: 8),
                Flexible(child: builder(ctx)),
              ],
            ),
          ),
        ),
      );
    },
  );
}

/// A sliver-compatible app bar with a frosted-glass background.
class GlassAppBar extends StatelessWidget {
  const GlassAppBar({
    super.key,
    this.title,
    this.leading,
    this.actions,
    this.expandedHeight,
    this.pinned = true,
  });

  final Widget? title;
  final Widget? leading;
  final List<Widget>? actions;
  final double? expandedHeight;
  final bool pinned;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final bgColor = brightness == Brightness.light
        ? Colors.white.withValues(alpha: 0.7)
        : const Color(0xFF1B2757).withValues(alpha: 0.7);

    return SliverAppBar(
      pinned: pinned,
      expandedHeight: expandedHeight,
      backgroundColor: Colors.transparent,
      elevation: 0,
      leading: leading,
      actions: actions,
      title: title,
      flexibleSpace: ClipRect(
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
          child: Container(color: bgColor),
        ),
      ),
    );
  }
}
