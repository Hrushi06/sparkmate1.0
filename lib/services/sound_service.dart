import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

/// SparkMate's own sounds (generated tones in assets/sounds):
///
/// * [notify]   – the short "spark" chime for in-app notification banners.
///   Pushes outside the app use the same tone (Android res/raw, iOS bundle).
/// * [startRingback] – what the caller hears while the other phone rings.
/// * [startRingtone] – the incoming-call ring while the call screen is open.
class SoundService {
  SoundService._();

  static final AudioPlayer _notify = AudioPlayer(playerId: 'spark_notify');
  static final AudioPlayer _loop = AudioPlayer(playerId: 'spark_call_loop');
  static String? _looping;
  static DateTime _lastNotify = DateTime.fromMillisecondsSinceEpoch(0);

  /// Short chime. Skipped if one played a moment ago, so a burst of
  /// messages doesn't machine-gun.
  static Future<void> notify() async {
    final now = DateTime.now();
    if (now.difference(_lastNotify) < const Duration(milliseconds: 1200)) return;
    _lastNotify = now;
    try {
      await _notify.stop();
      await _notify.setAudioContext(AudioContext(
        android: const AudioContextAndroid(
          usageType: AndroidUsageType.notification,
          contentType: AndroidContentType.sonification,
          audioFocus: AndroidAudioFocus.none,
        ),
        // Ambient: respects the silent switch and doesn't stop the user's music.
        iOS: AudioContextIOS(
          category: AVAudioSessionCategory.ambient,
          options: const {AVAudioSessionOptions.mixWithOthers},
        ),
      ));
      await _notify.play(AssetSource('sounds/spark_notify.wav'), volume: 0.8);
    } catch (e) {
      debugPrint('Notification tone failed: $e');
    }
  }

  /// Caller side "ring… ring…" until the call is answered. Plays through
  /// the earpiece like a phone call.
  static Future<void> startRingback() => _startLoop(
        'sounds/ringback.wav',
        AudioContext(
          android: const AudioContextAndroid(
            usageType: AndroidUsageType.voiceCommunicationSignalling,
            contentType: AndroidContentType.sonification,
            audioMode: AndroidAudioMode.inCommunication,
            // WebRTC owns audio focus for the call itself.
            audioFocus: AndroidAudioFocus.none,
          ),
          iOS: AudioContextIOS(
            category: AVAudioSessionCategory.playAndRecord,
            options: const {AVAudioSessionOptions.allowBluetooth},
          ),
        ),
        volume: 0.7,
      );

  /// Incoming ring, out loud.
  static Future<void> startRingtone() => _startLoop(
        'sounds/ringtone.wav',
        AudioContext(
          android: const AudioContextAndroid(
            usageType: AndroidUsageType.notificationRingtone,
            contentType: AndroidContentType.sonification,
            audioFocus: AndroidAudioFocus.gainTransient,
          ),
          iOS: AudioContextIOS(
            category: AVAudioSessionCategory.soloAmbient,
            options: const {},
          ),
        ),
        volume: 1.0,
      );

  static Future<void> _startLoop(String asset, AudioContext ctx, {required double volume}) async {
    if (_looping == asset) return;
    _looping = asset;
    try {
      await _loop.stop();
      await _loop.setAudioContext(ctx);
      await _loop.setReleaseMode(ReleaseMode.loop);
      if (_looping != asset) return; // stopped while setting up
      await _loop.play(AssetSource(asset), volume: volume);
    } catch (e) {
      debugPrint('Call sound failed: $e');
    }
  }

  /// Stops the ringback / ringtone.
  static Future<void> stopLoop() async {
    if (_looping == null) return;
    _looping = null;
    try {
      await _loop.stop();
    } catch (_) {}
  }
}
