import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sparkmate/services/app_navigator.dart';
import 'package:sparkmate/services/sound_service.dart';
import 'package:sparkmate/theme/app_colors.dart';
import 'package:sparkmate/theme/app_type.dart';

/// iOS-style notification banner that drops in from the top of the screen.
///
/// * Slides down with a soft spring, sits under the status bar.
/// * Tap to open, swipe up to dismiss, disappears on its own after 4 s
///   (the timer pauses while your finger is on it).
/// * Only one at a time: a new banner replaces the current one.
class InAppBanner {
  InAppBanner._();

  static OverlayEntry? _current;
  static GlobalKey<_BannerState>? _currentKey;

  static void show({
    required String title,
    required String body,
    IconData icon = Icons.notifications_rounded,
    String? avatarUserId,
    VoidCallback? onTap,
    Duration duration = const Duration(seconds: 4),
  }) {
    final overlay = appNavigatorKey.currentState?.overlay;
    if (overlay == null) return;

    // Replace whatever is showing, instantly.
    _current?.remove();
    _current = null;

    final key = GlobalKey<_BannerState>();
    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => _Banner(
        key: key,
        title: title,
        body: body,
        icon: icon,
        avatarUserId: avatarUserId,
        duration: duration,
        onTap: onTap,
        onGone: () {
          if (_current == entry) {
            entry.remove();
            _current = null;
            _currentKey = null;
          }
        },
      ),
    );
    _current = entry;
    _currentKey = key;
    overlay.insert(entry);
    HapticFeedback.lightImpact();
    SoundService.notify();
  }

  /// Slides the current banner away.
  static void dismiss() => _currentKey?.currentState?._dismiss();
}

class _Banner extends StatefulWidget {
  const _Banner({
    super.key,
    required this.title,
    required this.body,
    required this.icon,
    required this.duration,
    required this.onGone,
    this.avatarUserId,
    this.onTap,
  });

  final String title;
  final String body;
  final IconData icon;
  final String? avatarUserId;
  final Duration duration;
  final VoidCallback? onTap;
  final VoidCallback onGone;

  @override
  State<_Banner> createState() => _BannerState();
}

class _BannerState extends State<_Banner> with SingleTickerProviderStateMixin {
  late final AnimationController _anim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
    reverseDuration: const Duration(milliseconds: 220),
  );
  late final Animation<double> _slide = CurvedAnimation(
    parent: _anim,
    curve: Curves.easeOutBack,
    reverseCurve: Curves.easeInCubic,
  );
  Timer? _timer;
  double _drag = 0;
  bool _leaving = false;

  @override
  void initState() {
    super.initState();
    _anim.forward();
    _startTimer();
  }

  void _startTimer() {
    _timer?.cancel();
    _timer = Timer(widget.duration, _dismiss);
  }

  Future<void> _dismiss() async {
    if (_leaving || !mounted) return;
    _leaving = true;
    _timer?.cancel();
    await _anim.reverse();
    widget.onGone();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.of(context).padding.top + 8;
    return Positioned(
      top: top,
      left: 12,
      right: 12,
      child: AnimatedBuilder(
        animation: _slide,
        builder: (context, child) {
          // Off screen above the status bar at 0, resting at 1.
          final y = -(top + 110) * (1 - _slide.value) + _drag;
          return Transform.translate(
            offset: Offset(0, y),
            child: Opacity(opacity: _anim.value.clamp(0.0, 1.0), child: child),
          );
        },
        child: GestureDetector(
          onTap: () {
            _dismiss();
            widget.onTap?.call();
          },
          onVerticalDragStart: (_) => _timer?.cancel(),
          onVerticalDragUpdate: (d) => setState(() {
            // Free movement upwards, resistance downwards.
            final dy = d.delta.dy;
            _drag += (dy > 0 && _drag >= 0) ? dy * 0.3 : dy;
            if (_drag > 24) _drag = 24;
          }),
          onVerticalDragEnd: (d) {
            final v = d.velocity.pixelsPerSecond.dy;
            if (_drag < -28 || v < -350) {
              _dismiss();
            } else {
              setState(() => _drag = 0);
              _startTimer();
            }
          },
          child: _card(context),
        ),
      ),
    );
  }

  Widget _card(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Material(
      type: MaterialType.transparency,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
        decoration: BoxDecoration(
          color: dark
              ? AppColors.darkSurfaceAlt.withValues(alpha: 0.97)
              : Colors.white.withValues(alpha: 0.98),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: dark ? Colors.white.withValues(alpha: 0.08) : AppColors.lightDivider,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: dark ? 0.5 : 0.14),
              blurRadius: 28,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Row(
          children: [
            _avatar(context),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          widget.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppType.sans(context, size: 15, weight: FontWeight.w700),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text('now',
                          style: AppType.sans(context,
                              size: 12, color: AppColors.textTertiary(context))),
                    ],
                  ),
                  if (widget.body.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      widget.body,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.sans(context,
                          size: 14, color: AppColors.textSecondary(context), height: 1.3),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _iconCircle(BuildContext context) => Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: AppColors.cta(context),
          shape: BoxShape.circle,
        ),
        child: Icon(widget.icon, color: AppColors.onCta(context), size: 22),
      );

  Widget _avatar(BuildContext context) {
    final uid = widget.avatarUserId;
    if (uid == null || uid.isEmpty) return _iconCircle(context);
    return FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      future: FirebaseFirestore.instance.collection('users').doc(uid).get(),
      builder: (context, snap) {
        final photo = snap.data?.data()?['photoUrl'] as String?;
        if (photo == null || photo.isEmpty) return _iconCircle(context);
        return Stack(
          clipBehavior: Clip.none,
          children: [
            CircleAvatar(
              radius: 22,
              backgroundColor: AppColors.surfaceAlt(context),
              backgroundImage: CachedNetworkImageProvider(photo),
            ),
            Positioned(
              right: -3,
              bottom: -3,
              child: Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: AppColors.cta(context),
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.surface(context), width: 2),
                ),
                child: Icon(widget.icon, size: 11, color: AppColors.onCta(context)),
              ),
            ),
          ],
        );
      },
    );
  }
}
