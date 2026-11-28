import 'package:flutter/material.dart';
import 'dart:math';
import 'package:sparkmate/theme/app_colors.dart';

/// Full-screen Super Like burst animation overlay.
/// Usage: Navigator.push(context, PageRouteBuilder(...))
/// or call SuperLikeAnimation.show(context)
class SuperLikeAnimation extends StatefulWidget {
  final String name;
  final String? photoUrl;
  final VoidCallback onComplete;

  const SuperLikeAnimation({
    super.key,
    required this.name,
    this.photoUrl,
    required this.onComplete,
  });

  /// Convenience method to show the animation as an overlay without blocking interactions
  static void show(BuildContext context,
      {required String name, String? photoUrl}) {
    late OverlayEntry overlayEntry;
    
    overlayEntry = OverlayEntry(
      builder: (context) => Positioned.fill(
        child: IgnorePointer(
          child: SuperLikeAnimation(
            name: name, 
            photoUrl: photoUrl,
            onComplete: () {
              overlayEntry.remove();
            },
          ),
        ),
      ),
    );
    
    Overlay.of(context).insert(overlayEntry);
  }

  @override
  State<SuperLikeAnimation> createState() => _SuperLikeAnimationState();
}

class _SuperLikeAnimationState extends State<SuperLikeAnimation>
    with TickerProviderStateMixin {
  late AnimationController _starController;
  late AnimationController _burstController;
  late Animation<double> _starScale;
  late Animation<double> _starOpacity;
  late Animation<double> _burstRadius;
  late Animation<double> _textOpacity;

  final List<_Particle> _particles = [];
  final _random = Random();

  @override
  void initState() {
    super.initState();

    // Generate particles
    for (int i = 0; i < 20; i++) {
      _particles.add(_Particle(
        angle: _random.nextDouble() * 2 * pi,
        speed: 100 + _random.nextDouble() * 200,
        size: 4 + _random.nextDouble() * 8,
        color: [
          Colors.white,
          const Color(0xFFD9D9D9),
          const Color(0xFF9E9E9E),
          AppColors.goldBright,
          Colors.white70,
        ][_random.nextInt(5)],
      ));
    }

    // Star animation
    _starController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );

    _starScale = TweenSequence([
      TweenSequenceItem(tween: Tween(begin: 0.0, end: 1.4), weight: 40),
      TweenSequenceItem(tween: Tween(begin: 1.4, end: 1.0), weight: 30),
      TweenSequenceItem(tween: Tween(begin: 1.0, end: 1.1), weight: 15),
      TweenSequenceItem(tween: Tween(begin: 1.1, end: 1.0), weight: 15),
    ]).animate(CurvedAnimation(
        parent: _starController, curve: Curves.easeOut));

    _starOpacity = Tween(begin: 1.0, end: 0.0).animate(CurvedAnimation(
      parent: _starController,
      curve: const Interval(0.6, 1.0, curve: Curves.easeIn),
    ));

    // Burst animation
    _burstController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    );

    _burstRadius = Tween(begin: 0.0, end: 1.0).animate(CurvedAnimation(
      parent: _burstController,
      curve: Curves.easeOut,
    ));

    _textOpacity = TweenSequence([
      TweenSequenceItem(tween: Tween(begin: 0.0, end: 1.0), weight: 30),
      TweenSequenceItem(tween: Tween(begin: 1.0, end: 1.0), weight: 40),
      TweenSequenceItem(tween: Tween(begin: 1.0, end: 0.0), weight: 30),
    ]).animate(_burstController);

    // Start animations
    _starController.forward();
    _burstController.forward();

    // Auto dismiss after animation completes
    Future.delayed(const Duration(milliseconds: 1200), () {
      if (mounted) widget.onComplete();
    });
  }

  @override
  void dispose() {
    _starController.dispose();
    _burstController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: AnimatedBuilder(
          animation: Listenable.merge([_starController, _burstController]),
          builder: (context, child) {
            return Stack(
              children: [
                // ── Particle burst ─────────────
                ...List.generate(_particles.length, (i) {
                  final p = _particles[i];
                  final progress = _burstRadius.value;
                  final dx = cos(p.angle) * p.speed * progress;
                  final dy = sin(p.angle) * p.speed * progress;
                  final opacity = (1.0 - progress).clamp(0.0, 1.0);

                  return Positioned(
                    left: MediaQuery.of(context).size.width / 2 + dx - p.size / 2,
                    top: MediaQuery.of(context).size.height / 2 + dy - p.size / 2 - 50,
                    child: Opacity(
                      opacity: opacity,
                      child: Container(
                        width: p.size,
                        height: p.size,
                        decoration: BoxDecoration(
                          color: p.color,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                  );
                }),

                // ── Center star icon ──────────
                Center(
                  child: Transform.translate(
                    offset: const Offset(0, -50),
                    child: Opacity(
                      opacity: _starOpacity.value,
                      child: Transform.scale(
                        scale: _starScale.value,
                        child: Container(
                          width: 100,
                          height: 100,
                          decoration: BoxDecoration(
                            color: AppColors.ink,
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: Colors.white.withValues(alpha: 0.35),
                                blurRadius: 30,
                                spreadRadius: 10,
                              ),
                            ],
                          ),
                          child: const Icon(
                            Icons.star,
                            color: Colors.white,
                            size: 56,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),

                // ── "SUPER LIKE!" text ──────────
                Center(
                  child: Transform.translate(
                    offset: const Offset(0, 40),
                    child: Opacity(
                      opacity: _textOpacity.value,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text(
                            'SUPER LIKE!',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 32,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 3,
                              shadows: [
                                Shadow(
                                  color: AppColors.ink,
                                  blurRadius: 20,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            widget.name,
                            style: TextStyle(
                              color: Colors.white.withOpacity(0.9),
                              fontSize: 18,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
    );
  }
}

class _Particle {
  final double angle;
  final double speed;
  final double size;
  final Color color;

  _Particle({
    required this.angle,
    required this.speed,
    required this.size,
    required this.color,
  });
}
