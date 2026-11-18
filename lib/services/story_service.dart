import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:sparkmate/services/match_service.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'dart:io';

class StoryService {
  final _db = FirebaseFirestore.instance;
  final _storage = FirebaseStorage.instance;
  final _currentUid = FirebaseAuth.instance.currentUser?.uid;

  // ── Post a new story ──────────────────────────────────────────
  Future<void> postStory({
    required File imageFile,
    String? caption,
  }) async {
    if (_currentUid == null) return;

    // 1. Upload image to Firebase Storage
    final fileName =
        'stories/${_currentUid}_${DateTime.now().millisecondsSinceEpoch}.jpg';
    final ref = _storage.ref().child(fileName);
    final uploadTask = await ref.putFile(
        imageFile, SettableMetadata(contentType: 'image/jpeg'));
    final imageUrl = await uploadTask.ref.getDownloadURL();

    // 2. Save story metadata to Firestore
    await _db.collection('stories').add({
      'uid': _currentUid,
      'imageUrl': imageUrl,
      'caption': caption ?? '',
      'createdAt': FieldValue.serverTimestamp(),
      'expiresAt': Timestamp.fromDate(
          DateTime.now().add(const Duration(hours: 24))),
      'viewedBy': <String>[],
    });
  }

  // ── Get active stories (not expired) grouped by user ──────────
  Future<Map<String, List<Map<String, dynamic>>>> getActiveStories() async {
    final now = Timestamp.now();

    final snap = await _db
        .collection('stories')
        .where('expiresAt', isGreaterThan: now)
        .orderBy('expiresAt')
        .limit(200)
        .get();

    // Hide stories from people you've blocked.
    final blocked = _currentUid == null
        ? <String>{}
        : await MatchService().getBlockedUserIds(_currentUid!);

    final Map<String, List<Map<String, dynamic>>> grouped = {};

    for (var doc in snap.docs) {
      final data = {...doc.data(), 'storyId': doc.id};
      final uid = data['uid'] as String;
      if (blocked.contains(uid)) continue;
      grouped.putIfAbsent(uid, () => []);
      grouped[uid]!.add(data);
    }

    // Sort inside each list by createdAt
    for (var uid in grouped.keys) {
      grouped[uid]!.sort((a, b) {
        final aTime = a['createdAt'] as Timestamp?;
        final bTime = b['createdAt'] as Timestamp?;
        if (aTime == null || bTime == null) return 0;
        return aTime.compareTo(bTime);
      });
    }

    return grouped;
  }

  // ── Get my stories ────────────────────────────────────────────
  Future<List<Map<String, dynamic>>> getMyStories() async {
    if (_currentUid == null) return [];

    final now = Timestamp.now();
    final snap = await _db
        .collection('stories')
        .where('uid', isEqualTo: _currentUid)
        .where('expiresAt', isGreaterThan: now)
        .orderBy('expiresAt')
        .get();

    final docs = snap.docs
        .map((d) => {...d.data(), 'storyId': d.id})
        .toList();
        
    docs.sort((a, b) {
      final aTime = a['createdAt'] as Timestamp?;
      final bTime = b['createdAt'] as Timestamp?;
      if (aTime == null || bTime == null) return 0;
      return aTime.compareTo(bTime);
    });

    return docs;
  }

  // ── Mark story as viewed ──────────────────────────────────────
  Future<void> markAsViewed(String storyId) async {
    if (_currentUid == null) return;
    await _db.collection('stories').doc(storyId).update({
      'viewedBy': FieldValue.arrayUnion([_currentUid]),
    });
  }

  // ── Delete a story ────────────────────────────────────────────
  Future<void> deleteStory(String storyId) async {
    await _db.collection('stories').doc(storyId).delete();
  }

  // ── Check if current user has viewed a story ──────────────────
  bool hasViewed(Map<String, dynamic> story) {
    if (_currentUid == null) return false;
    final viewedBy = List<String>.from(story['viewedBy'] ?? []);
    return viewedBy.contains(_currentUid);
  }
}
