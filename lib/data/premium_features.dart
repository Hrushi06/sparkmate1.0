import 'package:flutter/material.dart';
import 'package:sparkmate/services/rewind_service.dart';
import 'package:sparkmate/services/swipe_limit_service.dart';

/// What SparkMate Premium includes. Shown on the paywall and in the
/// expandable member card on the profile, so both always agree.
class PremiumFeature {
  const PremiumFeature(this.icon, this.title, this.subtitle);
  final IconData icon;
  final String title;
  final String subtitle;
}

class PremiumFeatures {
  PremiumFeatures._();

  static const List<PremiumFeature> all = [
    PremiumFeature(
      Icons.favorite,
      "${SwipeLimitService.premiumSwipeLimit} Swipes a Day",
      "Up from ${SwipeLimitService.freeSwipeLimit} a day on the free plan",
    ),
    PremiumFeature(
      Icons.visibility,
      "See Who Liked You",
      "Match instantly with people who already liked you",
    ),
    PremiumFeature(
      Icons.star,
      "${SwipeLimitService.premiumSuperLikeLimit} Super Likes a Day",
      "Stand out and get noticed faster",
    ),
    PremiumFeature(
      Icons.replay_rounded,
      "${RewindService.dailyLimit} Rewinds a Day",
      "Swiped too fast? Bring back the last profiles you swiped",
    ),
    PremiumFeature(
      Icons.bolt,
      "20 Pulse Likes a Day",
      "React to more Daily Pulse answers (5 a day on the free plan)",
    ),
  ];
}
