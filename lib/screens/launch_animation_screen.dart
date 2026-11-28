import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

/// Animated Cupid intro shown once when the app starts.
///
/// The native splash shows the gradient tile with the heart only. This screen
/// starts from that exact frame, then:
///   1. the arrow flies in diagonally from the bottom-left corner and passes
///      behind the heart,
///   2. the heart "thumps" on impact, the spark twinkles and tiny sparks burst,
///   3. a light sheen sweeps across the tile and the wordmark rises in,
///   4. everything fades out to reveal [next], which has been building
///      underneath the whole time (so auth/onboarding is ready instantly).
///
/// Tap anywhere to skip. Respects the system "reduce motion" setting.
class LaunchAnimationScreen extends StatefulWidget {
  final Widget next;
  const LaunchAnimationScreen({super.key, required this.next});

  @override
  State<LaunchAnimationScreen> createState() => _LaunchAnimationScreenState();
}

class _LaunchAnimationScreenState extends State<LaunchAnimationScreen>
    with SingleTickerProviderStateMixin {
  /// Total length of the intro, in seconds.
  static const double _total = 2.6;

  /// When the fade-out to the app starts, in seconds.
  static const double _exitStart = 2.15;

  /// Must match the native splash: a 1152px image shown at 288dp with the
  /// tile drawn at 54% of it.
  static const double _tileSize = 288 * 0.54;

  late final AnimationController _controller;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: (_total * 1000).round()),
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed && mounted) {
          setState(() => _done = true);
        }
      });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_controller.isAnimating || _controller.value > 0) return;
    if (MediaQuery.of(context).disableAnimations) {
      // Reduce motion: show the finished logo briefly, then fade straight out.
      _controller.value = _exitStart / _total;
      Future.delayed(const Duration(milliseconds: 500), () {
        if (mounted) _controller.forward();
      });
    } else {
      _controller.forward();
    }
  }

  void _skip() {
    const exitValue = _exitStart / _total;
    if (_controller.value < exitValue) {
      _controller.value = exitValue;
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        widget.next,
        if (!_done)
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _skip,
            child: AnimatedBuilder(
              animation: _controller,
              builder: (context, _) {
                final t = _controller.value * _total;
                final exit = _ease(_seg(t, _exitStart, _total),
                    Curves.easeInOutCubic);
                return Opacity(
                  opacity: 1 - exit,
                  child: _IntroFrame(
                    t: t,
                    exit: exit,
                    tileSize: _tileSize,
                  ),
                );
              },
            ),
          ),
      ],
    );
  }
}

class _IntroFrame extends StatelessWidget {
  final double t;
  final double exit;
  final double tileSize;

  const _IntroFrame({
    required this.t,
    required this.exit,
    required this.tileSize,
  });

  @override
  Widget build(BuildContext context) {
    final words = _ease(_seg(t, 1.0, 1.55), Curves.easeOutCubic);
    final tagline = _ease(_seg(t, 1.25, 1.8), Curves.easeOutCubic);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Material(
        color: Colors.white,
        child: LayoutBuilder(
          builder: (context, box) {
            final wordTop = box.maxHeight / 2 + tileSize / 2 + 30;
            return Stack(
              children: [
                Center(
                  child: Transform.scale(
                    scale: 1 + 0.06 * exit,
                    child: SizedBox.square(
                      dimension: tileSize,
                      child: CustomPaint(painter: _CupidPainter(t)),
                    ),
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  top: wordTop,
                  child: Column(
                    children: [
                      Opacity(
                        opacity: words,
                        child: Transform.translate(
                          offset: Offset(0, 14 * (1 - words)),
                          child: Text.rich(
                            TextSpan(children: [
                              TextSpan(
                                text: 'Spark',
                                style: GoogleFonts.fraunces(
                                  fontSize: 34,
                                  fontWeight: FontWeight.w500,
                                  color: const Color(0xFF1C1915),
                                  letterSpacing: -0.6,
                                ),
                              ),
                              TextSpan(
                                text: 'Mate',
                                style: GoogleFonts.fraunces(
                                  fontSize: 34,
                                  fontWeight: FontWeight.w500,
                                  fontStyle: FontStyle.italic,
                                  color: const Color(0xFFE5426B),
                                  letterSpacing: -0.6,
                                ),
                              ),
                            ]),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Opacity(
                        opacity: tagline,
                        child: Transform.translate(
                          offset: Offset(0, 10 * (1 - tagline)),
                          child: Text(
                            'FIND YOUR SPARK',
                            style: GoogleFonts.inter(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 2.6,
                              color: const Color(0xFF8A8178),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Paints the Cupid icon in a 100x100 design space (same geometry as
/// assets/branding/cupid_icon.svg), animated by time [t] in seconds.
class _CupidPainter extends CustomPainter {
  final double t;
  _CupidPainter(this.t);

  static const _cream = Color(0xFFF5F0E8);
  static const _sparkColor = Color(0xFFEE4F64);
  static const _gradA = Color(0xFFFF8F6E);
  static const _gradB = Color(0xFFE5426B);

  /// Unit vector of the arrow's flight, bottom-left to top-right.
  static final Offset _dir = () {
    const d = Offset(59, -53);
    return d / d.distance;
  }();

  /// Arrow starts this far back along its flight path (fully off the tile).
  static const double _travel = 125;

  // Timeline (seconds).
  static const double _flyStart = 0.18;
  static const double _flyEnd = 0.78;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 100);

    final tile = RRect.fromRectAndRadius(
      const Rect.fromLTWH(0, 0, 100, 100),
      const Radius.circular(22.5),
    );

    // Soft coloured glow under the tile (fades in, native splash has none).
    final glow = _ease(_seg(t, 0.1, 0.9), Curves.easeOut);
    if (glow > 0) {
      canvas.drawRRect(
        tile.shift(const Offset(0, 7)),
        Paint()
          ..color = _gradB.withValues(alpha: 0.28 * glow)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9),
      );
    }

    // Tile.
    canvas.drawRRect(
      tile,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [_gradA, _gradB],
        ).createShader(const Rect.fromLTWH(0, 0, 100, 100)),
    );

    canvas.save();
    canvas.clipRRect(tile);

    // Arrow: flies in, then a short decaying quiver on impact.
    final fly = _ease(_seg(t, _flyStart, _flyEnd), Curves.easeOutQuart);
    double back = _travel * (1 - fly);
    if (t > _flyEnd) {
      final tau = t - _flyEnd;
      back += 1.6 * math.exp(-7 * tau) * math.sin(2 * math.pi * 6 * tau);
    }
    if (t >= _flyStart) {
      canvas.save();
      canvas.translate(-_dir.dx * back, -_dir.dy * back);
      _drawArrow(canvas, fly);
      canvas.restore();
    }

    // Burst of tiny sparks from the heart on impact.
    _drawBurst(canvas);

    // Light sheen sweeping across the tile.
    final sheen = _seg(t, 1.15, 1.85);
    if (sheen > 0 && sheen < 1) {
      final shift = -110 + 220 * Curves.easeInOutSine.transform(sheen);
      canvas.drawRect(
        const Rect.fromLTWH(0, 0, 100, 100),
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Colors.white.withValues(alpha: 0),
              Colors.white.withValues(alpha: 0.26),
              Colors.white.withValues(alpha: 0),
            ],
            stops: const [0.38, 0.5, 0.62],
          ).createShader(Rect.fromLTWH(shift, shift, 100, 100)),
      );
    }
    canvas.restore(); // tile clip

    // Heart, on top of the arrow, with a thump on impact.
    final thumpT = _seg(t, _flyEnd - 0.04, _flyEnd + 0.46);
    final thump = thumpT <= 0 || thumpT >= 1
        ? 1.0
        : 1 + 0.15 * math.sin(thumpT * math.pi * 2) * (1 - thumpT);
    canvas.save();
    canvas.translate(52, 52);
    canvas.scale(thump);
    canvas.translate(-52, -52);
    canvas.drawPath(_heartPath(), Paint()..color = _cream);

    // Spark: twinkles (quarter turn + pop) right after impact.
    final tw = _seg(t, _flyEnd, _flyEnd + 0.55);
    final twEase = Curves.easeInOutCubic.transform(tw);
    final pop = 1 + 0.45 * math.sin(tw * math.pi);
    if (tw > 0 && tw < 1) {
      canvas.drawCircle(
        const Offset(52, 50),
        11,
        Paint()
          ..color = _sparkColor.withValues(alpha: 0.35 * math.sin(tw * math.pi))
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
      );
    }
    canvas.save();
    canvas.translate(52, 50);
    canvas.rotate(twEase * math.pi / 2);
    canvas.scale(pop);
    canvas.drawPath(_sparkPath(0, 0, 9), Paint()..color = _sparkColor);
    canvas.restore();
    canvas.restore(); // heart transform

    canvas.restore(); // scale
  }

  void _drawArrow(Canvas canvas, double fly) {
    final stroke = Paint()
      ..color = _cream
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round;

    // Faint motion trail while the arrow is still moving fast.
    final speed = 1 - fly;
    if (speed > 0.05) {
      final trail = Paint()
        ..shader = LinearGradient(
          colors: [_cream.withValues(alpha: 0), _cream.withValues(alpha: 0.45 * speed)],
        ).createShader(Rect.fromPoints(
          const Offset(21, 77) - _dir * 40,
          const Offset(21, 77),
        ))
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(const Offset(21, 77) - _dir * 40, const Offset(21, 77), trail);
    }

    canvas.drawLine(const Offset(21, 77), const Offset(80, 24), stroke);
    final fletch = Path()
      ..moveTo(21, 77)
      ..lineTo(14, 77)
      ..moveTo(21, 77)
      ..lineTo(21, 84)
      ..moveTo(26, 72.5)
      ..lineTo(19, 72.5)
      ..moveTo(26, 72.5)
      ..lineTo(26, 79.5);
    canvas.drawPath(fletch, stroke);
    canvas.drawPath(
      Path()
        ..moveTo(86, 18.5)
        ..lineTo(82.6, 28.2)
        ..lineTo(76, 20.8)
        ..close(),
      Paint()..color = _cream,
    );
  }

  void _drawBurst(Canvas canvas) {
    final u = _seg(t, _flyEnd, _flyEnd + 0.7);
    if (u <= 0 || u >= 1) return;
    final e = Curves.easeOutCubic.transform(u);
    final paint = Paint()..color = _cream.withValues(alpha: 1 - u);
    const count = 7;
    for (var i = 0; i < count; i++) {
      final a = -math.pi / 2 + i * 2 * math.pi / count + 0.25;
      final r = 30 + 16 * e;
      final c = Offset(52 + r * math.cos(a), 51 + r * math.sin(a));
      final s = (i.isEven ? 3.4 : 2.4) * (1 - 0.6 * u);
      canvas.drawPath(_sparkPath(c.dx, c.dy, s), paint);
    }
  }

  /// Heart from the SVG: translate(52 52) scale(.82) translate(-50 -51).
  static Path _heartPath() {
    Offset h(double x, double y) =>
        Offset(52 + 0.82 * (x - 50), 52 + 0.82 * (y - 51));
    final p0 = h(50, 80);
    final path = Path()..moveTo(p0.dx, p0.dy);
    void c(double x1, double y1, double x2, double y2, double x, double y) {
      final a = h(x1, y1), b = h(x2, y2), d = h(x, y);
      path.cubicTo(a.dx, a.dy, b.dx, b.dy, d.dx, d.dy);
    }

    c(22, 62, 16, 44, 22, 33);
    c(28, 22, 44, 22, 50, 34);
    c(56, 22, 72, 22, 78, 33);
    c(84, 44, 78, 62, 50, 80);
    return path..close();
  }

  /// Four-point spark centred on (cx, cy) with radius r.
  static Path _sparkPath(double cx, double cy, double r) {
    final k = r * 0.11;
    return Path()
      ..moveTo(cx, cy - r)
      ..quadraticBezierTo(cx + k, cy - k, cx + r, cy)
      ..quadraticBezierTo(cx + k, cy + k, cx, cy + r)
      ..quadraticBezierTo(cx - k, cy + k, cx - r, cy)
      ..quadraticBezierTo(cx - k, cy - k, cx, cy - r)
      ..close();
  }

  @override
  bool shouldRepaint(_CupidPainter old) => old.t != t;
}

/// Progress (0..1) of time [t] through the window [start, end].
double _seg(double t, double start, double end) =>
    ((t - start) / (end - start)).clamp(0.0, 1.0);

double _ease(double v, Curve curve) => curve.transform(v);
