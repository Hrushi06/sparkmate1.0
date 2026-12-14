import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:sparkmate/services/backend.dart';
import 'package:sparkmate/services/match_service.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:sparkmate/screens/match_popup_screen.dart';
import 'package:sparkmate/theme/app_colors.dart';

import 'package:sparkmate/services/swipe_limit_service.dart';
import 'package:sparkmate/services/rewind_service.dart';
import 'package:sparkmate/services/location_service.dart';
import 'package:sparkmate/services/pulse_service.dart';
import 'package:sparkmate/screens/filter_screen.dart';
import 'package:sparkmate/screens/super_like_animation.dart';
import 'package:sparkmate/widgets/swipe_deck.dart';
import 'package:sparkmate/screens/premium_paywall_screen.dart';
import 'package:sparkmate/utils/compatibility_calculator.dart';
import 'package:sparkmate/theme/app_type.dart';
import 'package:sparkmate/data/profile_options.dart';
import 'package:sparkmate/screens/profile_detail_screen.dart';
import 'package:sparkmate/screens/auth_gate.dart';
import 'package:sparkmate/screens/profile_edit_screen.dart';
import 'package:sparkmate/utils/profile_completion.dart';
import 'dart:math' as math;


class SwipeScreen extends StatefulWidget {
  const SwipeScreen({super.key});

  @override
  State<SwipeScreen> createState() => _SwipeScreenState();
}

/// One profile in the deck.
class _Candidate {
  _Candidate(this.id, this.data);
  final String id;
  final Map<String, dynamic> data;
}

class _SwipeScreenState extends State<SwipeScreen> {
  final currentUser = FirebaseAuth.instance.currentUser!;
  List<_Candidate> _profiles = [];
  final _deck = SwipeDeckController();
  bool isLoading = true;
  int remainingSwipes = SwipeLimitService.freeSwipeLimit;
  int remainingSuperLikes = SwipeLimitService.freeSuperLikeLimit;
  // Most recent swipes, newest last, capped at RewindService.dailyLimit.
  final List<({_Candidate candidate, String action})> _swipeHistory = [];
  bool _isPremium = false;
  int _rewindsLeft = RewindService.dailyLimit;
  bool _rewinding = false;
  Map<String, dynamic>? _myData;
  // Which photo each card is showing, so the profile opens on the same one.
  final Map<String, int> _photoIndex = {};
  bool _profileOpen = false;

  // "Complete your profile" nudge: shown every 5–7 swipes while the
  // profile is under 100%, for free and premium users alike.
  final _rng = math.Random();
  int _swipesSinceNudge = 0;
  late int _nextNudgeAt = _rollNudge();
  bool _nudgeShowing = false;
  int _rollNudge() => 5 + _rng.nextInt(3); // 5, 6 or 7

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
      remainingSuperLikes = await SwipeLimitService.getRemainingSuperLikes();
      _isPremium = await SwipeLimitService.isPremiumUser();
      _rewindsLeft = await RewindService.remaining();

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
      final minHeight = ((filters?["minHeight"] as num?) ?? ProfileOptions.minHeightCm).toInt();
      final maxHeight = ((filters?["maxHeight"] as num?) ?? ProfileOptions.maxHeightCm).toInt();
      final maxDistance = ProfileOptions.maxDistanceKm(filters);
      final anywhere = maxDistance >= ProfileOptions.anywhereKm;
      final verifiedOnly = filters?["verifiedOnly"] == true;
      final expandSearch = filters?["expandSearch"] != false;
      Set<String> pref(String key) =>
          ((filters?[key] as List?) ?? const []).map((e) => e.toString()).toSet();
      final goals = pref("goals");
      final religions = pref("religions");
      final languages = pref("languages");
      final smokingPrefs = pref("smokingPrefs");
      final drinkingPrefs = pref("drinkingPrefs");
      final workoutPrefs = pref("workoutPrefs");
      final dietPrefs = pref("dietPrefs");
      final familyPrefs = pref("familyPrefs");
      final educationPrefs = pref("educationPrefs");

      final myLat = (myData?["latitude"] as num?)?.toDouble();
      final myLng = (myData?["longitude"] as num?)?.toDouble();

    // The server picks who can appear (not seen, not blocked, not banned,
    // right gender and age) and orders them, boosted and nearest first.
    final deck = await Backend.call('getDeck');
    final ids = ((deck['candidates'] as List?) ?? const [])
        .map((c) => (c as Map)['uid'] as String)
        .toList();
    final docs = await Future.wait(ids.map((id) =>
        FirebaseFirestore.instance.collection("users").doc(id).get()));
    final interactedIds = <String>{};

    List<_Candidate> items = [];
    List<_Candidate> itemsIgnoringDistance = [];

    for (var doc in docs) {
      if (doc.id == currentUser.uid) continue;
      if (interactedIds.contains(doc.id)) continue;

      final data = doc.data();
      if (data == null) continue;

      // Ghost Mode Check
      if (data["isGhostMode"] == true) continue;
      // Banned accounts and people who haven't finished signing up.
      if (data["isBanned"] == true || data["underReview"] == true) continue;
      if (!AuthGate.hasProfile(data)) continue;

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

      // Soft preferences: people who miss one of these can still be shown
      // when the deck would otherwise be empty (if "expand" is on).
      bool matchesPrefs() {
        final height = ProfileOptions.heightCm(data["height"]);
        if (height > 0 &&
            ((minHeight > ProfileOptions.minHeightCm && height < minHeight) ||
                (maxHeight < ProfileOptions.maxHeightCm && height > maxHeight))) {
          return false;
        }
        if (verifiedOnly && data["verificationStatus"] != "verified") return false;
        bool ok(Set<String> wanted, String value) => wanted.isEmpty || wanted.contains(value);
        if (!ok(goals, ProfileOptions.str(data, "lookingFor"))) return false;
        if (!ok(religions, ProfileOptions.str(data, "religion"))) return false;
        if (!ok(smokingPrefs, ProfileOptions.smokingValue(data))) return false;
        if (!ok(drinkingPrefs, ProfileOptions.drinkingValue(data))) return false;
        if (!ok(workoutPrefs, ProfileOptions.workoutValue(data))) return false;
        if (!ok(dietPrefs, ProfileOptions.str(data, "diet"))) return false;
        if (!ok(familyPrefs, ProfileOptions.str(data, "familyPlans"))) return false;
        if (!ok(educationPrefs, ProfileOptions.str(data, "educationLevel"))) return false;
        if (languages.isNotEmpty &&
            !ProfileOptions.spokenLanguages(data).any(languages.contains)) {
          return false;
        }
        return true;
      }

      final prefsOk = matchesPrefs();
      if (!prefsOk && !expandSearch) continue;

      double? calculatedDistance;
      if (myLat != null && myLng != null) {
        final otherLat = (data["latitude"] as num?)?.toDouble();
        final otherLng = (data["longitude"] as num?)?.toDouble();
        if (otherLat != null && otherLng != null) {
          calculatedDistance = LocationService.calculateDistanceInKm(myLat, myLng, otherLat, otherLng);
        }
      }

      final swipeItem = _Candidate(
        doc.id,
        {
          ...data,
          "uid": doc.id,
          if (calculatedDistance != null)
            "distance_km": calculatedDistance.toStringAsFixed(calculatedDistance < 10 ? 1 : 0),
        },
      );

      final tooFar = !anywhere && calculatedDistance != null && calculatedDistance > maxDistance;
      if (tooFar && !expandSearch) continue;
      if (tooFar || !prefsOk) {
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

    if (!mounted) return;
    // Keep the swipe history: a rewind after a refresh puts the card back
    // on top of the new deck.
    setState(() => _profiles = items);

    } catch (e) {
      debugPrint("Error loading users: $e");
    } finally {
      if (mounted) {
        setState(() => isLoading = false);
      }
    }
  }

  // ─────────────────────────── Swipe handling ───────────────────────────

  /// Checked before a card is allowed to leave; returning false springs it back.
  bool _canSwipe(_Candidate c, SwipeDirection dir) {
    if (dir == SwipeDirection.up) {
      if (remainingSuperLikes <= 0) {
        _showSuperLikeLimitDialog();
        return false;
      }
      return true;
    }
    if (remainingSwipes <= 0) {
      _showSwipeLimitDialog();
      return false;
    }
    return true;
  }

  void _onSwiped(_Candidate c, SwipeDirection dir) {
    _countSwipeForNudge();
    switch (dir) {
      case SwipeDirection.right:
        _like(c, "liked");
        break;
      case SwipeDirection.up:
        _like(c, "superLiked");
        break;
      case SwipeDirection.left:
        _pass(c);
        break;
    }
  }

  void _countSwipeForNudge() {
    if (ProfileCompletion.percent(_myData) >= 100) return;
    _swipesSinceNudge++;
    if (_swipesSinceNudge < _nextNudgeAt) return;
    // Let the card finish flying (and any match / super like screen open)
    // before deciding.
    Future.delayed(const Duration(milliseconds: 450), () {
      if (!mounted || _nudgeShowing || _profileOpen) return;
      // Something else is on top (match popup, paywall…): try on the next swipe.
      if (ModalRoute.of(context)?.isCurrent != true) return;
      _swipesSinceNudge = 0;
      _nextNudgeAt = _rollNudge();
      _showCompleteProfileNudge();
    });
  }

  Future<void> _showCompleteProfileNudge() async {
    _nudgeShowing = true;
    final percent = ProfileCompletion.percent(_myData);
    final go = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => _CompleteProfileSheet(percent: percent),
    );
    _nudgeShowing = false;
    if (go != true || !mounted) return;
    await Navigator.push(context, MaterialPageRoute(builder: (_) => const ProfileEditScreen()));
    if (!mounted) return;
    // Pick up the new completion so the nudge stops once it's 100%.
    try {
      final doc = await FirebaseFirestore.instance.collection("users").doc(currentUser.uid).get();
      _myData = doc.data();
    } catch (_) {}
  }

  void _pass(_Candidate c) {
    setState(() => remainingSwipes--);
    _remember(c, "passed");
    FirebaseFirestore.instance
        .collection("swipes")
        .doc(currentUser.uid)
        .collection("passed")
        .doc(c.id)
        .set({"timestamp": FieldValue.serverTimestamp()})
        .catchError((e) => debugPrint("Pass failed: $e"));
  }

  Future<void> _like(_Candidate c, String kind) async {
    final superLike = kind == "superLiked";
    setState(() => superLike ? remainingSuperLikes-- : remainingSwipes--);
    _remember(c, kind);
    if (superLike) {
      SuperLikeAnimation.show(
        context,
        name: c.data["name"] ?? "them",
        photoUrl: c.data["photoUrl"],
      );
    }
    try {
      // The server checks the daily limit and creates the match if the
      // like is mutual; we just wait to see whether a match appears.
      await FirebaseFirestore.instance
          .collection("swipes")
          .doc(currentUser.uid)
          .collection(kind)
          .doc(c.id)
          .set({"timestamp": FieldValue.serverTimestamp()});

      final matched = await MatchService().waitForMatch(currentUser.uid, c.id);
      if (matched && mounted) {
        HapticFeedback.heavyImpact();
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => MatchPopupScreen(
              name: c.data["name"] ?? "User",
              photoUrl: c.data["photoUrl"] ?? "",
              otherUserId: c.id,
            ),
          ),
        );
      }
    } catch (e) {
      debugPrint("Like failed: $e");
    }
  }

  void _remember(_Candidate c, String action) {
    _swipeHistory.add((candidate: c, action: action));
    if (_swipeHistory.length > RewindService.dailyLimit) _swipeHistory.removeAt(0);
  }

  /// The most recent swipe stored in Firestore (liked, super liked or
  /// passed), with that person's profile, or null if there is none.
  Future<({_Candidate candidate, String action})?> _lastSwipeFromServer() async {
    try {
      final swipes = FirebaseFirestore.instance.collection("swipes").doc(currentUser.uid);
      const kinds = ["liked", "superLiked", "passed"];
      final snaps = await Future.wait(kinds.map((k) => swipes
          .collection(k)
          .orderBy("timestamp", descending: true)
          .limit(1)
          .get()));
      String? bestKind;
      QueryDocumentSnapshot<Map<String, dynamic>>? best;
      for (var k = 0; k < kinds.length; k++) {
        if (snaps[k].docs.isEmpty) continue;
        final doc = snaps[k].docs.first;
        final t = (doc.data()["timestamp"] as Timestamp?)?.toDate();
        final bestT = (best?.data()["timestamp"] as Timestamp?)?.toDate();
        if (best == null || (t != null && (bestT == null || t.isAfter(bestT)))) {
          best = doc;
          bestKind = kinds[k];
        }
      }
      if (best == null || bestKind == null) return null;
      final userDoc =
          await FirebaseFirestore.instance.collection("users").doc(best.id).get();
      final data = userDoc.data();
      if (data == null || data["isBanned"] == true) return null;

      final myLat = (_myData?["latitude"] as num?)?.toDouble();
      final myLng = (_myData?["longitude"] as num?)?.toDouble();
      final lat = (data["latitude"] as num?)?.toDouble();
      final lng = (data["longitude"] as num?)?.toDouble();
      double? km;
      if (myLat != null && myLng != null && lat != null && lng != null) {
        km = LocationService.calculateDistanceInKm(myLat, myLng, lat, lng);
      }
      return (
        candidate: _Candidate(best.id, {
          ...data,
          "uid": best.id,
          if (km != null) "distance_km": km.toStringAsFixed(km < 10 ? 1 : 0),
        }),
        action: bestKind,
      );
    } catch (e) {
      debugPrint("Couldn't load last swipe for rewind: $e");
      return null;
    }
  }

  /// Premium only: brings back the last swiped profile, up to
  /// [RewindService.dailyLimit] a day.
  Future<void> _rewindSwipe() async {
    if (_rewinding) return;
    if (!_isPremium) {
      // Re-check in case they just bought it.
      try {
        _isPremium = await SwipeLimitService.isPremiumUser();
      } catch (e) {
        debugPrint("Rewind premium check failed: $e");
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text("Couldn't check your plan. Check your connection and try again."),
        ));
        return;
      }
      if (!mounted) return;
      if (!_isPremium) {
        _showRewindPaywall();
        return;
      }
      setState(() {});
    }
    final messenger = ScaffoldMessenger.of(context);
    if (_rewindsLeft <= 0) {
      messenger.showSnackBar(const SnackBar(
        content: Text("You've used all ${RewindService.dailyLimit} rewinds for today. They reset tomorrow."),
      ));
      return;
    }
    _rewinding = true;
    try {
      if (_swipeHistory.isEmpty) {
        // The in-memory list is lost on a refresh, a filter change or an
        // app restart; fall back to the newest swipe saved on the server.
        final restored = await _lastSwipeFromServer();
        if (!mounted) return;
        if (restored == null) {
          messenger.showSnackBar(const SnackBar(content: Text("Nothing to rewind")));
          return;
        }
        _swipeHistory.add(restored);
      }
      final last = _swipeHistory.last;
      final c = last.candidate;
      if (last.action != "passed") {
        // A like that already became a match can't be taken back here;
        // that would leave the match and chat behind.
        var matched = false;
        try {
          final doc = await FirebaseFirestore.instance
              .collection("matches")
              .doc(currentUser.uid)
              .collection("users")
              .doc(c.id)
              .get();
          matched = doc.exists;
        } catch (e) {
          debugPrint("Rewind match check failed: $e");
        }
        if (!mounted) return;
        if (matched) {
          _swipeHistory.removeLast();
          messenger.showSnackBar(const SnackBar(
            content: Text("You've already matched with them. To undo it, unmatch from the chat."),
          ));
          return;
        }
      }

      _swipeHistory.removeLast();
      final left = await RewindService.use();
      if (!mounted) return;
      final i = _deck.index;
      if (_profiles.isNotEmpty && _deck.canRewind && i > 0 &&
          i <= _profiles.length && identical(_profiles[i - 1], c)) {
        // Fly the card back onto the deck.
        setState(() => _rewindsLeft = left);
        _deck.rewind();
      } else {
        // Deck ran out (or was rebuilt): put the card back on top of
        // whatever is still waiting.
        final waiting = _profiles.isEmpty
            ? const <_Candidate>[]
            : _profiles.sublist(_deck.index.clamp(0, _profiles.length));
        setState(() {
          _rewindsLeft = left;
          _profiles = [c, ...waiting];
        });
      }
      // The server keeps today's count, so the swipe isn't refunded.
      await FirebaseFirestore.instance
          .collection("swipes")
          .doc(currentUser.uid)
          .collection(last.action)
          .doc(c.id)
          .delete()
          .catchError((e) => debugPrint("Rewind failed: $e"));
    } finally {
      _rewinding = false;
    }
  }

  void _showRewindPaywall() {
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text("Rewind is a Premium feature"),
        content: const Text(
            "Swiped too fast? Premium lets you bring back the last ${RewindService.dailyLimit} profiles you swiped, every day."),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text("Maybe later"),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(dialogContext);
              await Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const PremiumPaywallScreen()),
              );
              final premium = await SwipeLimitService.isPremiumUser();
              if (mounted && premium != _isPremium) setState(() => _isPremium = premium);
            },
            child: const Text("Get Premium"),
          ),
        ],
      ),
    );
  }

  Future<void> _showSuperLikeLimitDialog() async {
    final premium = await SwipeLimitService.isPremiumUser();
    if (!mounted) return;
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text("Out of Super Likes"),
        content: Text(premium
            ? "You've used all ${SwipeLimitService.premiumSuperLikeLimit} Super Likes for today. They reset tomorrow."
            : "You get ${SwipeLimitService.freeSuperLikeLimit} Super Like a day. Premium gives you ${SwipeLimitService.premiumSuperLikeLimit}."),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(premium ? "OK" : "Maybe later"),
          ),
          if (!premium)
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

  Future<void> _showSwipeLimitDialog() async {
    final premium = await SwipeLimitService.isPremiumUser();
    if (!mounted) return;
    if (premium) {
      showDialog(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text("That's all for today"),
          content: const Text(
              "You've used all ${SwipeLimitService.premiumSwipeLimit} swipes for today. They reset tomorrow."),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text("OK"),
            ),
          ],
        ),
      );
      return;
    }
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text("That's all for today"),
        content: const Text(
            "You've used your ${SwipeLimitService.freeSwipeLimit} free swipes for today. "
            "Premium gives you ${SwipeLimitService.premiumSwipeLimit} swipes a day."),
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
              if (remainingSwipes < 10) _buildSwipeCounter(),
              Expanded(
                child: _profiles.isEmpty ? _buildEmptyState() : _buildSwipeCards(),
              ),
            ],
          ],
        ),
      ),
    );
  }

  // ───────────────────────────── Header ─────────────────────────────
  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 12, 6),
      child: Row(
        children: [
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
          _rewindIcon(),
          _roundIcon(Icons.tune_rounded, "Filters", _openFilters),
        ],
      ),
    );
  }

  Widget _rewindIcon() {
    final icon = _roundIcon(Icons.replay_rounded, "Rewind", _rewindSwipe);
    if (!_isPremium) {
      // Small crown so free users know it's a Premium perk.
      return Badge(
        backgroundColor: AppColors.textPrimary(context),
        offset: const Offset(-2, 2),
        label: Icon(Icons.workspace_premium_rounded, size: 10, color: AppColors.background(context)),
        child: icon,
      );
    }
    return Badge(
      isLabelVisible: !isLoading,
      backgroundColor: AppColors.textPrimary(context),
      textColor: AppColors.background(context),
      offset: const Offset(-2, 2),
      label: Text("$_rewindsLeft"),
      child: icon,
    );
  }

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
        ? "No swipes left today · They reset tomorrow"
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
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
            child: SwipeDeck<_Candidate>(
              items: _profiles,
              controller: _deck,
              canSwipe: _canSwipe,
              onSwiped: _onSwiped,
              onSwipeUp: (c) => _openProfile(c),
              onEmpty: () {
                if (mounted) setState(() => _profiles = []);
              },
              cardBuilder: (context, c, isTop) => _ProfileCard(
                key: ValueKey(c.id),
                user: c.data,
                isTop: isTop,
                score: _scoreFor(c.data),
                sharedInterests: _sharedInterests(c.data),
                onPhotoChanged: (i) => _photoIndex[c.id] = i,
                onOpenDetails: () => _openProfile(c),
              ),
            ),
          ),
        ),
        _buildActionButtons(),
        const SizedBox(height: 14),
      ],
    );
  }

  int? _scoreFor(Map<String, dynamic> user) {
    if (_myData == null) return null;
    try {
      return CompatibilityCalculator.calculateScore(_myData!, user);
    } catch (_) {
      return null;
    }
  }

  List<String> _interestsOf(Map<String, dynamic>? data) =>
      (data?['interests'] as List?)?.map((e) => e.toString()).toList() ?? const [];

  List<String> _sharedInterests(Map<String, dynamic> user) {
    final mine = _interestsOf(_myData).map((e) => e.toLowerCase()).toSet();
    if (mine.isEmpty) return const [];
    return _interestsOf(user).where((i) => mine.contains(i.toLowerCase())).toList();
  }

  // ─────────────────────────── Action dock ──────────────────────────
  Widget _buildActionButtons() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          Expanded(
            flex: 10,
            child: _pillAction(
              icon: Icons.close_rounded,
              label: "Pass",
              bg: AppColors.surface(context),
              fg: AppColors.textPrimary(context),
              border: AppColors.divider(context),
              onTap: () => _deck.swipe(SwipeDirection.left),
            ),
          ),
          const SizedBox(width: 8),
          _circleAction(
            icon: Icons.star_rounded,
            tooltip: "Super like",
            size: 52,
            color: AppColors.textPrimary(context),
            badge: remainingSuperLikes > 0 ? "$remainingSuperLikes" : null,
            onTap: () => _deck.swipe(SwipeDirection.up),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 14,
            child: _pillAction(
              icon: Icons.favorite_rounded,
              label: "Like",
              bg: AppColors.cta(context),
              fg: AppColors.onCta(context),
              onTap: () => _deck.swipe(SwipeDirection.right),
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
    required VoidCallback onTap,
  }) {
    return _PressScale(
      onTap: onTap,
      child: Container(
        height: 54,
        decoration: ShapeDecoration(
          color: bg,
          shape: StadiumBorder(
            side: border != null ? BorderSide(color: border) : BorderSide.none,
          ),
          shadows: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.08),
              blurRadius: 14,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 22, color: fg),
            const SizedBox(width: 8),
            Text(label,
                style: AppType.sans(context, size: 15, weight: FontWeight.w600, color: fg)),
          ],
        ),
      ),
    );
  }

  Widget _circleAction({
    required IconData icon,
    required String tooltip,
    required double size,
    required Color color,
    String? badge,
    required VoidCallback onTap,
  }) {
    final button = Container(
      width: size,
      height: size,
      decoration: ShapeDecoration(
        color: AppColors.surface(context),
        shape: CircleBorder(side: BorderSide(color: AppColors.divider(context))),
        shadows: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Icon(icon, color: color, size: size * 0.46),
    );
    return Tooltip(
      message: tooltip,
      child: _PressScale(
        onTap: onTap,
        child: badge == null
            ? button
            : Badge(
                label: Text(badge),
                backgroundColor: AppColors.cta(context),
                textColor: AppColors.onCta(context),
                offset: const Offset(-2, 2),
                child: button,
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

  /// Opens the full profile with a slide-up transition. Pass / Like / Super
  /// like there act on the card, exactly like the buttons under the deck.
  Future<void> _openProfile(_Candidate c) async {
    if (_profileOpen) return;
    _profileOpen = true;
    _trackProfileView(c.id);
    final result = await Navigator.push<String>(
      context,
      ProfileDetailScreen.route(ProfileDetailScreen(
        user: c.data,
        allowSuperLike: true,
        initialPhoto: _photoIndex[c.id] ?? 0,
        score: _scoreFor(c.data),
        sharedInterests: _sharedInterests(c.data),
      )),
    );
    _profileOpen = false;
    if (!mounted || result == null) return;
    // Let the page finish closing before the card flies.
    await Future.delayed(const Duration(milliseconds: 180));
    switch (result) {
      case "like":
        _deck.swipe(SwipeDirection.right);
      case "nope":
        _deck.swipe(SwipeDirection.left);
      case "superlike":
        _deck.swipe(SwipeDirection.up);
    }
  }
}

// ───────────────────────────── Profile card ─────────────────────────────

/// Full-bleed photo card. Tap the left or right edge to flip through photos,
/// tap the middle (or the info button) to open the full profile.
class _ProfileCard extends StatefulWidget {
  const _ProfileCard({
    super.key,
    required this.user,
    required this.isTop,
    required this.score,
    required this.sharedInterests,
    required this.onOpenDetails,
    required this.onPhotoChanged,
  });

  final Map<String, dynamic> user;
  final bool isTop;
  final int? score;
  final List<String> sharedInterests;
  final VoidCallback onOpenDetails;
  final ValueChanged<int> onPhotoChanged;

  @override
  State<_ProfileCard> createState() => _ProfileCardState();
}

class _ProfileCardState extends State<_ProfileCard> {
  int _photo = 0;
  bool _precached = false;

  List<String> get _photos {
    final list = (widget.user['photos'] as List?)
            ?.map((e) => e.toString())
            .where((e) => e.isNotEmpty)
            .toList() ??
        <String>[];
    final main = widget.user['photoUrl'] as String?;
    if (list.isEmpty && main != null && main.isNotEmpty) list.add(main);
    return list;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _precache();
  }

  @override
  void didUpdateWidget(covariant _ProfileCard old) {
    super.didUpdateWidget(old);
    _precache();
  }

  /// Load the rest of the photos once this card reaches the top.
  void _precache() {
    if (!widget.isTop || _precached) return;
    _precached = true;
    for (final url in _photos.skip(1)) {
      precacheImage(CachedNetworkImageProvider(url), context).catchError((_) {});
    }
  }

  void _onTapUp(TapUpDetails d, double width) {
    final photos = _photos;
    final x = d.localPosition.dx;
    if (photos.length > 1 && x < width * 0.3) {
      if (_photo > 0) {
        HapticFeedback.selectionClick();
        setState(() => _photo--);
        widget.onPhotoChanged(_photo);
      }
    } else if (photos.length > 1 && x > width * 0.7) {
      if (_photo < photos.length - 1) {
        HapticFeedback.selectionClick();
        setState(() => _photo++);
        widget.onPhotoChanged(_photo);
      }
    } else {
      widget.onOpenDetails();
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = widget.user;
    final photos = _photos;
    final name = (user["name"] ?? "User").toString();
    final age = user["age"]?.toString() ?? "";
    final job = (user["profession"] ?? user["occupation"] ?? "").toString();
    final distance = user["distance_km"] as String?;
    final bio = (user["bio"] ?? "").toString().trim();
    final verified = user["verificationStatus"] == "verified";
    final shared = widget.sharedInterests;
    final goal = ProfileOptions.str(user, "lookingFor");
    final goalEmoji = ProfileOptions.emojiFor(ProfileOptions.goals, goal);
    final index = _photo.clamp(0, photos.isEmpty ? 0 : photos.length - 1);

    final details = [
      if (job.isNotEmpty) job,
      if (distance != null) "$distance km away",
    ].join("  ·  ");

    return LayoutBuilder(builder: (context, box) {
      return GestureDetector(
        onTapUp: (d) => _onTapUp(d, box.maxWidth),
        child: Container(
          decoration: BoxDecoration(
            color: AppColors.surfaceAlt(context),
            borderRadius: BorderRadius.circular(28),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: widget.isTop ? 0.16 : 0.06),
                blurRadius: 30,
                offset: const Offset(0, 14),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (photos.isNotEmpty)
                HeroMode(
                  enabled: widget.isTop,
                  child: Hero(
                    tag: ProfileDetailScreen.heroTag(user),
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 160),
                      child: CachedNetworkImage(
                        key: ValueKey(photos[index]),
                        imageUrl: photos[index],
                        fit: BoxFit.cover,
                        width: double.infinity,
                        height: double.infinity,
                        fadeInDuration: const Duration(milliseconds: 120),
                        placeholder: (context, url) =>
                            Container(color: AppColors.surfaceAlt(context)),
                        errorWidget: (context, url, error) => _noPhoto(name),
                      ),
                    ),
                  ),
                )
              else
                _noPhoto(name),

              // Bottom scrim for legible text.
              const Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: [0.0, 0.18, 0.5, 1.0],
                      colors: [
                        Color(0x33000000),
                        Color(0x00000000),
                        Color(0x00000000),
                        Color(0xD9000000),
                      ],
                    ),
                  ),
                ),
              ),

              // Photo progress bars.
              if (photos.length > 1)
                Positioned(
                  top: 10,
                  left: 12,
                  right: 12,
                  child: Row(
                    children: [
                      for (var i = 0; i < photos.length; i++)
                        Expanded(
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            height: 3.5,
                            margin: const EdgeInsets.symmetric(horizontal: 2),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: i == index ? 0.95 : 0.35),
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),

              if (widget.score != null)
                Positioned(
                  top: photos.length > 1 ? 24 : 14,
                  left: 14,
                  child: _glassPill("${widget.score}% match", Icons.auto_awesome_rounded),
                ),

              // Name, details, bio.
              Positioned(
                left: 20,
                right: 20,
                bottom: 20,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Flexible(
                          child: Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppType.serif(context,
                                size: 36, color: Colors.white, height: 1.0),
                          ),
                        ),
                        if (age.isNotEmpty) ...[
                          const SizedBox(width: 10),
                          Text(
                            age,
                            style: AppType.serif(context,
                                size: 28, italic: true, color: Colors.white70, height: 1.05),
                          ),
                        ],
                        if (verified) ...[
                          const SizedBox(width: 8),
                          const Padding(
                            padding: EdgeInsets.only(bottom: 4),
                            child: Icon(Icons.verified_rounded, size: 22, color: Colors.white),
                          ),
                        ],
                        const Spacer(),
                        _infoButton(),
                      ],
                    ),
                    if (details.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        details,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.sans(context,
                            size: 14, weight: FontWeight.w500, color: Colors.white.withValues(alpha: 0.85)),
                      ),
                    ],
                    if (PulseService.isActiveToday(user)) ...[
                      const SizedBox(height: 10),
                      ValueListenableBuilder<Map<String, String>>(
                        valueListenable: PulseService.vibes,
                        builder: (context, vibes, _) {
                          final vibe = vibes[user["uid"]];
                          final text = vibe == "matched"
                              ? "Active today · Matched Vibes on Pulse"
                              : vibe == "clashed"
                                  ? "Active today · Clashed on Pulse"
                                  : "Active today on Pulse";
                          return _glassPill(text, Icons.bolt_rounded, small: true);
                        },
                      ),
                    ],
                    if (goal.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      _glassPill("${goalEmoji.isEmpty ? "" : "$goalEmoji  "}$goal", null),
                    ],
                    if (shared.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final i in shared.take(3))
                            _glassPill(i, Icons.favorite_border_rounded, small: true),
                        ],
                      ),
                    ],
                    if (bio.isNotEmpty && shared.isEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        "“$bio”",
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.serif(context,
                            size: 17, italic: true, color: Colors.white, height: 1.3),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    });
  }

  Widget _infoButton() {
    return Material(
      color: Colors.white.withValues(alpha: 0.18),
      shape: const CircleBorder(side: BorderSide(color: Colors.white38)),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: widget.onOpenDetails,
        child: const SizedBox(
          width: 36,
          height: 36,
          child: Icon(Icons.keyboard_arrow_up_rounded, color: Colors.white, size: 24),
        ),
      ),
    );
  }

  Widget _glassPill(String text, IconData? icon, {bool small = false}) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: small ? 9 : 10, vertical: small ? 5 : 6),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: small ? 12 : 14, color: Colors.white),
            const SizedBox(width: 5),
          ],
          Text(
            text,
            style: AppType.sans(context,
                size: small ? 12 : 12.5, weight: FontWeight.w600, color: Colors.white),
          ),
        ],
      ),
    );
  }

  Widget _noPhoto(String name) {
    return Container(
      color: AppColors.surfaceAlt(context),
      alignment: const Alignment(0, -0.2),
      child: Text(
        name.isNotEmpty ? name.characters.first.toUpperCase() : "?",
        style: AppType.serif(context,
            size: 120, italic: true, color: AppColors.textTertiary(context)),
      ),
    );
  }
}

/// Shrinks slightly while pressed, with a light haptic: makes buttons feel
/// physical.
class _PressScale extends StatefulWidget {
  const _PressScale({required this.child, required this.onTap});
  final Widget child;
  final VoidCallback onTap;

  @override
  State<_PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<_PressScale> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => setState(() => _down = true),
      onTapCancel: () => setState(() => _down = false),
      onTapUp: (_) {
        setState(() => _down = false);
        HapticFeedback.lightImpact();
        widget.onTap();
      },
      child: AnimatedScale(
        scale: _down ? 0.92 : 1,
        duration: const Duration(milliseconds: 110),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}


/// Bottom sheet nudging the user to finish their profile, with a Skip.
class _CompleteProfileSheet extends StatelessWidget {
  const _CompleteProfileSheet({required this.percent});
  final int percent;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Container(
        margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        padding: const EdgeInsets.fromLTRB(22, 22, 22, 16),
        decoration: BoxDecoration(
          color: AppColors.surface(context),
          borderRadius: BorderRadius.circular(28),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 74,
              height: 74,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  SizedBox.expand(
                    child: CircularProgressIndicator(
                      value: percent / 100,
                      strokeWidth: 6,
                      backgroundColor: AppColors.surfaceAlt(context),
                      valueColor: AlwaysStoppedAnimation(AppColors.textPrimary(context)),
                    ),
                  ),
                  Text("$percent%", style: AppType.sans(context, size: 17, weight: FontWeight.w700)),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Text("Complete your profile",
                textAlign: TextAlign.center, style: AppType.serif(context, size: 26)),
            const SizedBox(height: 8),
            Text(
              "Profiles with a bio, photos and interests get noticed far more. It only takes a minute.",
              textAlign: TextAlign.center,
              style: AppType.sans(context, size: 14, height: 1.4, color: AppColors.textSecondary(context)),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton(
                onPressed: () => Navigator.pop(context, true),
                style: ElevatedButton.styleFrom(
                  elevation: 0,
                  backgroundColor: AppColors.cta(context),
                  foregroundColor: AppColors.onCta(context),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                ),
                child: Text("Complete profile",
                    style: AppType.sans(context, size: 16, weight: FontWeight.w700, color: AppColors.onCta(context))),
              ),
            ),
            const SizedBox(height: 6),
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text("Skip",
                  style: AppType.sans(context, size: 15, weight: FontWeight.w600, color: AppColors.textSecondary(context))),
            ),
          ],
        ),
      ),
    );
  }
}
