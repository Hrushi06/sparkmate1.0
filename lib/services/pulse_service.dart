import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:sparkmate/services/backend.dart';

/// One side of today's question ("😴 Sleep till noon").
class PulseOption {
  const PulseOption(this.emoji, this.label);
  final String emoji;
  final String label;

  factory PulseOption.from(Object? raw) {
    final m = raw is Map ? raw : const {};
    return PulseOption((m['emoji'] ?? '').toString(), (m['label'] ?? '').toString());
  }

  String get text => emoji.isEmpty ? label : '$emoji $label';
}

class PulsePrompt {
  PulsePrompt({
    required this.id,
    required this.question,
    required this.optionA,
    required this.optionB,
    required this.expiresAt,
    required this.answerCount,
  });

  final String id;
  final String question;
  final PulseOption optionA;
  final PulseOption optionB;
  final DateTime expiresAt;
  final int answerCount;

  PulseOption option(String side) => side == 'A' ? optionA : optionB;

  factory PulsePrompt.from(Map m) => PulsePrompt(
        id: m['id'] as String,
        question: (m['question'] ?? '').toString(),
        optionA: PulseOption.from(m['optionA']),
        optionB: PulseOption.from(m['optionB']),
        expiresAt: DateTime.fromMillisecondsSinceEpoch((m['expiresAt'] as num).toInt()),
        answerCount: (m['answerCount'] as num? ?? 0).toInt(),
      );
}

/// Someone else's answer in the feed.
class PulseCard {
  PulseCard(this.data);
  final Map<String, dynamic> data;

  String get uid => data['uid'] as String;
  String get name => (data['name'] ?? '').toString();
  int? get age => (data['age'] as num?)?.toInt();
  String get photoUrl => (data['photoUrl'] ?? '').toString();
  bool get verified => data['verified'] == true;
  /// Distance in km. Older servers only send miles, so convert those.
  double? get distanceKm {
    final km = (data['distanceKm'] as num?)?.toDouble();
    if (km != null) return km;
    final miles = (data['distanceMiles'] as num?)?.toDouble();
    return miles == null ? null : miles * 1.60934;
  }
  String get option => (data['option'] ?? 'A').toString();
  String get take => (data['take'] ?? '').toString();
  bool get matched => data['vibe'] == 'matched';
}

class PulseFeed {
  PulseFeed({
    required this.prompt,
    required this.myOption,
    required this.myTake,
    required this.likesLeft,
    required this.likesLimit,
    required this.count,
    required this.expanded,
    required this.previews,
    required this.cards,
  });

  final PulsePrompt prompt;
  final String? myOption;
  final String myTake;
  final int likesLeft;
  final int likesLimit;
  final int count;
  final bool expanded;
  final List<String> previews;
  final List<PulseCard> cards;

  bool get answered => myOption != null;

  PulseFeed copyWith({int? likesLeft, List<PulseCard>? cards}) => PulseFeed(
        prompt: prompt,
        myOption: myOption,
        myTake: myTake,
        likesLeft: likesLeft ?? this.likesLeft,
        likesLimit: likesLimit,
        count: count,
        expanded: expanded,
        previews: previews,
        cards: cards ?? this.cards,
      );
}

/// Daily Pulse: one either/or question a day, live from 7:30 PM IST for
/// 24 hours. Everything goes through Cloud Functions (functions/index.js),
/// which only hand out other people's answers once you've answered.
class PulseService {
  PulseService._();

  /// Must match the reactions in functions/index.js.
  static const reactions = <String, String>{
    'agree': '💯 100% Agree',
    'laugh': '😂 Made me laugh',
    'disagree': '🤨 Hard disagree, explain',
  };

  /// Must match PULSE_TAKE_MIN / PULSE_TAKE_MAX in functions/index.js.
  static const takeMinLength = 3;
  static const takeMaxLength = 120;
  static const maxPinned = 3;

  /// The latest feed, shared by the Pulse tab, its tab badge and Discover.
  static final ValueNotifier<PulseFeed?> feed = ValueNotifier(null);

  /// uid → "matched" / "clashed" for everyone who answered today, once
  /// you've answered too. Used for the tag on Discover cards.
  static final ValueNotifier<Map<String, String>> vibes = ValueNotifier(const {});

  static const _istOffset = Duration(hours: 5, minutes: 30);
  static const _dropTime = Duration(hours: 19, minutes: 30);

  /// Key of the Pulse that's live now: the IST date it dropped on.
  /// Same calculation as currentPulseWindow() on the server.
  static String currentKey([DateTime? now]) {
    final t = (now ?? DateTime.now()).toUtc().add(_istOffset).subtract(_dropTime);
    return t.toIso8601String().substring(0, 10);
  }

  static Future<PulseFeed> refresh() async {
    final r = await Backend.call('getPulseFeed');
    final mine = r['myAnswer'] as Map?;
    final result = PulseFeed(
      prompt: PulsePrompt.from(r['prompt'] as Map),
      myOption: mine?['option'] as String?,
      myTake: (mine?['take'] ?? '').toString(),
      likesLeft: (r['likesLeft'] as num? ?? 0).toInt(),
      likesLimit: (r['likesLimit'] as num? ?? 0).toInt(),
      count: (r['count'] as num? ?? 0).toInt(),
      expanded: r['expanded'] == true,
      previews: ((r['previews'] as List?) ?? const []).map((e) => e.toString()).toList(),
      cards: ((r['cards'] as List?) ?? const [])
          .map((c) => PulseCard(Map<String, dynamic>.from(c as Map)))
          .toList(),
    );
    feed.value = result;
    final v = r['vibes'];
    if (v is Map) {
      vibes.value = v.map((k, val) => MapEntry(k.toString(), val.toString()));
    }
    return result;
  }

  static Future<void> submit(String promptId, String option, String take) async {
    await Backend.call('submitPulseAnswer', {
      'promptId': promptId,
      'option': option,
      'take': take.trim(),
    });
  }

  /// Sends a Pulse Like; returns how many are left today.
  static Future<int> like(String targetUid, String reaction) async {
    final r = await Backend.call('sendPulseLike', {
      'targetUid': targetUid,
      'reaction': reaction,
    });
    return (r['likesLeft'] as num? ?? 0).toInt();
  }

  /// Your past answers, newest first (for choosing Pinned Pulses).
  static Future<List<Map<String, dynamic>>> history(String uid) async {
    final snap = await FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('pulse_history')
        .orderBy('answeredAt', descending: true)
        .limit(60)
        .get();
    return [for (final d in snap.docs) {...d.data(), 'promptId': d.id}];
  }

  static Future<List<Map<String, dynamic>>> setPinned(List<String> promptIds) async {
    final r = await Backend.call('setPinnedPulses', {'promptIds': promptIds});
    return ((r['pinned'] as List?) ?? const [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
  }

  /// "Active today" for a profile in the Discover deck.
  static bool isActiveToday(Map<String, dynamic> user) =>
      user['pulseActive'] == currentKey();

  static void clear() {
    feed.value = null;
    vibes.value = const {};
  }
}
