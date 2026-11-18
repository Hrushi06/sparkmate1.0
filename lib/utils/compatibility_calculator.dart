import 'dart:math';

class CompatibilityCalculator {
  /// Calculates a compatibility score (0-100) between two users.
  static int calculateScore(Map<String, dynamic> user1, Map<String, dynamic> user2) {
    int score = 50; // Base score

    // 1. Interests (Up to +30 points)
    final interests1 = List<String>.from(user1['interests'] ?? []);
    final interests2 = List<String>.from(user2['interests'] ?? []);
    
    if (interests1.isNotEmpty && interests2.isNotEmpty) {
      final Set<String> set1 = interests1.toSet();
      final Set<String> set2 = interests2.toSet();
      final commonCount = set1.intersection(set2).length;
      
      // Each common interest is worth 10 points, max 30
      score += min(30, commonCount * 10);
    }

    // 2. Looking For (Up to +15 points)
    final lookingFor1 = user1['lookingFor'] as String?;
    final lookingFor2 = user2['lookingFor'] as String?;
    
    if (lookingFor1 != null && lookingFor2 != null && lookingFor1.isNotEmpty && lookingFor2.isNotEmpty) {
      if (lookingFor1 == lookingFor2) {
        score += 15; // Exact match on relationship goals
      } else if (lookingFor1.contains("long") && lookingFor2.contains("long")) {
        score += 10; // Similar goals
      } else if (lookingFor1.contains("short") && lookingFor2.contains("short")) {
        score += 10;
      }
    }

    // 3. Age (Up to +5 points for similar age)
    final age1 = user1['age'];
    final age2 = user2['age'];
    if (age1 is int && age2 is int) {
      final diff = (age1 - age2).abs();
      if (diff <= 3) {
        score += 5;
      } else if (diff <= 7) {
        score += 2;
      }
    }

    // Clamp between 0 and 100
    return max(0, min(100, score));
  }
}
