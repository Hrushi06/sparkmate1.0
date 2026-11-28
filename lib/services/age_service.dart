import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

/// Age on the public profile always comes from the private birthday, so it
/// goes up on birthdays and can't be typed in by hand.
class AgeService {
  AgeService._();

  static int fromBirthday(DateTime birthday, [DateTime? now]) {
    final today = now ?? DateTime.now();
    var age = today.year - birthday.year;
    if (today.month < birthday.month ||
        (today.month == birthday.month && today.day < birthday.day)) {
      age--;
    }
    return age;
  }

  /// Updates the signed-in user's public age if their birthday says it
  /// has changed. Cheap: two reads, and a write only after a birthday.
  static Future<void> sync() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    try {
      final userRef = FirebaseFirestore.instance.collection('users').doc(uid);
      final results = await Future.wait([
        userRef.get(),
        userRef.collection('private').doc('info').get(),
      ]);
      final public = results[0].data() ?? const {};
      final private = results[1].data() ?? const {};
      // Older profiles kept the birthday on the public document.
      final raw = (private['dob'] ?? public['dob'] ?? public['birthday'])?.toString().trim();
      final birthday = raw == null || raw.isEmpty ? null : DateTime.tryParse(raw);
      if (birthday == null) return;
      final age = fromBirthday(birthday);
      if (age < 18 || age > 100 || public['age'] == age) return;
      await userRef.update({'age': age});
    } catch (e) {
      debugPrint('Age sync failed: $e');
    }
  }
}
