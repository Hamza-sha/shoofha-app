import 'dart:math';
import 'package:flutter/material.dart';
import 'package:shoofha/core/theme/app_colors.dart';

// ---------------------------------------------------------------------------
// 1. ConfettiOverlay
// ---------------------------------------------------------------------------

class _ConfettiParticle {
  final Color color;
  final double size;
  final double angle; // radians
  final double speed; // px / s
  final bool isRect;

  _ConfettiParticle({
    required this.color,
    required this.size,
    required this.angle,
    required this.speed,
    required this.isRect,
  });
}

class ConfettiOverlay {
  static void show(BuildContext context) {
    final overlay = Overlay.of(context);
    late OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => _ConfettiWidget(onDone: () {
        entry.remove();
      }),
    );
    overlay.insert(entry);
  }
}

class _ConfettiWidget extends StatefulWidget {
  final VoidCallback onDone;
  const _ConfettiWidget({required this.onDone});

  @override
  State<_ConfettiWidget> createState() => _ConfettiWidgetState();
}

class _ConfettiWidgetState extends State<_ConfettiWidget>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final List<_ConfettiParticle> _particles;
  final _rng = Random();

  static const _colors = [
    AppColors.teal,
    AppColors.orange,
    AppColors.purple,
    AppColors.navy,
  ];

  @override
  void initState() {
    super.initState();
    _particles = List.generate(25, (_) {
      return _ConfettiParticle(
        color: _colors[_rng.nextInt(_colors.length)],
        size: 3.0 + _rng.nextDouble() * 5.0,
        angle: _rng.nextDouble() * 2 * pi,
        speed: 200 + _rng.nextDouble() * 400,
        isRect: _rng.nextBool(),
      );
    });

    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )
      ..addStatusListener((s) {
        if (s == AnimationStatus.completed) {
          widget.onDone();
        }
      })
      ..forward();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    return IgnorePointer(
      child: SizedBox.expand(
        child: AnimatedBuilder(
          animation: _ctrl,
          builder: (context, _) {
            return CustomPaint(
              size: size,
              painter: _ConfettiPainter(
                particles: _particles,
                progress: _ctrl.value,
              ),
            );
          },
        ),
      ),
    );
  }
}

class _ConfettiPainter extends CustomPainter {
  final List<_ConfettiParticle> particles;
  final double progress;

  _ConfettiPainter({required this.particles, required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final gravity = 600.0 * progress * progress;

    final opacity = progress > 0.7
        ? ((1.0 - progress) / 0.3).clamp(0.0, 1.0)
        : 1.0;

    for (final p in particles) {
      final dx = cos(p.angle) * p.speed * progress;
      final dy = sin(p.angle) * p.speed * progress + gravity;
      final pos = center + Offset(dx, dy);

      final paint = Paint()
        ..color = p.color.withValues(alpha: opacity)
        ..style = PaintingStyle.fill;

      if (p.isRect) {
        canvas.drawRect(
          Rect.fromCenter(center: pos, width: p.size, height: p.size * 0.6),
          paint,
        );
      } else {
        canvas.drawCircle(pos, p.size / 2, paint);
      }
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter old) => old.progress != progress;
}

// ---------------------------------------------------------------------------
// 2. SparkleEffect
// ---------------------------------------------------------------------------

class SparkleEffect {
  static void show(BuildContext context, {Offset? position}) {
    final overlay = Overlay.of(context);
    late OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => _SparkleWidget(
        position: position,
        onDone: () {
          entry.remove();
        },
      ),
    );
    overlay.insert(entry);
  }
}

class _SparkleWidget extends StatefulWidget {
  final Offset? position;
  final VoidCallback onDone;
  const _SparkleWidget({this.position, required this.onDone});

  @override
  State<_SparkleWidget> createState() => _SparkleWidgetState();
}

class _SparkleWidgetState extends State<_SparkleWidget>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final List<_Sparkle> _sparkles;
  final _rng = Random();

  @override
  void initState() {
    super.initState();
    final count = 5 + _rng.nextInt(4); // 5-8
    _sparkles = List.generate(count, (_) {
      return _Sparkle(
        angle: _rng.nextDouble() * 2 * pi,
        distance: 20 + _rng.nextDouble() * 30,
        size: 4 + _rng.nextDouble() * 4,
        color: [
          AppColors.orange,
          AppColors.teal,
          AppColors.purple,
          Colors.amber,
        ][_rng.nextInt(4)],
      );
    });

    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    )
      ..addStatusListener((s) {
        if (s == AnimationStatus.completed) {
          widget.onDone();
        }
      })
      ..forward();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final screenSize = MediaQuery.of(context).size;
    final center = widget.position ??
        Offset(screenSize.width / 2, screenSize.height / 2);

    return IgnorePointer(
      child: SizedBox.expand(
        child: AnimatedBuilder(
          animation: _ctrl,
          builder: (context, _) {
            return CustomPaint(
              size: screenSize,
              painter: _SparklePainter(
                sparkles: _sparkles,
                center: center,
                progress: _ctrl.value,
              ),
            );
          },
        ),
      ),
    );
  }
}

class _Sparkle {
  final double angle;
  final double distance;
  final double size;
  final Color color;
  _Sparkle({
    required this.angle,
    required this.distance,
    required this.size,
    required this.color,
  });
}

class _SparklePainter extends CustomPainter {
  final List<_Sparkle> sparkles;
  final Offset center;
  final double progress;

  _SparklePainter({
    required this.sparkles,
    required this.center,
    required this.progress,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final scale = progress < 0.4 ? (progress / 0.4) : 1.0;
    final opacity = progress < 0.4
        ? 1.0
        : ((1.0 - progress) / 0.6).clamp(0.0, 1.0);

    for (final s in sparkles) {
      final dist = s.distance * scale;
      final pos = center + Offset(cos(s.angle) * dist, sin(s.angle) * dist);
      final currentSize = s.size * scale;

      final paint = Paint()
        ..color = s.color.withValues(alpha: opacity)
        ..style = PaintingStyle.fill;

      _drawStar(canvas, pos, currentSize, paint);
    }
  }

  void _drawStar(Canvas canvas, Offset center, double size, Paint paint) {
    final path = Path();
    final half = size / 2;
    final arm = half * 0.35;

    path.moveTo(center.dx, center.dy - half);
    path.lineTo(center.dx + arm, center.dy - arm);
    path.lineTo(center.dx + half, center.dy);
    path.lineTo(center.dx + arm, center.dy + arm);
    path.lineTo(center.dx, center.dy + half);
    path.lineTo(center.dx - arm, center.dy + arm);
    path.lineTo(center.dx - half, center.dy);
    path.lineTo(center.dx - arm, center.dy - arm);
    path.close();

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_SparklePainter old) => old.progress != progress;
}

// ---------------------------------------------------------------------------
// 3. BadgeUnlock
// ---------------------------------------------------------------------------

class BadgeUnlock {
  static void show(BuildContext context, String text) {
    final overlay = Overlay.of(context);
    late OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => _BadgeWidget(text: text, onDone: () {
        entry.remove();
      }),
    );
    overlay.insert(entry);
  }
}

class _BadgeWidget extends StatefulWidget {
  final String text;
  final VoidCallback onDone;
  const _BadgeWidget({required this.text, required this.onDone});

  @override
  State<_BadgeWidget> createState() => _BadgeWidgetState();
}

class _BadgeWidgetState extends State<_BadgeWidget>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<Offset> _position;

  // 0.0 -> 0.2  slide in
  // 0.2 -> 0.8  hold
  // 0.8 -> 1.0  slide out
  static const _totalDuration = Duration(milliseconds: 2500);

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: _totalDuration)
      ..addStatusListener((s) {
        if (s == AnimationStatus.completed) {
          widget.onDone();
        }
      })
      ..forward();

    _position = TweenSequence<Offset>([
      TweenSequenceItem(
        tween: Tween(
          begin: const Offset(0, -2.0),
          end: Offset.zero,
        ).chain(CurveTween(curve: Curves.easeOut)),
        weight: 20,
      ),
      TweenSequenceItem(
        tween: ConstantTween(Offset.zero),
        weight: 60,
      ),
      TweenSequenceItem(
        tween: Tween(
          begin: Offset.zero,
          end: const Offset(0, -2.0),
        ).chain(CurveTween(curve: Curves.easeIn)),
        weight: 20,
      ),
    ]).animate(_ctrl);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final topPadding = MediaQuery.of(context).padding.top;

    return IgnorePointer(
      child: Align(
        alignment: Alignment.topCenter,
        child: Padding(
          padding: EdgeInsets.only(top: topPadding + 16),
          child: SlideTransition(
            position: _position,
            child: Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [AppColors.navy, AppColors.purple],
                ),
                borderRadius: BorderRadius.circular(24),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.navy.withValues(alpha: 0.3),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Text(
                widget.text,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 4. CelebrationController
// ---------------------------------------------------------------------------

class CelebrationController {
  static void onFirstLike(BuildContext context) {
    ConfettiOverlay.show(context);
  }

  static void onFollow(BuildContext context) {
    BadgeUnlock.show(context, '\u2728 \u0645\u062a\u0627\u0628\u0639 \u062c\u062f\u064a\u062f');
  }

  static void onSave(BuildContext context) {
    SparkleEffect.show(context);
  }

  static void onAddToCart(BuildContext context) {
    SparkleEffect.show(context);
    BadgeUnlock.show(context, '\u0623\u064f\u0636\u064a\u0641 \u0644\u0644\u0633\u0644\u0629 \uD83D\uDED2');
  }

  static void onOrderComplete(BuildContext context) {
    ConfettiOverlay.show(context);
  }
}
