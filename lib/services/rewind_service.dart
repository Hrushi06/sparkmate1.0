import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Premium-only Rewind on Discover: bring back up to [dailyLimit] of the
/// profiles you just swiped, per day.
class RewindService {
  RewindService._();

  /// How many profiles a premium member can rewind per day. The deck also
  /// only remembers this many recent swipes.
  static const int dailyLimit = 7;

  static String _key() {
    final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
    final today = DateTime.now().toIso8601String().substring(0, 10);
    return 'rewinds_${uid}_$today';
  }

  static Future<int> remaining() async {
    final prefs = await SharedPreferences.getInstance();
    final used = prefs.getInt(_key()) ?? 0;
    return (dailyLimit - used).clamp(0, dailyLimit);
  }

  /// Records one rewind; returns how many are left today.
  static Future<int> use() async {
    final prefs = await SharedPreferences.getInstance();
    final key = _key();
    final used = (prefs.getInt(key) ?? 0) + 1;
    await prefs.setInt(key, used);
    return (dailyLimit - used).clamp(0, dailyLimit);
  }
}
