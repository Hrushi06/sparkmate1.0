import 'dart:async';
import 'dart:io' show Platform;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_callkit_incoming/entities/entities.dart';
import 'package:flutter_callkit_incoming/flutter_callkit_incoming.dart';
import 'package:sparkmate/screens/call_screen.dart';
import 'package:sparkmate/services/app_navigator.dart';
import 'package:sparkmate/services/call_service.dart';

/// Makes the callee's phone ring when the app is in the background or
/// closed, with a full-screen "SparkMate voice call" screen (Accept /
/// Decline), like a normal phone call. Android only: there the
/// `onCallCreated` Cloud Function sends a data push that wakes the app's
/// background handler, which shows this screen. iOS gets a notification
/// with the SparkMate ringtone instead (see functions/index.js).
///
/// While the app is open, the call screen opens straight from the
/// Firestore listener in MainScreen ([open]).
class IncomingCallService {
  IncomingCallService._();

  static bool get _supported => !kIsWeb && Platform.isAndroid;

  /// A call screen asks to be answered / declined from the native UI.
  static final ValueNotifier<String?> acceptRequest = ValueNotifier(null);
  static final ValueNotifier<String?> declineRequest = ValueNotifier(null);

  /// Accepted from the native screen before the app could show the call
  /// (cold start: not signed in / no navigator yet).
  static String? _pendingAccept;
  static StreamSubscription? _eventsSub;

  // ── Background isolate (push arrived, app not in front) ──────────────

  /// Called from the FCM background handler.
  static Future<void> handlePush(Map<String, dynamic> data) async {
    if (!_supported) return;
    final callId = data['callId'] as String?;
    if (callId == null) return;
    if (data['type'] == 'call_ended') {
      await FlutterCallkitIncoming.endCall(_uuid(callId)).catchError((_) {});
      return;
    }
    if (data['type'] != 'call') return;

    // Pushes can arrive late; don't ring for a call that is already over.
    final sentAt = int.tryParse('${data['sentAt'] ?? ''}');
    if (sentAt != null &&
        DateTime.now().millisecondsSinceEpoch - sentAt > CallService.ringTimeout.inMilliseconds) {
      return;
    }

    final name = (data['callerName'] as String?)?.trim();
    await FlutterCallkitIncoming.showCallkitIncoming(CallKitParams(
      id: _uuid(callId),
      nameCaller: (name == null || name.isEmpty) ? 'Someone' : name,
      appName: 'SparkMate',
      avatar: (data['callerPhoto'] as String?)?.isNotEmpty == true ? data['callerPhoto'] : null,
      handle: 'SparkMate voice call',
      type: 0, // audio
      duration: CallService.ringTimeout.inMilliseconds,
      extra: {
        'callId': callId,
        'callerId': data['callerId'] ?? '',
        'callerName': name ?? 'Someone',
        'callerPhoto': data['callerPhoto'] ?? '',
      },
      missedCallNotification: const NotificationParams(
        showNotification: true,
        isShowCallback: false,
        subtitle: 'Missed SparkMate call',
      ),
      android: const AndroidParams(
        isCustomNotification: true,
        isShowLogo: false,
        ringtonePath: 'spark_ring', // res/raw/spark_ring.wav
        backgroundColor: '#111111',
        actionColor: '#3F8F5A',
        textColor: '#F2F2F2',
        incomingCallNotificationChannelName: 'Incoming calls',
        missedCallNotificationChannelName: 'Missed calls',
        isShowFullLockedScreen: true,
        isImportant: true,
        textAccept: 'Accept',
        textDecline: 'Decline',
      ),
    ));
  }

  /// Native-screen buttons pressed while the app was closed: runs in a
  /// background isolate, so only Firestore work here.
  @pragma('vm:entry-point')
  static Future<void> backgroundEvent(CallEvent event) async {
    if (event is CallEventActionCallDecline) {
      final callId = event.callKitParams.extra?['callId'] as String?;
      if (callId != null) await _markDeclined(callId);
    }
  }

  // ── Main isolate ─────────────────────────────────────────────────────

  /// Starts listening to the native call screen. Call once at startup.
  static Future<void> init() async {
    if (!_supported) return;
    await _eventsSub?.cancel();
    _eventsSub = FlutterCallkitIncoming.onEvent.listen((event) {
      if (event is CallEventActionCallAccept) {
        final callId = event.callKitParams.extra?['callId'] as String?;
        if (callId != null) _accept(callId);
      } else if (event is CallEventActionCallDecline) {
        final callId = event.callKitParams.extra?['callId'] as String?;
        if (callId == null) return;
        if (CallScreen.activeCallIds.contains(callId)) {
          declineRequest.value = callId;
        } else {
          _markDeclined(callId);
        }
      }
    }, onError: (e) => debugPrint('Callkit events: $e'));
    try {
      await FlutterCallkitIncoming.onBackgroundMessage(backgroundEvent);
    } catch (e) {
      debugPrint('Callkit background handler: $e');
    }
  }

  /// After sign-in: Android 14+ needs the user's OK to show a call over
  /// the lock screen.
  static Future<void> requestPermissions() async {
    if (!_supported) return;
    try {
      await FlutterCallkitIncoming.requestFullIntentPermission();
    } catch (_) {}
  }

  /// MainScreen calls this once it is up: answers a call that was
  /// accepted from the native screen while the app was starting.
  static Future<void> resumePending() async {
    if (!_supported) return;
    var callId = _pendingAccept;
    _pendingAccept = null;
    if (callId == null) {
      try {
        final calls = await FlutterCallkitIncoming.activeCalls();
        for (final c in calls) {
          if (c.isAccepted && c.extra?['callId'] is String) {
            callId = c.extra!['callId'] as String;
            break;
          }
        }
      } catch (_) {}
    }
    if (callId != null) await _accept(callId);
  }

  static Future<void> _accept(String callId) async {
    if (CallScreen.activeCallIds.contains(callId)) {
      acceptRequest.value = callId;
      return;
    }
    if (FirebaseAuth.instance.currentUser == null || appNavigatorKey.currentState == null) {
      _pendingAccept = callId;
      return;
    }
    try {
      final snap = await FirebaseFirestore.instance.collection('calls').doc(callId).get();
      final data = snap.data();
      if (data == null || data['status'] != 'ringing') {
        await dismiss(callId);
        return;
      }
      open(callId, data, autoAccept: true);
    } catch (e) {
      debugPrint('Open accepted call failed: $e');
    }
  }

  /// Opens the incoming call screen (unless it is already showing).
  static void open(String callId, Map<String, dynamic> data, {bool autoAccept = false}) {
    if (CallScreen.activeCallIds.contains(callId)) {
      if (autoAccept) acceptRequest.value = callId;
      return;
    }
    final nav = appNavigatorKey.currentState;
    if (nav == null) return;
    nav.push(MaterialPageRoute(
      builder: (_) => CallScreen.incoming(
        callId: callId,
        otherUserId: data['callerId'] as String? ?? '',
        otherName: data['callerName'] as String? ?? 'Someone',
        otherPhoto: data['callerPhoto'] as String?,
        autoAccept: autoAccept,
      ),
    ));
  }

  /// Removes the native ringing screen / notification for this call.
  static Future<void> dismiss(String callId) async {
    if (!_supported) return;
    try {
      await FlutterCallkitIncoming.endCall(_uuid(callId));
    } catch (_) {}
  }

  static Future<void> _markDeclined(String callId) async {
    try {
      final ref = FirebaseFirestore.instance.collection('calls').doc(callId);
      final snap = await ref.get();
      if (snap.data()?['status'] != 'ringing') return;
      await ref.update({'status': 'declined', 'endedAt': FieldValue.serverTimestamp()});
    } catch (e) {
      debugPrint('Decline from call screen failed: $e');
    }
  }

  /// The native call UI wants a UUID; Firestore ids aren't. Derive a
  /// stable one from the call id.
  static String _uuid(String callId) {
    int h1 = 0xcbf29ce4, h2 = 0x84222325, h3 = 0x01000193, h4 = 0x811c9dc5;
    for (final c in callId.codeUnits) {
      h1 = ((h1 ^ c) * 0x01000193) & 0xffffffff;
      h2 = ((h2 ^ (c + 7)) * 0x01000193) & 0xffffffff;
      h3 = ((h3 ^ (c + 13)) * 0x01000193) & 0xffffffff;
      h4 = ((h4 ^ (c + 29)) * 0x01000193) & 0xffffffff;
    }
    String hex(int v) => v.toRadixString(16).padLeft(8, '0');
    final s = '${hex(h1)}${hex(h2)}${hex(h3)}${hex(h4)}';
    return '${s.substring(0, 8)}-${s.substring(8, 12)}-4${s.substring(13, 16)}-'
        'a${s.substring(17, 20)}-${s.substring(20, 32)}';
  }
}
