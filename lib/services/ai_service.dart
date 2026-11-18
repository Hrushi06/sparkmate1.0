import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:sparkmate/services/backend.dart';

/// AI-written openers and date ideas.
///
/// The Gemini API key lives only on the server (Cloud Function
/// `generateAiSuggestion`). If the function is unavailable — not deployed,
/// no key configured, daily limit reached — we fall back to a template.
class AIService {
  static Future<String?> generateIcebreaker(String otherUserId) =>
      _generate('icebreaker', otherUserId);

  static Future<String?> generateMeetupSuggestion(String otherUserId) =>
      _generate('meetup', otherUserId);

  static Future<String?> _generate(String kind, String otherUserId) async {
    try {
      final result = await Backend.call('generateAiSuggestion', {
        'kind': kind,
        'otherUserId': otherUserId,
      });
      final text = (result['text'] as String?)?.trim();
      if (text != null && text.isNotEmpty) return text;
    } catch (e) {
      debugPrint('AI suggestion unavailable, using template: $e');
    }
    return _template(kind, otherUserId);
  }

  static Future<String?> _template(String kind, String otherUserId) async {
    try {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(otherUserId)
          .get();
      final data = doc.data() ?? {};
      final name = data['name'] ?? 'there';
      final interests = List<String>.from(data['interests'] ?? []);
      final interest = interests.isNotEmpty ? interests.first : null;

      if (kind == 'icebreaker') {
        return interest != null
            ? "Hey $name! I noticed you're into $interest. What's your favorite thing about it?"
            : "Hey $name! How's your day going? I'd love to hear more about what you enjoy.";
      }
      return interest != null
          ? "Hey $name, since you're into $interest, would you be down to grab coffee and chat about it sometime soon?"
          : "Hey $name, I'd love to grab a coffee or drink sometime. Are you free next week?";
    } catch (e) {
      debugPrint('Error building AI fallback: $e');
      return null;
    }
  }
}
