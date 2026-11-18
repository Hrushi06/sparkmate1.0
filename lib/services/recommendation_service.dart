import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'dart:math';

/// Computes and caches daily recommended profiles for the current user.
///
/// Algorithm weights:
///   - Shared interests     : 30 pts each (max 90)
///   - Shared personality   : 20 pts each (max 60)
///   - Shared lifestyle     : 10 pts each (max 40)
///   - Age proximity        : up to 20 pts  (0–10 yr diff)
///   - Location proximity   : up to 30 pts  (<50 km)
///   - Same looking-for     : 25 pts
///
/// Total possible ≈ 265 pts → normalised to 0–100 % compatibility.
class RecommendationService {
  static final _db = FirebaseFirestore.instance;
  static final _auth = FirebaseAuth.instance;

  // ── Public API ──────────────────────────────────────────────────────────

  /// Returns today's recommended matches (up to [limit]).
  /// Reads from cache first; recomputes only if the cache is stale (>24 h).
  static Future<List<Map<String, dynamic>>> getDailyRecommendations({
    int limit = 10,
  }) async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) return [];

    // 1. Try cache
    final cached = await _readCache(uid);
    if (cached != null) return cached.take(limit).toList();

    // 2. Recompute
    final recs = await _computeRecommendations(uid, limit);

    // 3. Persist cache
    await _writeCache(uid, recs);

    return recs;
  }

  /// Clears the daily cache so it recomputes on next call.
  static Future<void> refreshRecommendations() async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) return;
    await _db
        .collection('users')
        .doc(uid)
        .collection('daily_recs')
        .doc('cache')
        .delete();
  }

  // ── Internal helpers ────────────────────────────────────────────────────

  static Future<List<Map<String, dynamic>>?> _readCache(String uid) async {
    final doc = await _db
        .collection('users')
        .doc(uid)
        .collection('daily_recs')
        .doc('cache')
        .get();

    if (!doc.exists) return null;

    final data = doc.data()!;
    final generatedAt = (data['generatedAt'] as Timestamp?)?.toDate();
    if (generatedAt == null) return null;

    // Cache is valid for 24 hours
    if (DateTime.now().difference(generatedAt).inHours < 24) {
      final list = List<Map<String, dynamic>>.from(
        (data['recs'] as List).map((e) => Map<String, dynamic>.from(e)),
      );
      return list;
    }
    return null;
  }

  static Future<void> _writeCache(
    String uid,
    List<Map<String, dynamic>> recs,
  ) async {
    await _db
        .collection('users')
        .doc(uid)
        .collection('daily_recs')
        .doc('cache')
        .set({
      'generatedAt': FieldValue.serverTimestamp(),
      'recs': recs,
    });
  }

  static Future<List<Map<String, dynamic>>> _computeRecommendations(
    String uid,
    int limit,
  ) async {
    // Fetch current user's profile
    final myDoc = await _db.collection('users').doc(uid).get();
    if (!myDoc.exists) return [];
    final me = myDoc.data()!;

    // Users I've already interacted with
    final likedSnap = await _db
        .collection('swipes')
        .doc(uid)
        .collection('liked')
        .get();
    final passedSnap = await _db
        .collection('swipes')
        .doc(uid)
        .collection('passed')
        .get();
    final seen = <String>{
      uid,
      ...likedSnap.docs.map((d) => d.id),
      ...passedSnap.docs.map((d) => d.id),
    };

    // Blocked users
    final blockedSnap = await _db
        .collection('users')
        .doc(uid)
        .collection('blocked_users')
        .get();
    for (final d in blockedSnap.docs) {
      seen.add(d.id);
    }

    // Fetch all users
    final allSnap = await _db.collection('users').get();

    final scored = <Map<String, dynamic>>[];

    for (final doc in allSnap.docs) {
      if (seen.contains(doc.id)) continue;
      final data = doc.data();
      if (data['profileCompleted'] != true) continue;
      if (data['isGhostMode'] == true) continue;

      // Gender filter
      final interestedIn = me['filters']?['interestedIn'] ?? 'Everyone';
      if (interestedIn != 'Everyone') {
        final theirGender = (data['gender'] ?? '') as String;
        if (!theirGender.toLowerCase().contains(
              interestedIn.toLowerCase().replaceAll('s', ''),
            )) {
          continue;
        }
      }

      final score = _score(me, data);
      scored.add({
        ...data,
        'uid': doc.id,
        'compatibilityScore': score,
      });
    }

    // Sort by score descending, shuffle top candidates slightly for variety
    scored.sort(
      (a, b) => (b['compatibilityScore'] as int)
          .compareTo(a['compatibilityScore'] as int),
    );

    // Add light randomness: shuffle top 30 and take first [limit]
    final top = scored.take(30).toList()..shuffle(Random());
    return top.take(limit).toList();
  }

  /// Returns a score 0–100 between two user profiles.
  static int _score(
    Map<String, dynamic> me,
    Map<String, dynamic> other,
  ) {
    int raw = 0;
    const int maxRaw = 265;

    // Shared interests (30 pts each, cap 3)
    final myInterests = List<String>.from(me['interests'] ?? []);
    final theirInterests = List<String>.from(other['interests'] ?? []);
    final sharedInterests =
        myInterests.where((i) => theirInterests.contains(i)).length;
    raw += min(sharedInterests, 3) * 30;

    // Shared personality (20 pts each, cap 3)
    final myPersonality = List<String>.from(me['personality'] ?? []);
    final theirPersonality = List<String>.from(other['personality'] ?? []);
    final sharedPersonality =
        myPersonality.where((i) => theirPersonality.contains(i)).length;
    raw += min(sharedPersonality, 3) * 20;

    // Shared lifestyle (10 pts each, cap 4)
    final myLifestyle = List<String>.from(me['lifestyle'] ?? []);
    final theirLifestyle = List<String>.from(other['lifestyle'] ?? []);
    final sharedLifestyle =
        myLifestyle.where((i) => theirLifestyle.contains(i)).length;
    raw += min(sharedLifestyle, 4) * 10;

    // Same looking-for
    if (me['lookingFor'] != null &&
        me['lookingFor'] == other['lookingFor']) {
      raw += 25;
    }

    // Age proximity (max 20 pts — 0 diff = 20, 10+ diff = 0)
    final myAge = (me['age'] as num?)?.toInt() ?? 0;
    final theirAge = (other['age'] as num?)?.toInt() ?? 0;
    final ageDiff = (myAge - theirAge).abs();
    if (ageDiff <= 10) {
      raw += (20 - ageDiff * 2).clamp(0, 20);
    }

    // Location proximity (max 30 pts)
    final myLat = (me['latitude'] as num?)?.toDouble();
    final myLng = (me['longitude'] as num?)?.toDouble();
    final theirLat = (other['latitude'] as num?)?.toDouble();
    final theirLng = (other['longitude'] as num?)?.toDouble();
    if (myLat != null && myLng != null && theirLat != null && theirLng != null) {
      final distKm = _haversine(myLat, myLng, theirLat, theirLng);
      if (distKm < 10) {
        raw += 30;
      } else if (distKm < 50) {
        raw += 20;
      } else if (distKm < 100) {
        raw += 10;
      }
    }

    return ((raw / maxRaw) * 100).round().clamp(0, 100);
  }

  /// Haversine distance in km between two lat/lng points.
  static double _haversine(
    double lat1,
    double lon1,
    double lat2,
    double lon2,
  ) {
    const r = 6371.0;
    final dLat = _rad(lat2 - lat1);
    final dLon = _rad(lon2 - lon1);
    final a = sin(dLat / 2) * sin(dLat / 2) +
        cos(_rad(lat1)) * cos(_rad(lat2)) * sin(dLon / 2) * sin(dLon / 2);
    return r * 2 * atan2(sqrt(a), sqrt(1 - a));
  }

  static double _rad(double deg) => deg * pi / 180;
}
