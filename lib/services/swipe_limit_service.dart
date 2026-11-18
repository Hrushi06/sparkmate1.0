import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

/// Reads the daily swipe allowance.
///
/// The count itself is kept by the server (Cloud Function `onLikeCreated` /
/// `onPassCreated`), which also deletes swipes over the limit, so this is
/// only for showing the user how many they have left.
class SwipeLimitService {
  static const int freeSwipeLimit = 25;

  /// Same key the server uses: UTC date, YYYY-MM-DD.
  static String _todayKey() =>
      DateTime.now().toUtc().toIso8601String().substring(0, 10);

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
    if (_isPremium(userDoc.data())) return 999;

    final countDoc = await db.collection('swipe_counts').doc(uid).get();
    final data = countDoc.data();
    if (data == null || data['date'] != _todayKey()) return freeSwipeLimit;

    final count = (data['count'] as num? ?? 0).toInt();
    return (freeSwipeLimit - count).clamp(0, freeSwipeLimit);
  }
}
