import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:sparkmate/services/backend.dart';

class MatchService {
  final _db = FirebaseFirestore.instance;

  Future<void> saveLike(String fromUid, String toUid) =>
      _db
          .collection('swipes')
          .doc(fromUid)
          .collection('liked')
          .doc(toUid)
          .set({'timestamp': FieldValue.serverTimestamp()});

  Future<void> savePass(String fromUid, String toUid) =>
      _db
          .collection('swipes')
          .doc(fromUid)
          .collection('passed')
          .doc(toUid)
          .set({'timestamp': FieldValue.serverTimestamp()});

  /// Matches are created by the server when a like is mutual. After liking
  /// someone, call this to find out whether it turned into a match.
  Future<bool> waitForMatch(
    String myUid,
    String otherUid, {
    Duration timeout = const Duration(seconds: 6),
  }) async {
    final ref =
        _db.collection('matches').doc(myUid).collection('users').doc(otherUid);
    try {
      return await ref
          .snapshots()
          .firstWhere((snap) => snap.exists)
          .then((_) => true)
          .timeout(timeout);
    } on TimeoutException {
      return false;
    } catch (_) {
      return false;
    }
  }

  Stream<QuerySnapshot> getMatchesStream(String uid) =>
      _db
          .collection('matches')
          .doc(uid)
          .collection('users')
          .orderBy('matchedAt', descending: true)
          .snapshots();

  // ── Block a user ────────────────────────────────────────────────
  /// Blocks [blockedUid]; the server removes the match, likes and chat.
  Future<void> blockUser(String myUid, String blockedUid) =>
      Backend.call('blockUser', {'targetUid': blockedUid});

  // ── Unmatch a user (without blocking) ───────────────────────────
  /// Removes the match and chat on both sides. The user may appear again
  /// in the swipe deck later.
  Future<void> unmatchUser(String myUid, String otherUid) =>
      Backend.call('unmatchUser', {'targetUid': otherUid});

  // ── Get blocked user IDs ────────────────────────────────────────
  Future<Set<String>> getBlockedUserIds(String uid) async {
    final snap = await _db
        .collection('users')
        .doc(uid)
        .collection('blocked_users')
        .get();
    return snap.docs.map((d) => d.id).toSet();
  }

  // ── Check if a specific user is blocked ─────────────────────────
  Future<bool> isBlocked(String myUid, String otherUid) async {
    final doc = await _db
        .collection('users')
        .doc(myUid)
        .collection('blocked_users')
        .doc(otherUid)
        .get();
    return doc.exists;
  }

  // ── Unblock a user ──────────────────────────────────────────────
  Future<void> unblockUser(String myUid, String blockedUid) async {
    await _db
        .collection('users')
        .doc(myUid)
        .collection('blocked_users')
        .doc(blockedUid)
        .delete();
  }
}
