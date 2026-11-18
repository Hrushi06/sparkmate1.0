import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:sparkmate/services/match_service.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:swipe_cards/swipe_cards.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:sparkmate/screens/match_popup_screen.dart';
import 'package:sparkmate/theme/app_colors.dart';

import 'package:sparkmate/services/swipe_limit_service.dart';
import 'package:sparkmate/services/location_service.dart';
import 'package:sparkmate/screens/filter_screen.dart';
import 'package:sparkmate/screens/search_screen.dart';
import 'package:sparkmate/screens/nearby_map_screen.dart';
import 'package:sparkmate/screens/super_like_animation.dart';
import 'package:sparkmate/widgets/like_heart_animation.dart';
import 'package:sparkmate/widgets/stories_strip.dart';
import 'package:sparkmate/screens/profile_screen.dart';
import 'package:sparkmate/screens/premium_paywall_screen.dart';
import 'package:sparkmate/utils/compatibility_calculator.dart';
import 'package:sparkmate/theme/app_type.dart';


class SwipeScreen extends StatefulWidget {
  const SwipeScreen({super.key});

  @override
  State<SwipeScreen> createState() => _SwipeScreenState();
}

class _SwipeScreenState extends State<SwipeScreen> {
  final currentUser = FirebaseAuth.instance.currentUser!;
  List<SwipeItem> swipeItems = [];
  MatchEngine? matchEngine;
  bool isLoading = true;
  int remainingSwipes = 10;
  final List<Map<String, dynamic>> _swipeHistory = [];
  final _heartKey = GlobalKey<LikeHeartAnimationState>();
  Map<String, dynamic>? _myData;

  Future<void> _openFilters() async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const FilterScreen()),
    );
    if (saved == true) loadUsers();
  }

  @override
  void initState() {
    super.initState();
    loadUsers();
  }

  Future<void> loadUsers() async {
    setState(() => isLoading = true);

    try {
      remainingSwipes = await SwipeLimitService.getRemainingSwipes();

      final myDoc = await FirebaseFirestore.instance
          .collection("users")
          .doc(currentUser.uid)
          .get();
      final myData = myDoc.data();
      _myData = myData;



      final filters = myData?["filters"];
      final interestedIn = filters?["interestedIn"] ?? "Everyone";
      final minAge = ((filters?["minAge"] as num?) ?? 18).toInt();
      final maxAge = ((filters?["maxAge"] as num?) ?? 60).toInt();
      final minHeight = ((filters?["minHeight"] as num?) ?? 140).toInt();
      final maxDistance = ((filters?["maxDistance"] as num?) ?? 100).toInt();
      final educationFilter = filters?["education"] ?? "Any";
      final professionFilter = filters?["profession"] ?? "Any";
      final interestFilter = filters?["interest"] ?? "";

      final myLat = (myData?["latitude"] as num?)?.toDouble();
      final myLng = (myData?["longitude"] as num?)?.toDouble();

    final usersSnap =
        await FirebaseFirestore.instance.collection("users").get();
        
    final docs = usersSnap.docs.toList();
    bool boosted(Map<String, dynamic> d) {
      final expires = d["boostExpiresAt"];
      return expires is Timestamp && expires.toDate().isAfter(DateTime.now());
    }
    docs.sort((a, b) {
      final aBoost = boosted(a.data()) ? 1 : 0;
      final bBoost = boosted(b.data()) ? 1 : 0;
      return bBoost.compareTo(aBoost);
    });

    final likedSnap = await FirebaseFirestore.instance
        .collection("swipes")
        .doc(currentUser.uid)
        .collection("liked")
        .get();
    final passedSnap = await FirebaseFirestore.instance
        .collection("swipes")
        .doc(currentUser.uid)
        .collection("passed")
        .get();

    final interactedIds = <String>{};
    for (var doc in likedSnap.docs) {
      interactedIds.add(doc.id);
    }
    for (var doc in passedSnap.docs) {
      interactedIds.add(doc.id);
    }
    // Never show people you've blocked.
    interactedIds
        .addAll(await MatchService().getBlockedUserIds(currentUser.uid));

    List<SwipeItem> items = [];
    List<SwipeItem> itemsIgnoringDistance = [];

    for (var doc in docs) {
      if (doc.id == currentUser.uid) continue;
      if (interactedIds.contains(doc.id)) continue;

      final data = doc.data();

      // Ghost Mode Check
      if (data["isGhostMode"] == true) continue;

      if (interestedIn != "Everyone") {
        String targetGender = "";
        if (interestedIn == "Men" || interestedIn == "Man") {
          targetGender = "Man";
        } else if (interestedIn == "Women" || interestedIn == "Woman") {
          targetGender = "Woman";
        } else if (interestedIn == "Non-binary people" || interestedIn == "Non-binary") {
          targetGender = "Non-binary";
        } else {
          targetGender = interestedIn.toString();
        }
        if ((data["gender"] ?? "") != targetGender) continue;
      }

      final settings = data["settings"] as Map<String, dynamic>?;
      if (settings != null && settings["isLocationHidden"] == true) {
        continue;
      }

      int age = 0;
      if (data["age"] is num) {
        age = (data["age"] as num).toInt();
      } else if (data["age"] is String) {
        age = int.tryParse(data["age"]) ?? 0;
      }
      // Only filter by age if the user actually has an age set (age > 0)
      if (age > 0 && (age < minAge || age > maxAge)) continue;

      int height = 0;
      if (data["height"] is num) {
        height = (data["height"] as num).toInt();
      } else if (data["height"] is String) {
        final match = RegExp(r'\d+').firstMatch(data["height"]);
        if (match != null) {
          height = int.tryParse(match.group(0)!) ?? 0;
        }
      }
      if (minHeight > 140 && height > 0 && height < minHeight) continue;

      if (educationFilter != "Any" && data["education"] != educationFilter) continue;
      if (professionFilter != "Any" && data["profession"] != professionFilter) continue;

      if (interestFilter.isNotEmpty) {
        final interests = List<String>.from(data["interests"] ?? []);
        final hasInterest = interests.any((i) => i.toLowerCase().contains(interestFilter.toLowerCase()));
        if (!hasInterest) continue;
      }

      double? calculatedDistance;
      if (myLat != null && myLng != null) {
        final otherLat = (data["latitude"] as num?)?.toDouble();
        final otherLng = (data["longitude"] as num?)?.toDouble();
        if (otherLat != null && otherLng != null) {
          calculatedDistance = LocationService.calculateDistanceInMiles(myLat, myLng, otherLat, otherLng);
        }
      }

      final swipeItem = SwipeItem(
        content: calculatedDistance != null
            ? {...data, "distance_miles": calculatedDistance.toStringAsFixed(1)}
            : data,
        likeAction: () async {
          final canSwipe = await SwipeLimitService.canSwipe();
          if (!canSwipe) {
            if (mounted) {
              _showSwipeLimitDialog();
            }
            return;
          }

          setState(() => remainingSwipes--);
          _heartKey.currentState?.play();

          final otherUserId = doc.id;
          _swipeHistory.add({"id": otherUserId, "action": "liked"});

          // The server checks the daily limit and creates the match if the
          // like is mutual; we just wait to see whether a match appears.
          await FirebaseFirestore.instance
              .collection("swipes")
              .doc(currentUser.uid)
              .collection("liked")
              .doc(otherUserId)
              .set({"timestamp": FieldValue.serverTimestamp()});

          final matched =
              await MatchService().waitForMatch(currentUser.uid, otherUserId);
          if (matched && mounted) {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => MatchPopupScreen(
                  name: data["name"] ?? "User",
                  photoUrl: data["photoUrl"] ?? "",
                  otherUserId: otherUserId,
                ),
              ),
            );
          }
        },
        nopeAction: () async {
          final canSwipe = await SwipeLimitService.canSwipe();
          if (!canSwipe) {
            if (mounted) _showSwipeLimitDialog();
            return;
          }
          setState(() => remainingSwipes--);
          final otherUserId = doc.id;
          _swipeHistory.add({"id": otherUserId, "action": "passed"});
          FirebaseFirestore.instance
              .collection("swipes")
              .doc(currentUser.uid)
              .collection("passed")
              .doc(doc.id)
              .set({"timestamp": FieldValue.serverTimestamp()});
        },
        superlikeAction: () async {
          final otherUserId = doc.id;
          _swipeHistory.add({"id": otherUserId, "action": "superLiked"});
          if (mounted) {
            SuperLikeAnimation.show(
              context,
              name: data["name"] ?? "them",
              photoUrl: data["photoUrl"],
            );
          }

          await FirebaseFirestore.instance
              .collection("swipes")
              .doc(currentUser.uid)
              .collection("superLiked")
              .doc(otherUserId)
              .set({"timestamp": FieldValue.serverTimestamp()});

          final matched =
              await MatchService().waitForMatch(currentUser.uid, otherUserId);
          if (matched && mounted) {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => MatchPopupScreen(
                  name: data["name"] ?? "User",
                  photoUrl: data["photoUrl"] ?? "",
                  otherUserId: otherUserId,
                ),
              ),
            );
          }
        },
      );

      if (calculatedDistance != null && calculatedDistance > maxDistance) {
        itemsIgnoringDistance.add(swipeItem);
      } else {
        items.add(swipeItem);
      }
    } // end for

    if (items.isEmpty && itemsIgnoringDistance.isNotEmpty) {
      items = itemsIgnoringDistance;
      debugPrint("SwipeScreen: No users found within distance limit. Fell back to ${items.length} users further away.");
    }

    debugPrint("SwipeScreen: Found ${docs.length} total users, ${interactedIds.length} already interacted, ${items.length} eligible profiles");

    setState(() {
      swipeItems = items;
      matchEngine = MatchEngine(swipeItems: swipeItems);
    });

    } catch (e) {
      debugPrint("Error loading users: $e");
    } finally {
      if (mounted) {
        setState(() => isLoading = false);
      }
    }
  }

  Future<void> _rewindSwipe() async {
    if (_swipeHistory.isEmpty || matchEngine == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Nothing to rewind!")),
      );
      return;
    }
    
    final lastSwipe = _swipeHistory.removeLast();
    final otherUserId = lastSwipe["id"];
    final action = lastSwipe["action"];

    // Remove from Firestore
    await FirebaseFirestore.instance
        .collection("swipes")
        .doc(currentUser.uid)
        .collection(action)
        .doc(otherUserId)
        .delete();

    // Revert limit count
    setState(() => remainingSwipes++);

    // Tell match engine to rewind visually
    matchEngine!.rewindMatch();
  }

  void _showSwipeLimitDialog() {
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text("That's all for today"),
        content: const Text(
            "You've used your free swipes for today. Upgrade to Premium for unlimited swipes."),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text("Maybe later"),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(dialogContext);
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const PremiumPaywallScreen()),
              );
            },
            child: const Text("Get Premium"),
          ),
        ],
      ),
    );
  }

  Future<void> _openMyProfile() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const ProfileScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background(context),
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _buildHeader(),
            if (isLoading)
              Expanded(
                child: Center(
                  child: CircularProgressIndicator(color: AppColors.themePrimary(context)),
                ),
              )
            else ...[
              const StoriesStrip(),
              if (remainingSwipes < 10) _buildSwipeCounter(),
              Expanded(
                child: swipeItems.isEmpty ? _buildEmptyState() : _buildSwipeCards(),
              ),
            ],
          ],
        ),
      ),
    );
  }

  // ───────────────────────────── Header ─────────────────────────────
  Widget _buildHeader() {
    final photo = _myData?['photoUrl'] as String?;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 12, 6),
      child: Row(
        children: [
          Semantics(
            label: "My profile",
            button: true,
            child: GestureDetector(
              onTap: _openMyProfile,
              child: Container(
                width: 42,
                height: 42,
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.divider(context), width: 1.5),
                ),
                child: ClipOval(
                  child: (photo != null && photo.isNotEmpty)
                      ? CachedNetworkImage(
                          imageUrl: photo,
                          fit: BoxFit.cover,
                          errorWidget: (context, url, error) => _avatarFallback(),
                        )
                      : _avatarFallback(),
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text.rich(
              TextSpan(children: [
                TextSpan(
                  text: "✦ ",
                  style: AppType.serif(context, size: 20, color: AppColors.themePrimary(context)),
                ),
                TextSpan(
                  text: "sparkmate",
                  style: AppType.serif(context, size: 25, italic: true, weight: FontWeight.w500),
                ),
              ]),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          _roundIcon(
            Icons.search_rounded,
            "Search",
            () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const SearchScreen()),
            ),
          ),
          _roundIcon(
            Icons.map_outlined,
            "People nearby",
            () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const NearbyMapScreen()),
            ),
          ),
          _roundIcon(Icons.tune_rounded, "Filters", _openFilters),
        ],
      ),
    );
  }

  Widget _avatarFallback() => Container(
        color: AppColors.surfaceAlt(context),
        child: Icon(Icons.person_rounded, size: 22, color: AppColors.textTertiary(context)),
      );

  Widget _roundIcon(IconData icon, String tooltip, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsets.only(left: 6),
      child: Tooltip(
        message: tooltip,
        child: Material(
          color: AppColors.surface(context),
          shape: CircleBorder(side: BorderSide(color: AppColors.divider(context))),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: SizedBox(
              width: 40,
              height: 40,
              child: Icon(icon, size: 20, color: AppColors.textPrimary(context)),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSwipeCounter() {
    final low = remainingSwipes <= 3;
    final color = low ? AppColors.themePrimary(context) : AppColors.textSecondary(context);
    final text = remainingSwipes <= 0
        ? "No swipes left today · Upgrade for unlimited"
        : "$remainingSwipes swipes left today";
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: low ? AppColors.themePrimaryLight(context) : AppColors.surface(context),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: low ? Colors.transparent : AppColors.divider(context)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.bolt_rounded, size: 16, color: color),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                text,
                overflow: TextOverflow.ellipsis,
                style: AppType.sans(context, size: 13, weight: FontWeight.w600, color: color),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ─────────────────────────── Empty state ──────────────────────────
  Widget _buildEmptyState() {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 88,
              height: 88,
              decoration: BoxDecoration(
                color: AppColors.themePrimaryLight(context),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.favorite_border_rounded,
                  size: 40, color: AppColors.themePrimary(context)),
            ),
            const SizedBox(height: 20),
            Text(
              "You're all caught up",
              textAlign: TextAlign.center,
              style: AppType.serif(context, size: 30),
            ),
            const SizedBox(height: 8),
            Text(
              "New people join every day. Check back soon, or widen your filters to see more.",
              textAlign: TextAlign.center,
              style: AppType.sans(context,
                  size: 14, color: AppColors.textSecondary(context), height: 1.5),
            ),
            const SizedBox(height: 24),
            ElevatedButton(onPressed: loadUsers, child: const Text("Refresh")),
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: _openFilters,
              icon: const Icon(Icons.tune_rounded, size: 18),
              label: const Text("Widen your filters"),
            ),
          ],
        ),
      ),
    );
  }

  // ─────────────────────────── Card stack ───────────────────────────
  Widget _buildSwipeCards() {
    return Column(
      children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
            child: LikeHeartAnimation(
              key: _heartKey,
              child: SwipeCards(
                matchEngine: matchEngine!,
                onStackFinished: () {
                  setState(() {
                    swipeItems = [];
                    matchEngine = null;
                  });
                },
                itemBuilder: (context, index) {
                  final user = swipeItems[index].content;
                  final userId = user['uid'] ?? user['id'] ?? "";
                  return _buildCard(user, userId);
                },
              ),
            ),
          ),
        ),
        _buildActionButtons(),
        const SizedBox(height: 14),
      ],
    );
  }

  List<String> _interestsOf(Map<String, dynamic>? data) =>
      (data?['interests'] as List?)?.map((e) => e.toString()).toList() ?? const [];

  List<String> _sharedInterests(Map<String, dynamic> user) {
    final mine = _interestsOf(_myData).map((e) => e.toLowerCase()).toSet();
    if (mine.isEmpty) return const [];
    return _interestsOf(user).where((i) => mine.contains(i.toLowerCase())).toList();
  }

  Widget _buildCard(Map<String, dynamic> user, String userId) {
    final name = (user["name"] ?? "User").toString();
    final age = user["age"]?.toString() ?? "";
    final photo = user["photoUrl"] as String?;
    final job = (user["profession"] ?? user["occupation"] ?? "").toString();
    final distance = user["distance_miles"] as String?;
    final bio = (user["bio"] ?? "").toString().trim();
    final verified = user["verificationStatus"] == "verified";
    final shared = _sharedInterests(user);

    int? score;
    if (_myData != null) {
      try {
        score = CompatibilityCalculator.calculateScore(_myData!, user);
      } catch (_) {
        score = null;
      }
    }

    final subtitle = [
      if (job.isNotEmpty) job,
      if (shared.isNotEmpty) "You both like ${shared.take(2).join(" & ")}",
    ].join("  ·  ");

    return GestureDetector(
      onTap: () {
        _trackProfileView(userId);
        _showProfileDetails(user);
      },
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: AppColors.surface(context),
          borderRadius: BorderRadius.circular(28),
          border: Border.all(color: AppColors.divider(context)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.06),
              blurRadius: 24,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(22),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    (photo != null && photo.isNotEmpty)
                        ? CachedNetworkImage(
                            imageUrl: photo,
                            fit: BoxFit.cover,
                            placeholder: (context, url) =>
                                Container(color: AppColors.surfaceAlt(context)),
                            errorWidget: (context, url, error) => _buildNoPhoto(user),
                          )
                        : _buildNoPhoto(user),
                    if (score != null)
                      Positioned(top: 12, left: 12, child: _pill("$score% match", filled: true)),
                    if (distance != null)
                      Positioned(top: 12, right: 12, child: _pill("$distance mi away")),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 14, 10, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppType.serif(context, size: 34, height: 1.05),
                        ),
                      ),
                      if (age.isNotEmpty) ...[
                        const SizedBox(width: 8),
                        Text(
                          age,
                          style: AppType.serif(context,
                              size: 26,
                              italic: true,
                              color: AppColors.textSecondary(context),
                              height: 1.05),
                        ),
                      ],
                      if (verified) ...[
                        const SizedBox(width: 6),
                        Icon(Icons.verified_rounded,
                            size: 22, color: AppColors.themePrimary(context)),
                      ],
                    ],
                  ),
                  if (subtitle.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.sans(context,
                          size: 13, color: AppColors.textSecondary(context)),
                    ),
                  ],
                  if (bio.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      "“$bio”",
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.serif(context, size: 17, italic: true, height: 1.3),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _pill(String text, {bool filled = false}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: filled
            ? AppColors.themePrimary(context)
            : Colors.black.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        text,
        style: AppType.sans(context, size: 12, weight: FontWeight.w600, color: Colors.white),
      ),
    );
  }

  Widget _buildNoPhoto(Map<String, dynamic> user) {
    final name = (user["name"] ?? "").toString();
    return Container(
      color: AppColors.surfaceAlt(context),
      alignment: Alignment.center,
      child: Text(
        name.isNotEmpty ? name.characters.first.toUpperCase() : "?",
        style: AppType.serif(context,
            size: 96, italic: true, color: AppColors.textTertiary(context)),
      ),
    );
  }

  // ─────────────────────────── Action dock ──────────────────────────
  Widget _buildActionButtons() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          _circleAction(
            icon: Icons.replay_rounded,
            tooltip: "Rewind",
            size: 48,
            color: AppColors.gold,
            onTap: _rewindSwipe,
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 10,
            child: _pillAction(
              icon: Icons.close_rounded,
              label: "Pass",
              bg: AppColors.surface(context),
              fg: AppColors.textPrimary(context),
              border: AppColors.divider(context),
              onTap: () => matchEngine?.currentItem?.nope(),
            ),
          ),
          const SizedBox(width: 8),
          _circleAction(
            icon: Icons.star_rounded,
            tooltip: "Super like",
            size: 52,
            color: AppColors.secondary,
            onTap: () => matchEngine?.currentItem?.superLike(),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 14,
            child: _pillAction(
              icon: Icons.favorite_rounded,
              label: "Like",
              bg: AppColors.cta(context),
              fg: AppColors.onCta(context),
              iconColor: AppColors.themePrimary(context),
              onTap: () => matchEngine?.currentItem?.like(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _pillAction({
    required IconData icon,
    required String label,
    required Color bg,
    required Color fg,
    Color? border,
    Color? iconColor,
    required VoidCallback onTap,
  }) {
    return Material(
      color: bg,
      shape: StadiumBorder(
        side: border != null ? BorderSide(color: border) : BorderSide.none,
      ),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: SizedBox(
          height: 54,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 22, color: iconColor ?? fg),
              const SizedBox(width: 8),
              Text(label,
                  style: AppType.sans(context, size: 15, weight: FontWeight.w600, color: fg)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _circleAction({
    required IconData icon,
    required String tooltip,
    required double size,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: AppColors.surface(context),
        shape: CircleBorder(side: BorderSide(color: AppColors.divider(context))),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: size,
            height: size,
            child: Icon(icon, color: color, size: size * 0.46),
          ),
        ),
      ),
    );
  }

  void _trackProfileView(String viewedUserId) async {
    if (viewedUserId.isEmpty) return;
    await FirebaseFirestore.instance
        .collection("views")
        .doc(viewedUserId)
        .collection("viewers")
        .doc(currentUser.uid)
        .set({
      "timestamp": FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  void _showProfileDetails(Map<String, dynamic> user) {
    final interests = _interestsOf(user);
    final job = (user['profession'] ?? user['occupation'])?.toString() ?? "";
    final age = user['age']?.toString() ?? "";
    final secondary = AppColors.textSecondary(context);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return DraggableScrollableSheet(
          initialChildSize: 0.6,
          minChildSize: 0.4,
          maxChildSize: 0.9,
          builder: (_, controller) {
            return Container(
              decoration: BoxDecoration(
                color: AppColors.background(context),
                borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
              ),
              child: ListView(
                controller: controller,
                padding: const EdgeInsets.fromLTRB(24, 12, 24, 32),
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      margin: const EdgeInsets.only(bottom: 20),
                      decoration: BoxDecoration(
                        color: AppColors.divider(context),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ),
                  Text.rich(TextSpan(children: [
                    TextSpan(
                      text: "${user['name'] ?? 'User'}",
                      style: AppType.serif(context, size: 38),
                    ),
                    if (age.isNotEmpty)
                      TextSpan(
                        text: "  $age",
                        style: AppType.serif(context, size: 28, italic: true, color: secondary),
                      ),
                  ])),
                  if (job.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Icon(Icons.work_outline_rounded, size: 16, color: secondary),
                        const SizedBox(width: 6),
                        Flexible(child: Text(job, style: AppType.sans(context, color: secondary))),
                      ],
                    ),
                  ],
                  const SizedBox(height: 24),
                  _sheetCard(
                    "About me",
                    Text(
                      (user['bio'] ?? "").toString().trim().isNotEmpty
                          ? user['bio'].toString()
                          : "No bio yet.",
                      style: AppType.serif(context, size: 20, height: 1.35),
                    ),
                  ),
                  if (interests.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    _sheetCard(
                      "Interests",
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: interests.map((i) => Chip(label: Text(i))).toList(),
                      ),
                    ),
                  ],
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _sheetCard(String label, Widget child) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.surface(context),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.divider(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label.toUpperCase(), style: AppType.eyebrow(context)),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }
}
