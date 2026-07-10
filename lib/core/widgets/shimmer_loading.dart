import 'package:flutter/material.dart';
import 'package:shoofha/core/theme/app_colors.dart';

// ---------------------------------------------------------------------------
// Shimmer animation mixin
// ---------------------------------------------------------------------------

/// Provides a shared shimmer [AnimationController] and gradient builder.
/// Mix into any [State] that uses [SingleTickerProviderStateMixin].
mixin ShimmerAnimationMixin<T extends StatefulWidget>
    on SingleTickerProviderStateMixin<T> {
  late final AnimationController shimmerController;

  @override
  void initState() {
    super.initState();
    shimmerController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    )..repeat();
  }

  @override
  void dispose() {
    shimmerController.dispose();
    super.dispose();
  }

  /// Returns a sweeping linear gradient whose highlight position is driven
  /// by [shimmerController].
  Gradient shimmerGradient(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final baseColor = isDark
        ? Colors.white.withValues(alpha: 0.06)
        : AppColors.greyLight.withValues(alpha: 0.3);
    final highlightColor = isDark
        ? Colors.white.withValues(alpha: 0.14)
        : AppColors.greyLight.withValues(alpha: 0.6);

    final value = shimmerController.value;
    // Slide the gradient across the widget from left (-1) to right (2).
    final start = -1.0 + 3.0 * value;

    return LinearGradient(
      begin: Alignment(start, -0.3),
      end: Alignment(start + 1.0, 0.3),
      colors: [baseColor, highlightColor, baseColor],
      stops: const [0.0, 0.5, 1.0],
    );
  }
}

// ---------------------------------------------------------------------------
// 1. ShimmerBox
// ---------------------------------------------------------------------------

/// A basic animated shimmer rectangle placeholder.
class ShimmerBox extends StatefulWidget {
  const ShimmerBox({
    super.key,
    required this.width,
    required this.height,
    this.borderRadius = 12,
  });

  final double width;
  final double height;
  final double borderRadius;

  @override
  State<ShimmerBox> createState() => _ShimmerBoxState();
}

class _ShimmerBoxState extends State<ShimmerBox>
    with SingleTickerProviderStateMixin, ShimmerAnimationMixin {
  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return AnimatedBuilder(
      animation: shimmerController,
      builder: (context, _) {
        return Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(widget.borderRadius),
            color: isDark ? const Color(0xFF2A2F45) : AppColors.greyLight,
            gradient: shimmerGradient(context),
          ),
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// 2. ShimmerCircle
// ---------------------------------------------------------------------------

/// Circular shimmer placeholder (e.g. for avatars).
class ShimmerCircle extends StatefulWidget {
  const ShimmerCircle({super.key, required this.size});

  final double size;

  @override
  State<ShimmerCircle> createState() => _ShimmerCircleState();
}

class _ShimmerCircleState extends State<ShimmerCircle>
    with SingleTickerProviderStateMixin, ShimmerAnimationMixin {
  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return AnimatedBuilder(
      animation: shimmerController,
      builder: (context, _) {
        return Container(
          width: widget.size,
          height: widget.size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: isDark ? const Color(0xFF2A2F45) : AppColors.greyLight,
            gradient: shimmerGradient(context),
          ),
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// 3. ShimmerText
// ---------------------------------------------------------------------------

/// Shimmer lines simulating a block of text.
class ShimmerText extends StatefulWidget {
  const ShimmerText({
    super.key,
    this.lines = 3,
    this.width,
    this.lineHeight = 14,
    this.lineSpacing = 10,
  });

  final int lines;
  final double? width;
  final double lineHeight;
  final double lineSpacing;

  @override
  State<ShimmerText> createState() => _ShimmerTextState();
}

class _ShimmerTextState extends State<ShimmerText>
    with SingleTickerProviderStateMixin, ShimmerAnimationMixin {
  /// Each successive line is narrower to mimic natural text.
  double _lineFraction(int index) {
    const fractions = [1.0, 0.80, 0.60, 0.45, 0.70];
    return fractions[index % fractions.length];
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final totalWidth =
        widget.width ?? MediaQuery.sizeOf(context).width * 0.85;

    return AnimatedBuilder(
      animation: shimmerController,
      builder: (context, _) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: List.generate(widget.lines, (i) {
            return Padding(
              padding: EdgeInsets.only(
                bottom: i < widget.lines - 1 ? widget.lineSpacing : 0,
              ),
              child: Container(
                width: totalWidth * _lineFraction(i),
                height: widget.lineHeight,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(6),
                  color:
                      isDark ? const Color(0xFF2A2F45) : AppColors.greyLight,
                  gradient: shimmerGradient(context),
                ),
              ),
            );
          }),
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// 4. ShimmerCard
// ---------------------------------------------------------------------------

/// Card skeleton: image area (16:9) + text lines.
class ShimmerCard extends StatefulWidget {
  const ShimmerCard({
    super.key,
    this.width,
    this.height,
  });

  final double? width;
  final double? height;

  @override
  State<ShimmerCard> createState() => _ShimmerCardState();
}

class _ShimmerCardState extends State<ShimmerCard>
    with SingleTickerProviderStateMixin, ShimmerAnimationMixin {
  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardWidth =
        widget.width ?? MediaQuery.sizeOf(context).width * 0.44;
    final imageHeight = cardWidth * 9 / 16;
    final baseColor =
        isDark ? const Color(0xFF2A2F45) : AppColors.greyLight;

    return AnimatedBuilder(
      animation: shimmerController,
      builder: (context, _) {
        final gradient = shimmerGradient(context);

        return Container(
          width: cardWidth,
          height: widget.height,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            color: isDark ? const Color(0xFF1E2337) : Colors.white,
            boxShadow: isDark
                ? null
                : [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.04),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              // Image placeholder
              Container(
                width: cardWidth,
                height: imageHeight,
                decoration: BoxDecoration(
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(16),
                  ),
                  color: baseColor,
                  gradient: gradient,
                ),
              ),
              // Text lines
              Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: cardWidth * 0.75,
                      height: 12,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(6),
                        color: baseColor,
                        gradient: gradient,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      width: cardWidth * 0.55,
                      height: 12,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(6),
                        color: baseColor,
                        gradient: gradient,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      width: cardWidth * 0.35,
                      height: 12,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(6),
                        color: baseColor,
                        gradient: gradient,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// 5. ShimmerStoreCard
// ---------------------------------------------------------------------------

/// Horizontal list-tile skeleton: avatar circle + text lines + badge.
class ShimmerStoreCard extends StatefulWidget {
  const ShimmerStoreCard({super.key});

  @override
  State<ShimmerStoreCard> createState() => _ShimmerStoreCardState();
}

class _ShimmerStoreCardState extends State<ShimmerStoreCard>
    with SingleTickerProviderStateMixin, ShimmerAnimationMixin {
  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final baseColor =
        isDark ? const Color(0xFF2A2F45) : AppColors.greyLight;

    return AnimatedBuilder(
      animation: shimmerController,
      builder: (context, _) {
        final gradient = shimmerGradient(context);

        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            color: isDark ? const Color(0xFF1E2337) : Colors.white,
            boxShadow: isDark
                ? null
                : [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.04),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ],
          ),
          child: Row(
            children: [
              // Avatar circle
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: baseColor,
                  gradient: gradient,
                ),
              ),
              const SizedBox(width: 14),
              // Text lines
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 140,
                      height: 13,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(6),
                        color: baseColor,
                        gradient: gradient,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      width: 100,
                      height: 11,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(6),
                        color: baseColor,
                        gradient: gradient,
                      ),
                    ),
                  ],
                ),
              ),
              // Badge
              Container(
                width: 52,
                height: 24,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  color: baseColor,
                  gradient: gradient,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// 6. ShimmerReelCard
// ---------------------------------------------------------------------------

/// Tall card skeleton mimicking a reel/story thumbnail (9:16 ratio).
class ShimmerReelCard extends StatefulWidget {
  const ShimmerReelCard({
    super.key,
    this.width,
  });

  final double? width;

  @override
  State<ShimmerReelCard> createState() => _ShimmerReelCardState();
}

class _ShimmerReelCardState extends State<ShimmerReelCard>
    with SingleTickerProviderStateMixin, ShimmerAnimationMixin {
  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardWidth =
        widget.width ?? MediaQuery.sizeOf(context).width * 0.32;
    final cardHeight = cardWidth * 16 / 9;
    final baseColor =
        isDark ? const Color(0xFF2A2F45) : AppColors.greyLight;

    return AnimatedBuilder(
      animation: shimmerController,
      builder: (context, _) {
        final gradient = shimmerGradient(context);

        return Container(
          width: cardWidth,
          height: cardHeight,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            color: baseColor,
            gradient: gradient,
          ),
          child: Stack(
            children: [
              // Bottom overlay area for title / author
              Positioned(
                left: 10,
                right: 10,
                bottom: 12,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: cardWidth * 0.65,
                      height: 10,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(5),
                        color: Colors.white.withValues(alpha: 0.15),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      width: cardWidth * 0.40,
                      height: 10,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(5),
                        color: Colors.white.withValues(alpha: 0.10),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// 7. ShimmerGrid
// ---------------------------------------------------------------------------

/// A grid of [ShimmerCard] widgets.
class ShimmerGrid extends StatelessWidget {
  const ShimmerGrid({
    super.key,
    this.crossAxisCount = 2,
    this.itemCount = 6,
    this.padding = const EdgeInsets.symmetric(horizontal: 16),
    this.mainAxisSpacing = 14,
    this.crossAxisSpacing = 14,
    this.childAspectRatio,
  });

  final int crossAxisCount;
  final int itemCount;
  final EdgeInsetsGeometry padding;
  final double mainAxisSpacing;
  final double crossAxisSpacing;
  final double? childAspectRatio;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: GridView.builder(
        physics: const NeverScrollableScrollPhysics(),
        shrinkWrap: true,
        itemCount: itemCount,
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: crossAxisCount,
          mainAxisSpacing: mainAxisSpacing,
          crossAxisSpacing: crossAxisSpacing,
          childAspectRatio: childAspectRatio ?? 0.72,
        ),
        itemBuilder: (context, index) {
          return const ShimmerCard();
        },
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 8. ShimmerHorizontalList
// ---------------------------------------------------------------------------

/// A horizontally scrolling row of shimmer cards.
class ShimmerHorizontalList extends StatelessWidget {
  const ShimmerHorizontalList({
    super.key,
    this.itemCount = 4,
    this.itemWidth,
    this.itemHeight,
    this.padding = const EdgeInsets.symmetric(horizontal: 16),
    this.spacing = 12,
  });

  final int itemCount;
  final double? itemWidth;
  final double? itemHeight;
  final EdgeInsetsGeometry padding;
  final double spacing;

  @override
  Widget build(BuildContext context) {
    final width =
        itemWidth ?? MediaQuery.sizeOf(context).width * 0.40;
    final height = itemHeight ?? width * 1.4;

    return SizedBox(
      height: height,
      child: ListView.separated(
        padding: padding,
        scrollDirection: Axis.horizontal,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: itemCount,
        separatorBuilder: (_, _) => SizedBox(width: spacing),
        itemBuilder: (context, index) {
          return ShimmerCard(width: width, height: height);
        },
      ),
    );
  }
}
