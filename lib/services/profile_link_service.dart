import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:sparkmate/data/app_info.dart';
import 'package:sparkmate/screens/match_popup_screen.dart';
import 'package:sparkmate/screens/profile_detail_screen.dart';
import 'package:sparkmate/services/match_service.dart';
import 'package:sparkmate/services/swipe_limit_service.dart';

/// Opens shared profile links: https://sparkmate1.web.app/u/<uid> (from a
/// QR code or a message) and sparkmate://u/<uid> (from the web page's
/// "Open in SparkMate" button).
///
/// [start] listens from app launch; the uid waits in [pending] until the
/// signed-in home screen calls [openPending].
class ProfileLinkService {
  ProfileLinkService._();

  static final pending = ValueNotifier<String?>(null);
  static StreamSubscription<Uri>? _sub;
  static bool _opening = false;

  static void start() {
    if (_sub != null) return;
    // Also delivers the link the app was launched with.
    _sub = AppLinks().uriLinkStream.listen(
      (uri) {
        final uid = uidFrom(uri);
        if (uid != null) pending.value = uid;
      },
      onError: (Object e) => debugPrint('Profile link error: $e'),
    );
  }

  static final _validUid = RegExp(r'^[A-Za-z0-9_-]{1,128}$');

  /// The profile uid in a share link, or null if it isn't one.
  static String? uidFrom(Uri uri) {
    String? id;
    if (uri.scheme == 'sparkmate' && uri.host == 'u' && uri.pathSegments.isNotEmpty) {
      id = uri.pathSegments.first;
    } else if ((uri.scheme == 'https' || uri.scheme == 'http') &&
        uri.host == AppInfo.linkHost &&
        uri.pathSegments.length >= 2 &&
        uri.pathSegments.first == 'u') {
      id = uri.pathSegments[1];
    }
    return id != null && _validUid.hasMatch(id) ? id : null;
  }

  /// Shows the waiting profile, if any. Call once the user is signed in
  /// with a finished profile.
  static Future<void> openPending(BuildContext context) async {
    final uid = pending.value;
    if (uid == null || _opening) return;
    pending.value = null;
    _opening = true;
    try {
      await _open(context, uid);
    } finally {
      _opening = false;
    }
  }

  static Future<void> _open(BuildContext context, String uid) async {
    final me = FirebaseAuth.instance.currentUser?.uid;
    if (me == null) return;
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final db = FirebaseFirestore.instance;

    Map<String, dynamic>? user;
    var decided = false;
    try {
      final doc = await db.collection('users').doc(uid).get();
      if (doc.exists) user = {...doc.data()!, 'uid': uid};
      if (uid != me && user != null) {
        final checks = await Future.wait([
          db.doc('users/$me/blocked_users/$uid').get(),
          db.doc('matches/$me/users/$uid').get(),
          db.doc('swipes/$me/liked/$uid').get(),
          db.doc('swipes/$me/superLiked/$uid').get(),
          db.doc('swipes/$me/passed/$uid').get(),
        ]);
        if (checks[0].exists) user = null; // You blocked them.
        decided = checks.skip(1).any((d) => d.exists);
      }
    } catch (e) {
      debugPrint('Profile link load failed: $e');
    }

    if (user == null) {
      messenger.showSnackBar(const SnackBar(content: Text("This profile isn't available.")));
      return;
    }

    final profile = user;
    final result = await navigator.push<String>(MaterialPageRoute(
      builder: (_) => ProfileDetailScreen(
        user: profile,
        // Like / Pass only for someone you haven't answered yet.
        showActions: uid != me && !decided,
      ),
    ));

    if (result == 'nope') {
      try {
        await MatchService().savePass(me, uid);
      } catch (_) {
        messenger.showSnackBar(const SnackBar(content: Text("Couldn't save. Try again.")));
      }
    } else if (result == 'like') {
      if (!await SwipeLimitService.canSwipe()) {
        messenger.showSnackBar(const SnackBar(
          content: Text("You're out of likes for today. They reset tomorrow."),
        ));
        return;
      }
      try {
        await MatchService().saveLike(me, uid);
      } catch (_) {
        messenger.showSnackBar(const SnackBar(content: Text("Couldn't send your like. Try again.")));
        return;
      }
      final matched = await MatchService().waitForMatch(me, uid, timeout: const Duration(seconds: 10));
      if (matched) {
        navigator.push(MaterialPageRoute(
          builder: (_) => MatchPopupScreen(
            name: (profile['name'] ?? 'User').toString(),
            photoUrl: (profile['photoUrl'] ?? '').toString(),
            otherUserId: uid,
          ),
        ));
      } else {
        messenger.showSnackBar(const SnackBar(content: Text('Like sent 💘')));
      }
    }
  }
}
