import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';

/// Play/pause control with a progress bar and duration for a voice note.
class VoiceMessagePlayer extends StatefulWidget {
  const VoiceMessagePlayer({
    super.key,
    required this.url,
    required this.duration,
    required this.color,
    required this.trackColor,
  });

  final String url;
  final Duration duration;
  final Color color;
  final Color trackColor;

  @override
  State<VoiceMessagePlayer> createState() => _VoiceMessagePlayerState();
}

class _VoiceMessagePlayerState extends State<VoiceMessagePlayer> {
  // Only one voice note plays at a time across the chat.
  static _VoiceMessagePlayerState? _active;

  AudioPlayer? _player;
  final List<StreamSubscription> _subs = [];
  PlayerState _state = PlayerState.stopped;
  Duration _position = Duration.zero;
  Duration? _total;
  bool _loading = false;

  Duration get _duration =>
      (_total != null && _total! > Duration.zero) ? _total! : widget.duration;

  AudioPlayer _ensurePlayer() {
    if (_player != null) return _player!;
    final p = AudioPlayer();
    _subs.addAll([
      p.onPlayerStateChanged.listen((s) {
        if (!mounted) return;
        setState(() {
          _state = s;
          if (s == PlayerState.completed) _position = Duration.zero;
        });
      }),
      p.onPositionChanged.listen((d) {
        if (mounted) setState(() => _position = d);
      }),
      p.onDurationChanged.listen((d) {
        if (mounted) setState(() => _total = d);
      }),
    ]);
    _player = p;
    return p;
  }

  Future<void> _toggle() async {
    final player = _ensurePlayer();
    if (_state == PlayerState.playing) {
      await player.pause();
      return;
    }
    if (_active != null && _active != this) await _active!._player?.pause();
    _active = this;
    try {
      if (_state == PlayerState.paused) {
        await player.resume();
      } else {
        setState(() => _loading = true);
        await player.play(UrlSource(widget.url));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Couldn't play this voice message")),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    if (_active == this) _active = null;
    for (final s in _subs) {
      s.cancel();
    }
    _player?.dispose();
    super.dispose();
  }

  static String _fmt(Duration d) {
    final m = d.inMinutes;
    final s = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final playing = _state == PlayerState.playing;
    final total = _duration;
    final progress = total.inMilliseconds == 0
        ? 0.0
        : (_position.inMilliseconds / total.inMilliseconds).clamp(0.0, 1.0);
    final showPosition = playing || _state == PlayerState.paused;

    return SizedBox(
      width: 220,
      child: Row(
        children: [
          InkResponse(
            onTap: _loading ? null : _toggle,
            radius: 24,
            child: SizedBox(
              width: 36,
              height: 36,
              child: _loading
                  ? Padding(
                      padding: const EdgeInsets.all(8),
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: widget.color),
                    )
                  : Icon(
                      playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                      color: widget.color,
                      size: 32,
                    ),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (details) async {
                if (_player == null || total == Duration.zero) return;
                final box = context.findRenderObject() as RenderBox?;
                if (box == null) return;
                final width = box.size.width - 42 - 44;
                if (width <= 0) return;
                final frac = (details.localPosition.dx / width).clamp(0.0, 1.0);
                await _player!.seek(total * frac);
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 4,
                    color: widget.color,
                    backgroundColor: widget.trackColor,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 36,
            child: Text(
              _fmt(showPosition ? _position : total),
              textAlign: TextAlign.right,
              style: TextStyle(
                color: widget.color,
                fontSize: 12,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
