import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

/// Your own per-chat settings: which chats are archived and which
/// wallpaper each chat uses. Stored in `users/{uid}/private/chatPrefs`,
/// which only you can read, so the other person never sees them and they
/// follow you to a new phone.
///
/// Shape: `{archived: {otherUid: true}, themes: {otherUid: themeId}}`.
class ChatPrefsService {
  ChatPrefsService._();

  static DocumentReference<Map<String, dynamic>> _doc(String uid) => FirebaseFirestore.instance
      .collection('users')
      .doc(uid)
      .collection('private')
      .doc('chatPrefs');

  static String get _me => FirebaseAuth.instance.currentUser!.uid;

  static Stream<Map<String, dynamic>> _prefs() =>
      _doc(_me).snapshots().map((s) => s.data() ?? const {});

  /// Uids of the chats you archived.
  static Stream<Set<String>> archived() => _prefs().map((d) {
        final m = d['archived'];
        if (m is! Map) return <String>{};
        return {
          for (final e in m.entries)
            if (e.value == true) e.key.toString(),
        };
      });

  static Future<void> setArchived(String otherUid, bool archived) {
    return _doc(_me).set({
      'archived': {otherUid: archived ? true : FieldValue.delete()},
    }, SetOptions(merge: true));
  }

  /// The wallpaper id chosen for the chat with [otherUid], or null.
  static Stream<String?> theme(String otherUid) => _prefs().map((d) {
        final m = d['themes'];
        return m is Map ? m[otherUid] as String? : null;
      });

  /// [themeId] null goes back to the plain background.
  static Future<void> setTheme(String otherUid, String? themeId) {
    return _doc(_me).set({
      'themes': {otherUid: themeId ?? FieldValue.delete()},
    }, SetOptions(merge: true));
  }
}
