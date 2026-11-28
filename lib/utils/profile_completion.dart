/// How complete a user's profile is, 0–100. Shared by the profile screen's
/// strength card and the swipe screen's "complete your profile" nudge.
class ProfileCompletion {
  ProfileCompletion._();

  static String _str(Map<String, dynamic> d, String key) => (d[key] ?? "").toString().trim();

  static int percent(Map<String, dynamic>? data) {
    if (data == null) return 0;
    int score = 0;
    if (_str(data, "name").isNotEmpty) score += 20;
    if (_str(data, "bio").isNotEmpty) score += 20;
    // Complete if photoUrl OR at least one in the photos array.
    final hasPhoto = _str(data, "photoUrl").isNotEmpty || (data["photos"] as List?)?.isNotEmpty == true;
    if (hasPhoto) score += 20;
    if ((data["interests"] as List?)?.isNotEmpty == true) score += 20;
    if (_str(data, "lookingFor").isNotEmpty) score += 10;
    // The richer details from setup.
    final details = ["religion", "motherTongue", "smoking", "drinking", "workout", "diet"]
        .where((k) => _str(data, k).isNotEmpty)
        .length;
    if (details >= 4) score += 10;
    return score;
  }
}
