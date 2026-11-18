import 'package:flutter/material.dart';
import 'dart:math';
import 'package:sparkmate/theme/app_colors.dart';

/// Premium heart sparkle animation — shown on swipe right.
///
/// Design principles:
///  - Rose-red hearts (#D6244D), NOT cartoon red
///  - Small (10–20px), varying sizes for depth
///  - Drift upward + slight lateral spread, no full-circle burst
///  - Fade out + scale down simultaneously
///  - Entire animation < 750ms — quick and elegant
///  - Soft "LIKED" stamp fades in then out
class LikeHeartAnimation extends StatefulWidget {
  final Widget child;

  const LikeHeartAnimation({super.key, required this.child});

  @override
  State<LikeHeartAnimation> createState() => LikeHeartAnimationState();
}

class LikeHeartAnimationState extends State<LikeHeartAnimation>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  final List<_HeartParticle> _particles = [];
  bool _visible = false;
  final _random = Random();

  // Stamp animation
  late Animation<double> _stampOpacity;
  late Animation<double> _stampScale;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 750),
    );

    // LIKED stamp: fade in quickly, hold, fade out
    _stampOpacity = TweenSequence([
      TweenSequenceItem(tween: Tween(begin: 0.0, end: 1.0), weight: 20),
      TweenSequenceItem(tween: Tween(begin: 1.0, end: 1.0), weight: 50),
      TweenSequenceItem(tween: Tween(begin: 1.0, end: 0.0), weight: 30),
    ]).animate(CurvedAnimation(
      parent: _controller,
      curve: Curves.easeInOut,
    ));

    _stampScale = TweenSequence([
      TweenSequenceItem(tween: Tween(begin: 0.6, end: 1.0), weight: 20),
      TweenSequenceItem(tween: Tween(begin: 1.0, end: 1.0), weight: 50),
      TweenSequenceItem(tween: Tween(begin: 1.0, end: 0.95), weight: 30),
    ]).animate(CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOut,
    ));
  }

  /// Call this to trigger the animation
  void play() {
    if (!mounted) return;

    // Generate fresh particles each time
    _particles.clear();
    for (int i = 0; i < 10; i++) {
      _particles.add(_HeartParticle(
        // Drift upward with slight left/right spread
        angle: -pi / 2 + (_random.nextDouble() - 0.5) * pi * 0.7,
        speed: 60 + _random.nextDouble() * 100,
        size: 10 + _random.nextDouble() * 12,
        delay: _random.nextDouble() * 0.25, // staggered start
      ));
    }

    setState(() => _visible = true);
    _controller.reset();
    _controller.forward().then((_) {
      if (mounted) setState(() => _visible = false);
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        widget.child,
        if (_visible)
          Positioned.fill(
            child: IgnorePointer(
              child: AnimatedBuilder(
                animation: _controller,
                builder: (context, _) {
                  return CustomPaint(
                    painter: _HeartPainter(
                      particles: _particles,
                      progress: _controller.value,
                    ),
                    child: _buildLikedStamp(),
                  );
                },
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildLikedStamp() {
    return Center(
      child: Transform.scale(
        scale: _stampScale.value,
        child: Opacity(
          opacity: _stampOpacity.value,
          child: Container(
            padding: const EdgeInsets.symmetric(
                horizontal: 28, vertical: 10),
            decoration: BoxDecoration(
              border: Border.all(
                color: AppColors.primary,
                width: 3,
              ),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Text(
              'LIKED',
              style: TextStyle(
                color: AppColors.primary,
                fontSize: 36,
                fontWeight: FontWeight.w900,
                letterSpacing: 4,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ─── Custom Painter for heart particles ───────────────────────────────────────

class _HeartPainter extends CustomPainter {
  final List<_HeartParticle> particles;
  final double progress;

  _HeartPainter({required this.particles, required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height * 0.45);

    for (final p in particles) {
      // Staggered: each particle starts at its own delay
      final particleProgress =
          ((progress - p.delay) / (1.0 - p.delay)).clamp(0.0, 1.0);

      if (particleProgress <= 0) continue;

      // Ease out movement
      final easedProgress =
          Curves.easeOut.transform(particleProgress);

      final dx = cos(p.angle) * p.speed * easedProgress;
      final dy = sin(p.angle) * p.speed * easedProgress;

      // Fade out in last 40%
      final opacity =
          (1.0 - (particleProgress > 0.6
                  ? (particleProgress - 0.6) / 0.4
                  : 0.0))
              .clamp(0.0, 1.0);

      // Scale down slightly as they drift
      final scale = 1.0 - particleProgress * 0.3;

      final paint = Paint()
        ..color = AppColors.primary.withValues(alpha: opacity)
        ..style = PaintingStyle.fill;

      canvas.save();
      canvas.translate(center.dx + dx, center.dy + dy);
      canvas.scale(scale);
      _drawHeart(canvas, paint, p.size);
      canvas.restore();
    }
  }

  /// Draws a filled heart shape centered at (0, 0)
  void _drawHeart(Canvas canvas, Paint paint, double size) {
    final path = Path();
    final s = size / 2;

    // Heart shape using cubic bezier curves
    path.moveTo(0, s * 0.35);
    path.cubicTo(-s * 0.05, s * 0.1, -s * 0.6, -s * 0.1, -s * 0.6, -s * 0.35);
    path.cubicTo(-s * 0.6, -s * 0.7, 0, -s * 0.85, 0, -s * 0.5);
    path.cubicTo(0, -s * 0.85, s * 0.6, -s * 0.7, s * 0.6, -s * 0.35);
    path.cubicTo(s * 0.6, -s * 0.1, s * 0.05, s * 0.1, 0, s * 0.35);
    path.close();

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_HeartPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

class _HeartParticle {
  final double angle;
  final double speed;
  final double size;
  final double delay;

  _HeartParticle({
    required this.angle,
    required this.speed,
    required this.size,
    required this.delay,
  });
}
