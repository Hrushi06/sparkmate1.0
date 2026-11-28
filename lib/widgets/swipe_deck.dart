import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';

enum SwipeDirection { left, right, up }

/// Drives a [SwipeDeck] from outside (action buttons, rewind).
class SwipeDeckController {
  _SwipeDeckState? _state;

  /// Throws the top card off screen as if the user swiped it.
  Future<void> swipe(SwipeDirection direction) async =>
      _state?._swipeFromButton(direction);

  /// Brings the last swiped card back onto the deck.
  Future<void> rewind() async => _state?._rewind();

  bool get canRewind => _state?._history.isNotEmpty ?? false;

  int get index => _state?._index ?? 0;
}

/// A Tinder/Hinge-style card stack with physics.
///
/// * Cards follow the finger 1:1 and tilt around the point you grabbed.
/// * LIKE / NOPE / SUPER LIKE stamps fade in as you drag.
/// * Release past the threshold (or flick fast) to throw the card along its
///   trajectory; otherwise it springs back with a little overshoot.
/// * The cards behind rise and grow as the top card leaves.
/// * Light haptic when a swipe "arms", a firmer one when it commits.
class SwipeDeck<T> extends StatefulWidget {
  const SwipeDeck({
    super.key,
    required this.items,
    required this.cardBuilder,
    required this.onSwiped,
    this.controller,
    this.canSwipe,
    this.onEmpty,
    this.stampBuilder,
    this.onSwipeUp,
  });

  final List<T> items;
  final Widget Function(BuildContext context, T item, bool isTop) cardBuilder;

  /// Called once the card has left the screen.
  final void Function(T item, SwipeDirection direction) onSwiped;

  /// Return false to refuse a swipe (e.g. out of daily swipes). The card
  /// springs back.
  final bool Function(T item, SwipeDirection direction)? canSwipe;

  final VoidCallback? onEmpty;
  final SwipeDeckController? controller;

  /// When set, dragging a card upward opens its details instead of
  /// throwing it: the card follows the finger with a little resistance and
  /// springs back as the profile opens. Super like stays on its button.
  final void Function(T item)? onSwipeUp;

  /// Custom stamp; defaults to [SwipeStamp].
  final Widget Function(SwipeDirection direction, double strength)? stampBuilder;

  @override
  State<SwipeDeck<T>> createState() => _SwipeDeckState<T>();
}

class _SwipeDeckState<T> extends State<SwipeDeck<T>>
    with SingleTickerProviderStateMixin {
  late final AnimationController _anim;
  int _index = 0;
  Offset _offset = Offset.zero;
  bool _grabbedTop = true;
  bool _dragging = false;
  bool _busy = false;
  SwipeDirection? _armed;
  Size _size = Size.zero;
  final List<SwipeDirection> _history = [];

  // Animation endpoints.
  Offset _from = Offset.zero;
  Offset _to = Offset.zero;

  static const _maxAngle = 0.32; // radians at one card-width of drag

  @override
  void initState() {
    super.initState();
    widget.controller?._state = this;
    _anim = AnimationController.unbounded(vsync: this)
      ..addListener(() {
        setState(() => _offset = Offset.lerp(_from, _to, _anim.value)!);
      });
  }

  @override
  void didUpdateWidget(covariant SwipeDeck<T> old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller?._state = null;
      widget.controller?._state = this;
    }
    if (!identical(old.items, widget.items)) {
      _index = 0;
      _history.clear();
      _offset = Offset.zero;
    }
  }

  @override
  void dispose() {
    if (widget.controller?._state == this) widget.controller?._state = null;
    _anim.dispose();
    super.dispose();
  }

  T? get _top => _index < widget.items.length ? widget.items[_index] : null;

  // ── Thresholds ──────────────────────────────────────────────────────

  double get _xThreshold => _size.width * 0.3;
  double get _yThreshold =>
      widget.onSwipeUp != null ? _size.height * 0.09 : _size.height * 0.2;

  SwipeDirection? _directionFor(Offset o, [Offset velocity = Offset.zero]) {
    final fastX = velocity.dx.abs() > 900 && velocity.dx.abs() > velocity.dy.abs();
    final fastUp = velocity.dy < (widget.onSwipeUp != null ? -650 : -1100) &&
        velocity.dy.abs() > velocity.dx.abs();
    if (o.dy < -_yThreshold && o.dy.abs() > o.dx.abs() * 1.2 || fastUp && o.dy < 0) {
      return SwipeDirection.up;
    }
    if (o.dx > _xThreshold || (fastX && velocity.dx > 0 && o.dx > 0)) {
      return SwipeDirection.right;
    }
    if (o.dx < -_xThreshold || (fastX && velocity.dx < 0 && o.dx < 0)) {
      return SwipeDirection.left;
    }
    return null;
  }

  /// How far toward a swipe the card is, 0..1, for stamps and the deck.
  double get _progress {
    if (_size == Size.zero) return 0;
    final px = (_offset.dx.abs() / _xThreshold);
    // Opening details doesn't remove the card, so the deck stays put.
    final py = widget.onSwipeUp != null ? 0.0 : (-_offset.dy / _yThreshold);
    return math.max(px, py).clamp(0.0, 1.0);
  }

  // ── Gestures ────────────────────────────────────────────────────────

  void _onPanStart(DragStartDetails d) {
    if (_busy || _top == null) return;
    _anim.stop();
    _dragging = true;
    _grabbedTop = d.localPosition.dy < _size.height / 2;
  }

  void _onPanUpdate(DragUpdateDetails d) {
    if (!_dragging) return;
    // Rubber-band resistance when pulling up to open the profile.
    final up = widget.onSwipeUp != null && _offset.dy + d.delta.dy < 0;
    final resist = up ? 0.55 / (1 + (-_offset.dy) / (_size.height * 0.5)) : 1.0;
    setState(() => _offset += Offset(d.delta.dx, d.delta.dy * resist));
    final dir = _directionFor(_offset);
    if (dir != _armed) {
      if (dir != null) HapticFeedback.selectionClick();
      _armed = dir;
    }
  }

  void _onPanEnd(DragEndDetails d) {
    if (!_dragging) return;
    _dragging = false;
    final v = d.velocity.pixelsPerSecond;
    final dir = _directionFor(_offset, v);
    _armed = null;
    final top = _top;
    if (dir == SwipeDirection.up && widget.onSwipeUp != null && top != null) {
      HapticFeedback.lightImpact();
      _springBack(v * 0.3);
      widget.onSwipeUp!(top);
      return;
    }
    if (dir != null && _allowed(dir)) {
      _flyOut(dir, velocity: v);
    } else {
      _springBack(v);
    }
  }

  bool _allowed(SwipeDirection dir) {
    final top = _top;
    if (top == null) return false;
    return widget.canSwipe?.call(top, dir) ?? true;
  }

  // ── Animations ──────────────────────────────────────────────────────

  Future<void> _springBack([Offset velocity = Offset.zero]) async {
    _from = _offset;
    _to = Offset.zero;
    const spring = SpringDescription(mass: 1, stiffness: 420, damping: 24);
    final distance = _from.distance;
    final v = distance == 0
        ? 0.0
        : -(velocity.dx * _from.dx + velocity.dy * _from.dy) / (distance * distance);
    _anim.value = 0;
    await _anim.animateWith(SpringSimulation(spring, 0, 1, v.clamp(-12.0, 12.0)));
  }

  Offset _exitPoint(SwipeDirection dir, Offset velocity) {
    final w = _size.width, h = _size.height;
    switch (dir) {
      case SwipeDirection.up:
        return Offset(_offset.dx * 1.5, -h * 1.4);
      case SwipeDirection.right:
      case SwipeDirection.left:
        final sign = dir == SwipeDirection.right ? 1.0 : -1.0;
        // Keep the card on the line it was travelling.
        var slope = _offset.dx.abs() > 1 ? _offset.dy / _offset.dx.abs() : 0.0;
        if (velocity.dx.abs() > 200) slope = velocity.dy / velocity.dx.abs();
        slope = slope.clamp(-0.8, 0.8);
        final x = sign * w * 1.6;
        return Offset(x, _offset.dy + slope * (x.abs() - _offset.dx.abs()));
    }
  }

  Future<void> _flyOut(SwipeDirection dir, {Offset velocity = Offset.zero}) async {
    final item = _top;
    if (item == null) return;
    _busy = true;
    dir == SwipeDirection.up
        ? HapticFeedback.heavyImpact()
        : HapticFeedback.mediumImpact();

    _from = _offset;
    _to = _exitPoint(dir, velocity);
    final speed = velocity.distance;
    final ms = (speed > 0 ? (_to - _from).distance / speed * 1000 : 300)
        .clamp(170, 320)
        .toInt();
    _anim.value = 0;
    await _anim.animateTo(1,
        duration: Duration(milliseconds: ms), curve: Curves.easeOutCubic);

    if (!mounted) return;
    setState(() {
      _history.add(dir);
      _index++;
      _offset = Offset.zero;
    });
    _busy = false;
    widget.onSwiped(item, dir);
    if (_index >= widget.items.length) widget.onEmpty?.call();
  }

  Future<void> _swipeFromButton(SwipeDirection dir) async {
    if (_busy || _dragging || _top == null) return;
    if (!_allowed(dir)) return;
    // A short wind-up so button swipes read as a throw, not a teleport.
    _busy = true;
    _grabbedTop = true;
    _from = _offset;
    _to = switch (dir) {
      SwipeDirection.right => Offset(_xThreshold * 0.5, -8),
      SwipeDirection.left => Offset(-_xThreshold * 0.5, -8),
      SwipeDirection.up => Offset(0, -_yThreshold * 0.5),
    };
    _anim.value = 0;
    await _anim.animateTo(1,
        duration: const Duration(milliseconds: 110), curve: Curves.easeOut);
    _busy = false;
    final v = switch (dir) {
      SwipeDirection.right => const Offset(2400, -150),
      SwipeDirection.left => const Offset(-2400, -150),
      SwipeDirection.up => const Offset(0, -2600),
    };
    await _flyOut(dir, velocity: v);
  }

  Future<void> _rewind() async {
    if (_busy || _history.isEmpty || _index == 0) return;
    _busy = true;
    final dir = _history.removeLast();
    HapticFeedback.lightImpact();
    setState(() {
      _index--;
      _offset = _exitPoint(dir, Offset.zero);
    });
    await _springBack();
    _busy = false;
  }

  // ── Build ───────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      _size = box.biggest;
      final cards = <Widget>[];
      final p = _progress;

      // Up to two cards waiting behind the top one.
      for (var depth = 2; depth >= 1; depth--) {
        final i = _index + depth;
        if (i >= widget.items.length) continue;
        // Each card moves one step forward as the top card leaves.
        final step = (depth - p).clamp(0.0, 2.0);
        final scale = 1 - 0.05 * step;
        final dy = 14.0 * step;
        cards.add(Positioned.fill(
          key: ValueKey('deck-$i'),
          child: IgnorePointer(
            child: Transform.translate(
              offset: Offset(0, dy),
              child: Transform.scale(
                scale: scale,
                alignment: Alignment.bottomCenter,
                child: Opacity(
                  opacity: depth == 2 ? (0.6 + 0.4 * (1 - step / 2)).clamp(0.0, 1.0) : 1,
                  child: widget.cardBuilder(context, widget.items[i], false),
                ),
              ),
            ),
          ),
        ));
      }

      final top = _top;
      if (top != null) {
        final angle = (_offset.dx / _size.width) * _maxAngle * (_grabbedTop ? 1 : -1);
        cards.add(Positioned.fill(
          key: ValueKey('deck-$_index'),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onPanStart: _onPanStart,
            onPanUpdate: _onPanUpdate,
            onPanEnd: _onPanEnd,
            onPanCancel: () {
              if (_dragging) {
                _dragging = false;
                _springBack();
              }
            },
            child: Transform.translate(
              offset: _offset,
              child: Transform.rotate(
                angle: angle,
                alignment: _grabbedTop ? Alignment.bottomCenter : Alignment.topCenter,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    widget.cardBuilder(context, top, true),
                    ..._stamps(),
                  ],
                ),
              ),
            ),
          ),
        ));
      }

      return Stack(clipBehavior: Clip.none, children: cards);
    });
  }

  List<Widget> _stamps() {
    if (_size == Size.zero) return const [];
    final like = (_offset.dx / _xThreshold).clamp(0.0, 1.0);
    final nope = (-_offset.dx / _xThreshold).clamp(0.0, 1.0);
    final upRaw = (-_offset.dy / _yThreshold).clamp(0.0, 1.0);
    // Only show SUPER LIKE when the drag is mostly vertical.
    final up = _offset.dy.abs() > _offset.dx.abs() ? upRaw : 0.0;
    final build = widget.stampBuilder ??
        (SwipeDirection d, double s) => SwipeStamp(
              direction: d,
              strength: s,
              // A button super like also flies up (while busy): stamp it.
              upOpensProfile: widget.onSwipeUp != null && !_busy,
            );
    return [
      if (like > 0)
        Positioned(top: 34, left: 24, child: build(SwipeDirection.right, like)),
      if (nope > 0)
        Positioned(top: 34, right: 24, child: build(SwipeDirection.left, nope)),
      if (up > 0)
        Positioned(
          bottom: _size.height * 0.34,
          left: 0,
          right: 0,
          child: Center(child: build(SwipeDirection.up, up)),
        ),
    ];
  }
}

/// The LIKE / NOPE / SUPER LIKE label that appears on a card mid-drag.
class SwipeStamp extends StatelessWidget {
  const SwipeStamp({
    super.key,
    required this.direction,
    required this.strength,
    this.upOpensProfile = false,
  });

  final SwipeDirection direction;
  final double strength;

  /// Swiping up opens the profile, so show a gentle hint instead of a stamp.
  final bool upOpensProfile;

  @override
  Widget build(BuildContext context) {
    final (label, icon, angle) = switch (direction) {
      SwipeDirection.right => ('LIKE', Icons.favorite_rounded, -0.22),
      SwipeDirection.left => ('NOPE', Icons.close_rounded, 0.22),
      SwipeDirection.up => ('SUPER LIKE', Icons.star_rounded, -0.05),
    };
    final s = Curves.easeOut.transform(strength);
    if (direction == SwipeDirection.up && upOpensProfile) {
      return IgnorePointer(
        child: Opacity(
          opacity: s,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.45),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: Colors.white.withValues(alpha: 0.4)),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.keyboard_double_arrow_up_rounded, color: Colors.white, size: 20),
                SizedBox(width: 6),
                Text(
                  'View profile',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.3,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return IgnorePointer(
      child: Opacity(
        opacity: s,
        child: Transform.rotate(
          angle: angle,
          child: Transform.scale(
            scale: 0.8 + 0.2 * s,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.white, width: 3),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, color: Colors.white, size: 24),
                  const SizedBox(width: 6),
                  Text(
                    label,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 26,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 2.5,
                      height: 1.1,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
