import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:sparkmate/screens/main_screen.dart';
import 'package:sparkmate/screens/chat_screen.dart';
import 'package:sparkmate/screens/who_liked_you_screen.dart';
import 'package:sparkmate/services/app_navigator.dart';
import 'package:sparkmate/services/incoming_call_service.dart';
import 'package:sparkmate/widgets/in_app_banner.dart';

/// Push notifications.
///
/// While the app is open, pushes appear as a banner at the top of the
/// screen ([InAppBanner]). Tapping a banner, or a system notification while
/// the app was in the background, opens the matching screen.
///
/// Like, match and message notifications are sent by Cloud Functions
/// (see functions/index.js), so the app never writes them itself.
class NotificationService {
  static final FirebaseMessaging _messaging = FirebaseMessaging.instance;

  static StreamSubscription<RemoteMessage>? _foregroundSub;
  static StreamSubscription<RemoteMessage>? _openedSub;
  static StreamSubscription<String>? _tokenSub;

  /// Safe to call more than once (e.g. after logging out and back in):
  /// listeners are replaced, not duplicated.
  static Future<void> initialize([BuildContext? _]) async {
    try {
      final settings = await _messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
      final allowed =
          settings.authorizationStatus == AuthorizationStatus.authorized ||
              settings.authorizationStatus == AuthorizationStatus.provisional;
      if (!allowed) return;

      await saveToken();

      // The 7:30 PM "Today's Pulse is live" push goes to everyone at once.
      if (!kIsWeb) {
        _messaging.subscribeToTopic('daily_pulse').catchError(
            (Object e) => debugPrint('Pulse topic subscribe failed: $e'));
      }

      // We draw our own banner in the foreground, so don't let iOS show
      // its system banner on top of it.
      await _messaging.setForegroundNotificationPresentationOptions(
        alert: false,
        badge: true,
        sound: false,
      );

      await _foregroundSub?.cancel();
      _foregroundSub = FirebaseMessaging.onMessage.listen(_showForeground);

      await _openedSub?.cancel();
      _openedSub =
          FirebaseMessaging.onMessageOpenedApp.listen((m) => _open(m.data));

      // App launched by tapping a notification.
      final initial = await _messaging.getInitialMessage();
      if (initial != null) _open(initial.data);
    } catch (e) {
      debugPrint("NotificationService initialization failed: $e");
    }
  }

  static Future<void> saveToken() async {
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid == null) return;

      final token = await _messaging.getToken();
      if (token != null) {
        await _tokenRef(uid).set({"fcmToken": token}, SetOptions(merge: true));
      }

      await _tokenSub?.cancel();
      _tokenSub = _messaging.onTokenRefresh.listen((newToken) async {
        final current = FirebaseAuth.instance.currentUser?.uid;
        if (current == null) return;
        try {
          await _tokenRef(current)
              .set({"fcmToken": newToken}, SetOptions(merge: true));
        } catch (e) {
          debugPrint("Error saving refreshed FCM token: $e");
        }
      });
    } catch (e) {
      debugPrint("Error saving FCM token: $e");
    }
  }

  // ── Foreground banner ───────────────────────────────────────────────

  static void _showForeground(RemoteMessage message) {
    final data = message.data;
    final type = data['type'] as String?;
    final title = message.notification?.title ?? '';
    final body = message.notification?.body ?? '';
    if (title.isEmpty && body.isEmpty) return;

    // The call screen opens by itself from a Firestore listener.
    if (type == 'call') return;

    // Already reading this conversation.
    if (type == 'message' && data['senderId'] == ChatScreen.activeChatUserId) {
      return;
    }

    final (icon, avatar) = switch (type) {
      'message' => (Icons.chat_bubble_rounded, data['senderId'] as String?),
      'match' => (Icons.favorite_rounded, data['matchedUserId'] as String?),
      'superlike' => (Icons.star_rounded, null),
      'like' => (Icons.favorite_rounded, null),
      'view' => (Icons.visibility_rounded, null),
      'pulse' => (Icons.bolt_rounded, null),
      _ => (Icons.notifications_rounded, null),
    };

    InAppBanner.show(
      title: title,
      body: body,
      icon: icon,
      avatarUserId: avatar,
      onTap: () => _open(data),
    );
  }

  // ── Opening the right screen ────────────────────────────────────────

  static void _open(Map<String, dynamic> data) {
    final nav = appNavigatorKey.currentState;
    if (nav == null || FirebaseAuth.instance.currentUser == null) return;

    switch (data['type']) {
      case 'message':
        final uid = data['senderId'] as String?;
        if (uid == null || uid == ChatScreen.activeChatUserId) return;
        nav.push(MaterialPageRoute(
          builder: (_) => ChatScreen(
            otherUserId: uid,
            otherUserName: (data['senderName'] as String?) ?? 'Chat',
          ),
        ));
        break;
      case 'match':
        final uid = data['matchedUserId'] as String?;
        if (uid == null || uid == ChatScreen.activeChatUserId) return;
        nav.push(MaterialPageRoute(
          builder: (_) => ChatScreen(
            otherUserId: uid,
            otherUserName: (data['matchedUserName'] as String?) ?? 'Your match',
          ),
        ));
        break;
      case 'call':
        // Tapped "X is calling" (iOS, or Android without the call screen).
        final callId = data['callId'] as String?;
        if (callId == null) return;
        FirebaseFirestore.instance.collection('calls').doc(callId).get().then((snap) {
          final call = snap.data();
          if (call != null && call['status'] == 'ringing') {
            IncomingCallService.open(callId, call);
          }
        }).catchError((Object e) => debugPrint('Open call failed: $e'));
        break;
      case 'pulse':
        nav.popUntil((route) => route.isFirst);
        MainScreen.requestedTab.value = MainScreen.pulseTab;
        break;
      case 'like':
      case 'superlike':
        nav.push(MaterialPageRoute(builder: (_) => const WhoLikedYouScreen(showBack: true)));
        break;
      default:
        break;
    }
  }

  /// Call while still signed in, right before signing out: detaches this
  /// phone from the account so its pushes stop arriving here, and the next
  /// person to log in on this phone gets a fresh token of their own.
  static Future<void> detachDevice() async {
    await _tokenSub?.cancel();
    _tokenSub = null;
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid != null) {
      try {
        await _tokenRef(uid).set({"fcmToken": FieldValue.delete()}, SetOptions(merge: true));
      } catch (e) {
        debugPrint("Couldn't clear FCM token: $e");
      }
    }
    try {
      // Invalidates the old token everywhere (and its topic subscriptions).
      await _messaging.deleteToken();
    } catch (e) {
      debugPrint("Couldn't delete FCM token: $e");
    }
  }

  // Private doc: only the owner (and Cloud Functions) can read the token.
  static DocumentReference<Map<String, dynamic>> _tokenRef(String uid) =>
      FirebaseFirestore.instance
          .collection("users")
          .doc(uid)
          .collection("private")
          .doc("info");
}
