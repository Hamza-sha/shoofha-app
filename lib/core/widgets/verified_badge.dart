import 'package:flutter/material.dart';

/// The blue ✓ badge shown next to verified store names — same visual
/// language as Twitter/Instagram verified ticks. Sized to match the
/// surrounding text by default.
///
/// Use `VerifiedBadge.inline()` when placing inline next to a Text widget
/// (auto-sizes to fontSize). Use the default constructor when you need a
/// specific pixel size (cards, headers).
class VerifiedBadge extends StatelessWidget {
  final double size;
  final Color color;

  const VerifiedBadge({
    super.key,
    this.size = 16,
    this.color = const Color(0xFF1DA1F2),
  });

  /// Tints the badge to blend with the parent text. Pass the TextStyle's
  /// `fontSize` to keep the badge proportional ("if the name is 18px, the
  /// tick is 18px"). Falls back to 16 if the style has no explicit size.
  factory VerifiedBadge.inline({TextStyle? style, Color? color}) {
    return VerifiedBadge(
      size: (style?.fontSize ?? 14) + 2,
      color: color ?? const Color(0xFF1DA1F2),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'متجر موثّق',
      child: Icon(
        Icons.verified_rounded,
        size: size,
        color: color,
      ),
    );
  }
}

/// Convenience builder: takes a Map (StoreResponse JSON) and returns either
/// the badge or an empty SizedBox if the store isn't verified. Saves
/// boilerplate at every call site.
Widget verifiedBadgeFor(Map<String, dynamic> store, {double size = 16}) {
  final verified = (store['is_verified'] == true) ||
      (store['verification_status'] == 'approved');
  if (!verified) return const SizedBox.shrink();
  return VerifiedBadge(size: size);
}
