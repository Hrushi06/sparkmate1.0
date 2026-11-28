import 'package:flutter/material.dart';

/// One choice in a profile question: a stored value and an emoji for display.
class ProfileOption {
  const ProfileOption(this.value, [this.emoji = '']);
  final String value;
  final String emoji;
}

/// Every answer a profile can hold, shared by profile setup, edit profile,
/// the profile view and the Preferences (filters) screen so the wording and
/// stored values always match.
class ProfileOptions {
  ProfileOptions._();

  /// Top of the distance sliders; at or past it means "Anywhere" (no limit).
  /// Must match DISTANCE_ANYWHERE_KM in functions/index.js.
  static const double anywhereKm = 150;

  /// filters.maxDistance in km. It was saved in miles before the app
  /// switched to km; those docs have no `distanceUnit: "km"`, so convert.
  static double maxDistanceKm(Map? filters, {double fallback = 100}) {
    final raw = (filters?['maxDistance'] as num?)?.toDouble();
    if (raw == null) return fallback;
    return filters?['distanceUnit'] == 'km' ? raw : raw * 1.60934;
  }

  static const int maxPhotos = 6;

  /// The first [facePhotoSlots] photos must clearly show the owner's face.
  static const int facePhotoSlots = 2;

  static const int minHeightCm = 140;
  static const int maxHeightCm = 220;

  // ── Relationship goal (stored as `lookingFor`) ─────────────────────────
  static const goals = [
    ProfileOption('Life partner', '💍'),
    ProfileOption('Long-term relationship', '❤️'),
    ProfileOption('Long-term, open to short', '🌱'),
    ProfileOption('Short-term, open to long', '🥂'),
    ProfileOption('Something casual', '✨'),
    ProfileOption('New friends', '👋'),
    ProfileOption('Still figuring it out', '🤔'),
  ];

  // ── Beliefs ────────────────────────────────────────────────────────────
  static const religions = [
    ProfileOption('Hindu'),
    ProfileOption('Muslim'),
    ProfileOption('Christian'),
    ProfileOption('Sikh'),
    ProfileOption('Jain'),
    ProfileOption('Buddhist'),
    ProfileOption('Parsi'),
    ProfileOption('Jewish'),
    ProfileOption('Spiritual'),
    ProfileOption('Agnostic'),
    ProfileOption('Atheist'),
    ProfileOption('Other'),
    ProfileOption('Prefer not to say'),
  ];

  // ── Languages (mother tongue is one of these, `languages` is a list) ──
  static const languages = [
    'Hindi', 'English', 'Marathi', 'Bengali', 'Telugu', 'Tamil', 'Gujarati',
    'Kannada', 'Malayalam', 'Punjabi', 'Odia', 'Urdu', 'Assamese', 'Konkani',
    'Bhojpuri', 'Maithili', 'Rajasthani', 'Haryanvi', 'Tulu', 'Kashmiri',
    'Sindhi', 'Nepali', 'Manipuri', 'Sanskrit', 'Spanish', 'French', 'German',
    'Arabic', 'Mandarin', 'Japanese', 'Russian', 'Portuguese', 'Other',
  ];

  // ── Habits ─────────────────────────────────────────────────────────────
  static const smoking = [
    ProfileOption('Never', '🚭'),
    ProfileOption('Socially', '🌙'),
    ProfileOption('Regularly', '🚬'),
    ProfileOption('Trying to quit', '💪'),
  ];

  static const drinking = [
    ProfileOption('Never', '🧃'),
    ProfileOption('Rarely', '🥤'),
    ProfileOption('Socially', '🥂'),
    ProfileOption('Regularly', '🍷'),
  ];

  // ── Lifestyle ──────────────────────────────────────────────────────────
  static const workout = [
    ProfileOption('Every day', '🔥'),
    ProfileOption('Often', '🏋️'),
    ProfileOption('Sometimes', '🚶'),
    ProfileOption('Never', '🛋️'),
  ];

  static const diet = [
    ProfileOption('Vegetarian', '🥗'),
    ProfileOption('Non-vegetarian', '🍗'),
    ProfileOption('Eggetarian', '🥚'),
    ProfileOption('Vegan', '🌱'),
    ProfileOption('Jain food', '🍃'),
    ProfileOption('Anything goes', '🍽️'),
  ];

  static const familyPlans = [
    ProfileOption('Want children', '👶'),
    ProfileOption('Open to children', '🤍'),
    ProfileOption("Don't want children", '🙅'),
    ProfileOption('Have children', '👨‍👧'),
    ProfileOption('Not sure yet', '🤔'),
  ];

  static const educationLevels = [
    ProfileOption('High school', '🏫'),
    ProfileOption('Diploma', '📜'),
    ProfileOption("Bachelor's", '🎓'),
    ProfileOption("Master's", '📘'),
    ProfileOption('Doctorate', '🔬'),
    ProfileOption('Trade school', '🛠️'),
  ];

  static const personality = [
    ProfileOption('Funny', '😂'),
    ProfileOption('Thoughtful', '🧠'),
    ProfileOption('Creative', '🎨'),
    ProfileOption('Ambitious', '💪'),
    ProfileOption('Caring', '🤗'),
    ProfileOption('Adventurous', '🏄'),
    ProfileOption('Bookworm', '📚'),
    ProfileOption('Homebody', '🏡'),
    ProfileOption('Foodie', '🍜'),
    ProfileOption('Music lover', '🎵'),
    ProfileOption('Night owl', '🌙'),
    ProfileOption('Early bird', '☀️'),
  ];

  static String emojiFor(List<ProfileOption> list, String value) {
    for (final o in list) {
      if (o.value == value) return o.emoji;
    }
    return '';
  }

  // ── Reading stored values (handles older formats) ───────────────────────

  static String str(Map<String, dynamic>? data, String key) =>
      (data?[key] ?? '').toString().trim();

  static List<String> list(Map<String, dynamic>? data, String key) {
    final v = data?[key];
    if (v is List) {
      return v.map((e) => e.toString().trim()).where((e) => e.isNotEmpty).toList();
    }
    if (v is String && v.trim().isNotEmpty) {
      // Older profiles typed languages as "English, Hindi".
      return v.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    }
    return const [];
  }

  /// Height in cm from an int or older text like "170 cm"; 0 when unknown.
  static int heightCm(dynamic v) {
    if (v is num) return v.toInt();
    if (v is String) {
      final m = RegExp(r'\d+').firstMatch(v);
      if (m != null) return int.tryParse(m.group(0)!) ?? 0;
    }
    return 0;
  }

  static String formatHeight(int cm) {
    if (cm <= 0) return '';
    final totalInches = (cm / 2.54).round();
    return "$cm cm · ${totalInches ~/ 12}'${totalInches % 12}\"";
  }

  /// Maps the older Yes/No/Sometimes answers to the current wording.
  static String smokingValue(Map<String, dynamic>? d) => switch (str(d, 'smoking')) {
        'No' => 'Never',
        'Yes' => 'Regularly',
        'Sometimes' => 'Socially',
        final s => s,
      };

  static String drinkingValue(Map<String, dynamic>? d) => switch (str(d, 'drinking')) {
        'No' => 'Never',
        'Yes' => 'Regularly',
        final s => s,
      };

  static String workoutValue(Map<String, dynamic>? d) => switch (str(d, 'workout')) {
        'Daily' => 'Every day',
        final s => s,
      };

  /// All languages a person speaks, mother tongue first.
  static List<String> spokenLanguages(Map<String, dynamic>? d) {
    final mother = str(d, 'motherTongue');
    return {if (mother.isNotEmpty) mother, ...list(d, 'languages')}.toList();
  }

  /// Short facts for a profile, in display order.
  static List<ProfileFact> facts(Map<String, dynamic>? d) {
    final height = heightCm(d?['height']);
    final langs = spokenLanguages(d);
    final edu = str(d, 'educationLevel');
    final school = str(d, 'education');
    final job = str(d, 'occupation').isNotEmpty ? str(d, 'occupation') : str(d, 'profession');
    return [
      if (height > 0) ProfileFact(Icons.straighten_rounded, 'Height', formatHeight(height)),
      if (job.isNotEmpty) ProfileFact(Icons.work_outline_rounded, 'Work', job),
      if (edu.isNotEmpty || school.isNotEmpty)
        ProfileFact(Icons.school_outlined, 'Education',
            [edu, school].where((e) => e.isNotEmpty).join(' · ')),
      if (str(d, 'location').isNotEmpty)
        ProfileFact(Icons.location_on_outlined, 'Lives in', str(d, 'location')),
      if (str(d, 'religion').isNotEmpty)
        ProfileFact(Icons.self_improvement_rounded, 'Religion', str(d, 'religion')),
      if (langs.isNotEmpty) ProfileFact(Icons.translate_rounded, 'Speaks', langs.join(', ')),
      if (str(d, 'familyPlans').isNotEmpty)
        ProfileFact(Icons.child_friendly_outlined, 'Family plans', str(d, 'familyPlans')),
    ];
  }

  /// Lifestyle answers as "emoji label" chips.
  static List<String> habitChips(Map<String, dynamic>? d) {
    final s = smokingValue(d), dr = drinkingValue(d), w = workoutValue(d), di = str(d, 'diet');
    String chip(List<ProfileOption> l, String v, String prefix) {
      final e = emojiFor(l, v);
      return '${e.isEmpty ? '' : '$e '}$prefix$v';
    }

    return [
      if (s.isNotEmpty) chip(smoking, s, 'Smoking: '),
      if (dr.isNotEmpty) chip(drinking, dr, 'Drinking: '),
      if (w.isNotEmpty) chip(workout, w, 'Workout: '),
      if (di.isNotEmpty) chip(diet, di, ''),
    ];
  }
}

class ProfileFact {
  const ProfileFact(this.icon, this.label, this.value);
  final IconData icon;
  final String label;
  final String value;
}
