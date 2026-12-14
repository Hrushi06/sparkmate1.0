import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

/// A song found by [MusicService.search].
class Track {
  const Track({
    required this.title,
    required this.artist,
    required this.artworkUrl,
    required this.previewUrl,
  });

  final String title;
  final String artist;
  final String artworkUrl;

  /// 30-second preview clip that both phones play in sync.
  final String previewUrl;

  String get query => '$title $artist';

  /// Full song in the user's own music app (search page for the song).
  Uri get spotifyUrl =>
      Uri.parse('https://open.spotify.com/search/${Uri.encodeComponent(query)}');
  Uri get youtubeMusicUrl =>
      Uri.parse('https://music.youtube.com/search?q=${Uri.encodeQueryComponent(query)}');

  Map<String, dynamic> toMap() => {
        'title': title,
        'artist': artist,
        'artworkUrl': artworkUrl,
        'previewUrl': previewUrl,
      };

  static Track? fromMap(Object? m) {
    if (m is! Map) return null;
    final preview = m['previewUrl'];
    if (preview is! String || preview.isEmpty) return null;
    return Track(
      title: (m['title'] as String?) ?? 'Unknown song',
      artist: (m['artist'] as String?) ?? '',
      artworkUrl: (m['artworkUrl'] as String?) ?? '',
      previewUrl: preview,
    );
  }
}

/// The song two people are listening to together in a chat.
///
/// Stored on the chat document as `vibe`:
///   {title, artist, artworkUrl, previewUrl, startedBy,
///    playing, positionMs, startedAt}
/// While playing, the shared position is positionMs + (now - startedAt), so
/// both phones land on the same second without talking to each other.
class Vibe {
  const Vibe({
    required this.track,
    required this.startedBy,
    required this.playing,
    required this.positionMs,
    required this.startedAt,
  });

  final Track track;
  final String startedBy;
  final bool playing;
  final int positionMs;
  final DateTime startedAt;

  static Vibe? fromChat(Map<String, dynamic>? chat) {
    final v = chat?['vibe'];
    final track = Track.fromMap(v);
    if (v is! Map || track == null) return null;
    return Vibe(
      track: track,
      startedBy: (v['startedBy'] as String?) ?? '',
      playing: v['playing'] != false,
      positionMs: (v['positionMs'] as num? ?? 0).toInt(),
      // Still pending on this phone: it was written just now.
      startedAt: (v['startedAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
  }

  /// Where the song should be right now.
  Duration position([DateTime? now]) {
    if (!playing) return Duration(milliseconds: positionMs);
    final elapsed = (now ?? DateTime.now()).difference(startedAt);
    return Duration(milliseconds: positionMs) + (elapsed.isNegative ? Duration.zero : elapsed);
  }
}

/// Song search plus the shared "listen together" state of a chat.
class MusicService {
  MusicService._();

  /// Searches Apple's public music catalogue (no account or key needed).
  /// Only songs with a playable preview are returned.
  static Future<List<Track>> search(String term) async {
    final q = term.trim();
    if (q.isEmpty) return const [];
    final uri = Uri.https('itunes.apple.com', '/search', {
      'term': q,
      'media': 'music',
      'entity': 'song',
      'limit': '30',
      'country': 'IN',
    });
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final req = await client.getUrl(uri);
      final res = await req.close().timeout(const Duration(seconds: 10));
      if (res.statusCode != 200) {
        throw HttpException('Music search failed (${res.statusCode})');
      }
      final body = await res.transform(utf8.decoder).join();
      final results = (jsonDecode(body)['results'] as List?) ?? const [];
      return [
        for (final r in results)
          if (r is Map && r['previewUrl'] is String)
            Track(
              title: (r['trackName'] as String?) ?? 'Unknown song',
              artist: (r['artistName'] as String?) ?? '',
              // Ask for a sharper cover than the 100px default.
              artworkUrl: ((r['artworkUrl100'] as String?) ?? '')
                  .replaceAll('100x100bb', '300x300bb'),
              previewUrl: r['previewUrl'] as String,
            ),
      ];
    } finally {
      client.close(force: true);
    }
  }

  /// Starts [track] for both people from the beginning, and posts it in
  /// the chat so the other person sees what's playing.
  static Future<void> start(DocumentReference<Map<String, dynamic>> chatRef,
      String myUid, Track track) async {
    final batch = FirebaseFirestore.instance.batch();
    batch.set(
      chatRef,
      {
        'vibe': {
          ...track.toMap(),
          'startedBy': myUid,
          'playing': true,
          'positionMs': 0,
          'startedAt': FieldValue.serverTimestamp(),
        },
        'lastMessage': '🎧 ${track.title}',
        'lastMessageTime': FieldValue.serverTimestamp(),
        'lastMessageSenderId': myUid,
      },
      SetOptions(merge: true),
    );
    batch.set(chatRef.collection('messages').doc(), {
      'type': 'music',
      'senderId': myUid,
      'text': '',
      'trackTitle': track.title,
      'trackArtist': track.artist,
      'artworkUrl': track.artworkUrl,
      'previewUrl': track.previewUrl,
      'timestamp': FieldValue.serverTimestamp(),
      'seen': false,
    });
    await batch.commit();
  }

  /// Pauses or resumes for both people at the current shared position.
  static Future<void> setPlaying(DocumentReference<Map<String, dynamic>> chatRef,
      Vibe vibe, bool playing) {
    final at = vibe.position().inMilliseconds;
    return chatRef.update({
      'vibe.playing': playing,
      'vibe.positionMs': at,
      'vibe.startedAt': FieldValue.serverTimestamp(),
    });
  }

  /// Ends the session for both people.
  static Future<void> stop(DocumentReference<Map<String, dynamic>> chatRef) =>
      chatRef.update({'vibe': FieldValue.delete()}).catchError(
          (Object e) => debugPrint('Stop vibe failed: $e'));
}
