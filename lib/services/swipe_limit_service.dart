import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

/// Reads the daily swipe allowance.
///
/// The count itself is kept by the server (Cloud Function `onLikeCreated` /
/// `onPassCreated`), which also deletes swipes over the limit, so this is
/// only for showing the user how many they have left.
class SwipeLimitService {
  /// Must match FREE_DAILY_SWIPES / PREMIUM_DAILY_SWIPES in functions/index.js.
  static const int freeSwipeLimit = 30;
  static const int premiumSwipeLimit = 1000;

  /// Must match FREE_DAILY_SUPER_LIKES / PREMIUM_DAILY_SUPER_LIKES.
  static const int freeSuperLikeLimit = 1;
  static const int premiumSuperLikeLimit = 5;

  /// Same key the server uses: UTC date, YYYY-MM-DD.
  static String _todayKey() =>
      DateTime.now().toUtc().toIso8601String().substring(0, 10);

  /// Whether the signed-in user currently has premium.
  static Future<bool> isPremiumUser() async {
    final uid = FirebaseAuth.instance.currentUser!.uid;
    final doc = await FirebaseFirestore.instance.collection('users').doc(uid).get();
    return _isPremium(doc.data());
  }

  static bool _isPremium(Map<String, dynamic>? user) {
    if (user?['isPremium'] != true) return false;
    final expires = user?['premiumExpiresAt'];
    return expires is! Timestamp || expires.toDate().isAfter(DateTime.now());
  }

  static Future<bool> canSwipe() async => (await getRemainingSwipes()) > 0;

  static Future<int> getRemainingSwipes() async {
    final uid = FirebaseAuth.instance.currentUser!.uid;
    final db = FirebaseFirestore.instance;
    final userDoc = await db.collection('users').doc(uid).get();
    final limit = _isPremium(userDoc.data()) ? premiumSwipeLimit : freeSwipeLimit;

    final countDoc = await db.collection('swipe_counts').doc(uid).get();
    final data = countDoc.data();
    if (data == null || data['date'] != _todayKey()) return limit;

    final count = (data['count'] as num? ?? 0).toInt();
    return (limit - count).clamp(0, limit);
  }

  /// Super likes left today (counted separately from swipes on the server).
  static Future<int> getRemainingSuperLikes() async {
    final uid = FirebaseAuth.instance.currentUser!.uid;
    final db = FirebaseFirestore.instance;
    final userDoc = await db.collection('users').doc(uid).get();
    final limit =
        _isPremium(userDoc.data()) ? premiumSuperLikeLimit : freeSuperLikeLimit;

    final countDoc = await db.collection('swipe_counts').doc(uid).get();
    final data = countDoc.data();
    if (data == null || data['date'] != _todayKey()) return limit;

    final used = (data['superLikes'] as num? ?? 0).toInt();
    return (limit - used).clamp(0, limit);
  }
}
