import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:sparkmate/services/music_service.dart';
import 'package:sparkmate/theme/app_colors.dart';
import 'package:sparkmate/theme/app_type.dart';

/// "Listen together": pick a song and both people in the chat hear it at
/// the same moment. Plays the song's 30-second preview in the app (looped,
/// in sync on both phones); the full song opens in Spotify or YouTube Music.

Future<void> _openExternal(BuildContext context, Uri url) async {
  final ok = await launchUrl(url, mode: LaunchMode.externalApplication)
      .catchError((Object _) => false);
  if (!ok && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Couldn't open the music app.")));
  }
}

Widget _artwork(BuildContext context, String url, double size) {
  final fallback = Container(
    width: size,
    height: size,
    color: AppColors.surfaceAlt(context),
    child: Icon(Icons.music_note_rounded, color: AppColors.textTertiary(context)),
  );
  return ClipRRect(
    borderRadius: BorderRadius.circular(size * 0.18),
    child: url.isEmpty
        ? fallback
        : CachedNetworkImage(
            imageUrl: url,
            width: size,
            height: size,
            fit: BoxFit.cover,
            placeholder: (_, __) => fallback,
            errorWidget: (_, __, ___) => fallback,
          ),
  );
}

// ── Song picker ────────────────────────────────────────────────────────

class ListenTogetherSheet extends StatefulWidget {
  const ListenTogetherSheet({super.key, required this.chatRef, required this.myUid});

  final DocumentReference<Map<String, dynamic>> chatRef;
  final String myUid;

  static Future<void> show(BuildContext context,
      {required DocumentReference<Map<String, dynamic>> chatRef, required String myUid}) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColors.surface(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => ListenTogetherSheet(chatRef: chatRef, myUid: myUid),
    );
  }

  @override
  State<ListenTogetherSheet> createState() => _ListenTogetherSheetState();
}

class _ListenTogetherSheetState extends State<ListenTogetherSheet> {
  final _query = TextEditingController();
  Timer? _debounce;
  List<Track> _results = const [];
  bool _loading = false;
  String? _error;
  bool _starting = false;
  int _searchId = 0;

  @override
  void dispose() {
    _debounce?.cancel();
    _query.dispose();
    super.dispose();
  }

  void _onChanged(String text) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () => _search(text));
  }

  Future<void> _search(String text) async {
    final id = ++_searchId;
    if (text.trim().isEmpty) {
      setState(() {
        _results = const [];
        _error = null;
        _loading = false;
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final r = await MusicService.search(text);
      if (!mounted || id != _searchId) return;
      setState(() {
        _results = r;
        _loading = false;
      });
    } catch (e) {
      debugPrint('Music search failed: $e');
      if (!mounted || id != _searchId) return;
      setState(() {
        _loading = false;
        _error = "Couldn't search right now. Check your connection.";
      });
    }
  }

  Future<void> _pick(Track t) async {
    if (_starting) return;
    setState(() => _starting = true);
    try {
      await MusicService.start(widget.chatRef, widget.myUid, t);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      debugPrint('Start vibe failed: $e');
      if (!mounted) return;
      setState(() => _starting = false);
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Couldn't start the song. Try again.")));
    }
  }

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.of(context).size.height * 0.85;
    return SizedBox(
      height: height,
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.divider(context),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
              child: Row(
                children: [
                  Icon(Icons.headphones_rounded, color: AppColors.textPrimary(context)),
                  const SizedBox(width: 10),
                  Text("Listen together", style: AppType.serif(context, size: 24)),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Text(
                "Pick a song and you'll both hear it at the same time. "
                "Open the full track in Spotify or YouTube Music any time.",
                style: AppType.sans(context, size: 13, color: AppColors.textSecondary(context), height: 1.4),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
              child: TextField(
                controller: _query,
                autofocus: true,
                textInputAction: TextInputAction.search,
                onChanged: _onChanged,
                onSubmitted: _search,
                style: AppType.sans(context, size: 16),
                decoration: InputDecoration(
                  hintText: 'Search songs or artists',
                  prefixIcon: const Icon(Icons.search_rounded),
                  filled: true,
                  fillColor: AppColors.inputFill(context),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(999),
                    borderSide: BorderSide.none,
                  ),
                  contentPadding: const EdgeInsets.symmetric(vertical: 12),
                ),
              ),
            ),
            Expanded(child: _body()),
          ],
        ),
      ),
    );
  }

  Widget _body() {
    if (_loading || _starting) {
      return Center(child: CircularProgressIndicator(color: AppColors.themePrimary(context)));
    }
    if (_error != null) {
      return Center(
        child: Text(_error!, style: AppType.sans(context, color: AppColors.textSecondary(context))),
      );
    }
    if (_results.isEmpty) {
      return Center(
        child: Text(
          _query.text.trim().isEmpty ? "What are you in the mood for? 🎶" : "No songs found",
          style: AppType.sans(context, size: 15, color: AppColors.textTertiary(context)),
        ),
      );
    }
    return ListView.builder(
      itemCount: _results.length,
      itemBuilder: (context, i) {
        final t = _results[i];
        return ListTile(
          leading: _artwork(context, t.artworkUrl, 48),
          title: Text(t.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppType.sans(context, size: 15, weight: FontWeight.w600)),
          subtitle: Text(t.artist,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppType.sans(context, size: 13, color: AppColors.textSecondary(context))),
          trailing: Icon(Icons.play_circle_outline_rounded, color: AppColors.textSecondary(context)),
          onTap: () => _pick(t),
        );
      },
    );
  }
}

// ── Now playing ────────────────────────────────────────────────────────

/// Shown under the chat header while a song is shared. Plays it in sync
/// once this person taps Join (the one who picked it joins straight away).
class VibeBanner extends StatefulWidget {
  const VibeBanner({
    super.key,
    required this.vibe,
    required this.chatRef,
    required this.myUid,
    required this.otherName,
  });

  final Vibe vibe;
  final DocumentReference<Map<String, dynamic>> chatRef;
  final String myUid;
  final String otherName;

  @override
  State<VibeBanner> createState() => _VibeBannerState();
}

class _VibeBannerState extends State<VibeBanner> {
  final _player = AudioPlayer();
  late bool _listening = widget.vibe.startedBy == widget.myUid;
  String? _loadedUrl;
  Duration? _clipLength;
  Timer? _drift;
  bool _syncing = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _player.setReleaseMode(ReleaseMode.loop);
    // Nudge back into step every few seconds if one phone drifts.
    _drift = Timer.periodic(const Duration(seconds: 8), (_) => _sync(onlyIfDrifted: true));
    _sync();
  }

  @override
  void didUpdateWidget(covariant VibeBanner old) {
    super.didUpdateWidget(old);
    final a = old.vibe, b = widget.vibe;
    if (a.track.previewUrl != b.track.previewUrl && b.startedBy == widget.myUid) {
      _listening = true; // I just picked a new song
    }
    if (a.track.previewUrl != b.track.previewUrl ||
        a.playing != b.playing ||
        a.positionMs != b.positionMs ||
        a.startedAt != b.startedAt) {
      _sync();
    }
  }

  @override
  void dispose() {
    _drift?.cancel();
    _player.dispose();
    super.dispose();
  }

  Future<void> _sync({bool onlyIfDrifted = false}) async {
    if (_syncing) return;
    final vibe = widget.vibe;
    if (!_listening) {
      if (!onlyIfDrifted) await _player.pause().catchError((_) {});
      return;
    }
    _syncing = true;
    try {
      if (_loadedUrl != vibe.track.previewUrl) {
        if (onlyIfDrifted) return;
        await _player.setSource(UrlSource(vibe.track.previewUrl));
        _loadedUrl = vibe.track.previewUrl;
        _clipLength = await _player.getDuration();
      }
      final clip = _clipLength ?? const Duration(seconds: 30);
      final target = Duration(
          milliseconds: vibe.position().inMilliseconds % clip.inMilliseconds.clamp(1, 1 << 31));
      if (!vibe.playing) {
        await _player.pause();
        if (!onlyIfDrifted) await _player.seek(target);
        return;
      }
      if (onlyIfDrifted) {
        final now = await _player.getCurrentPosition();
        if (now != null && (now - target).inMilliseconds.abs() < 700) return;
      }
      await _player.seek(target);
      await _player.resume();
      if (_failed && mounted) setState(() => _failed = false);
    } catch (e) {
      debugPrint('Vibe playback failed: $e');
      if (mounted) setState(() => _failed = true);
    } finally {
      _syncing = false;
    }
  }

  void _setListening(bool on) {
    setState(() => _listening = on);
    _sync();
  }

  Future<void> _togglePlay() async {
    try {
      await MusicService.setPlaying(widget.chatRef, widget.vibe, !widget.vibe.playing);
    } catch (e) {
      debugPrint('Vibe play/pause failed: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final vibe = widget.vibe;
    final t = vibe.track;
    final mine = vibe.startedBy == widget.myUid;
    final status = !_listening
        ? (mine ? 'You shared a song' : '${widget.otherName} is playing a song')
        : _failed
            ? "Couldn't play this song"
            : vibe.playing
                ? 'Listening together'
                : 'Paused';

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
      decoration: BoxDecoration(
        color: AppColors.surface(context),
        border: Border(bottom: BorderSide(color: AppColors.divider(context))),
      ),
      child: Row(
        children: [
          _artwork(context, t.artworkUrl, 44),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(children: [
                  Icon(
                    _listening && vibe.playing ? Icons.graphic_eq_rounded : Icons.headphones_rounded,
                    size: 13,
                    color: AppColors.textSecondary(context),
                  ),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(status,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.sans(context,
                            size: 11.5, weight: FontWeight.w600, color: AppColors.textSecondary(context))),
                  ),
                ]),
                Text('${t.title} · ${t.artist}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.sans(context, size: 14, weight: FontWeight.w600)),
              ],
            ),
          ),
          if (!_listening)
            Padding(
              padding: const EdgeInsets.only(left: 6),
              child: FilledButton(
                onPressed: () => _setListening(true),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.cta(context),
                  foregroundColor: AppColors.onCta(context),
                  visualDensity: VisualDensity.compact,
                  shape: const StadiumBorder(),
                ),
                child: const Text('Join'),
              ),
            )
          else
            IconButton(
              tooltip: vibe.playing ? 'Pause for both' : 'Play for both',
              icon: Icon(vibe.playing ? Icons.pause_circle_filled_rounded : Icons.play_circle_fill_rounded,
                  size: 34, color: AppColors.textPrimary(context)),
              onPressed: _togglePlay,
            ),
          PopupMenuButton<String>(
            icon: Icon(Icons.more_vert, color: AppColors.textSecondary(context)),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            onSelected: (v) {
              switch (v) {
                case 'change':
                  ListenTogetherSheet.show(context, chatRef: widget.chatRef, myUid: widget.myUid);
                case 'spotify':
                  _openExternal(context, t.spotifyUrl);
                case 'ytmusic':
                  _openExternal(context, t.youtubeMusicUrl);
                case 'leave':
                  _setListening(false);
                case 'end':
                  MusicService.stop(widget.chatRef);
              }
            },
            itemBuilder: (_) => [
              const PopupMenuItem(value: 'change', child: Text('Change song')),
              const PopupMenuItem(value: 'spotify', child: Text('Full song in Spotify')),
              const PopupMenuItem(value: 'ytmusic', child: Text('Full song in YouTube Music')),
              if (_listening) const PopupMenuItem(value: 'leave', child: Text('Stop listening (just me)')),
              const PopupMenuItem(value: 'end', child: Text('End for both')),
            ],
          ),
        ],
      ),
    );
  }
}

// ── Song shared in the chat history ────────────────────────────────────

class MusicMessageCard extends StatelessWidget {
  const MusicMessageCard({
    super.key,
    required this.data,
    required this.color,
    required this.mutedColor,
    this.onListen,
  });

  final Map<String, dynamic> data;
  final Color color;
  final Color mutedColor;

  /// Plays this song for both people again.
  final VoidCallback? onListen;

  @override
  Widget build(BuildContext context) {
    final track = Track(
      title: (data['trackTitle'] as String?) ?? 'A song',
      artist: (data['trackArtist'] as String?) ?? '',
      artworkUrl: (data['artworkUrl'] as String?) ?? '',
      previewUrl: (data['previewUrl'] as String?) ?? '',
    );
    Widget link(String label, Uri url) => InkWell(
          onTap: () => _openExternal(context, url),
          borderRadius: BorderRadius.circular(999),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              border: Border.all(color: mutedColor.withValues(alpha: 0.5)),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(label, style: AppType.sans(context, size: 12, weight: FontWeight.w600, color: color)),
          ),
        );

    return SizedBox(
      width: 230,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('🎧 Listening together',
              style: AppType.sans(context, size: 11.5, weight: FontWeight.w600, color: mutedColor)),
          const SizedBox(height: 6),
          InkWell(
            onTap: onListen,
            child: Row(
              children: [
                _artwork(context, track.artworkUrl, 52),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(track.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppType.sans(context, size: 14.5, weight: FontWeight.w700, color: color)),
                      Text(track.artist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppType.sans(context, size: 12.5, color: mutedColor)),
                    ],
                  ),
                ),
                if (onListen != null) Icon(Icons.play_circle_outline_rounded, color: color),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Wrap(spacing: 6, runSpacing: 6, children: [
            link('Spotify', track.spotifyUrl),
            link('YouTube Music', track.youtubeMusicUrl),
          ]),
        ],
      ),
    );
  }
}
