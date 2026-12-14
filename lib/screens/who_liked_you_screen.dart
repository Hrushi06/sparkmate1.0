import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:sparkmate/screens/premium_paywall_screen.dart';
import 'package:sparkmate/screens/profile_detail_screen.dart';
import 'dart:ui';
import 'package:sparkmate/theme/app_colors.dart';
import 'package:sparkmate/services/backend.dart';
import 'package:sparkmate/services/match_service.dart';
import 'package:sparkmate/services/swipe_limit_service.dart';
import 'package:sparkmate/screens/match_popup_screen.dart';
import 'package:sparkmate/screens/main_screen.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class WhoLikedYouScreen extends StatefulWidget {
  const WhoLikedYouScreen({super.key, this.showBack = false});

  /// True when opened on its own (from a notification) instead of as a tab.
  final bool showBack;

  @override
  State<WhoLikedYouScreen> createState() => _WhoLikedYouScreenState();
}

class _WhoLikedYouScreenState extends State<WhoLikedYouScreen> {
  final currentUser = FirebaseAuth.instance.currentUser!;
  List<Map<String, dynamic>> likedByUsers = [];
  bool isLoading = true;
  bool isPremium = false;

  @override
  void initState() {
    super.initState();
    loadLikedByUsers();
    MainScreen.selectedTab.addListener(_onTabChanged);
  }

  @override
  void dispose() {
    MainScreen.selectedTab.removeListener(_onTabChanged);
    super.dispose();
  }

  /// The tab stays alive in the background, so reload whenever it's opened.
  void _onTabChanged() {
    if (!widget.showBack && MainScreen.selectedTab.value == MainScreen.likesTab) {
      loadLikedByUsers(quiet: true);
    }
  }

  bool _loadingNow = false;

  /// [quiet] keeps the current grid on screen while it reloads.
  Future<void> loadLikedByUsers({bool quiet = false}) async {
    if (_loadingNow) return;
    _loadingNow = true;
    if (!quiet) setState(() => isLoading = true);

    try {
      // The server keeps an index of who liked you and only returns full
      // profiles to premium users (free users see the first 3 + a count).
      final result = await Backend.call('getWhoLikedMe');
      final users = (result['users'] as List? ?? [])
          .map((u) => Map<String, dynamic>.from(u as Map))
          .toList();
      final total = (result['count'] as num? ?? users.length).toInt();
      // Locked placeholders for likes the server didn't reveal.
      for (var k = users.length; k < total; k++) {
        users.add({"uid": "", "name": "?"});
      }

      if (!mounted) return;
      setState(() {
        likedByUsers = users;
        isPremium = result['isPremium'] == true;
        isLoading = false;
      });
    } catch (e) {
      if (mounted) setState(() => isLoading = false);
    } finally {
      _loadingNow = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background(context),
      appBar: AppBar(
        title: Text(
          "Who Liked You 👀",
          style: TextStyle(fontWeight: FontWeight.bold, color: AppColors.textPrimary(context)),
        ),
        backgroundColor: AppColors.surface(context),
        foregroundColor: AppColors.textPrimary(context),
        elevation: 0,
        automaticallyImplyLeading: widget.showBack,
      ),
      body: isLoading
          ? Center(
              child: CircularProgressIndicator(
                  color: AppColors.themePrimary(context)))
          : likedByUsers.isEmpty
              ? RefreshIndicator(
                  onRefresh: () => loadLikedByUsers(quiet: true),
                  color: AppColors.themePrimary(context),
                  child: LayoutBuilder(
                    builder: (context, box) => SingleChildScrollView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      child: SizedBox(height: box.maxHeight, child: _buildEmptyState()),
                    ),
                  ),
                )
              : Column(
                  children: [
                    Expanded(
                      child: RefreshIndicator(
                        onRefresh: () => loadLikedByUsers(quiet: true),
                        color: AppColors.themePrimary(context),
                        child: _buildGrid(),
                      ),
                    ),
                    if (!isPremium && likedByUsers.length > 3)
                      _buildUpgradeBanner(),
                  ],
                ),
    );
  }

  Widget _buildUpgradeBanner() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface(context),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            offset: const Offset(0, -5),
            blurRadius: 10,
          )
        ],
      ),
      child: SafeArea(
        top: false,
        child: ElevatedButton(
          onPressed: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const PremiumPaywallScreen()),
            ).then((value) {
              if (value == true) loadLikedByUsers();
            });
          },
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.amber,
            foregroundColor: Colors.black,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(30),
            ),
            elevation: 2,
          ),
          child: const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.star, color: Colors.black87),
              SizedBox(width: 8),
              Text(
                "UPGRADE TO UNLOCK ALL",
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.1,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.favorite_border,
              size: 80, color: AppColors.textTertiary(context)),
          const SizedBox(height: 16),
          Text(
            "No likes yet",
            style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: AppColors.textPrimary(context)),
          ),
          const SizedBox(height: 8),
          Text(
            "Keep swiping to get noticed!",
            style: TextStyle(color: AppColors.textSecondary(context)),
          ),
        ],
      ),
    );
  }

  Widget _buildGrid() {
    return GridView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      gridDelegate:
          const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 16,
        mainAxisSpacing: 16,
        childAspectRatio: 0.7,
      ),
      itemCount: likedByUsers.length,
      itemBuilder: (context, index) {
        final user = likedByUsers[index];
        final isLocked = !isPremium && index >= 3;
        return _buildUserCard(user, isLocked);
      },
    );
  }

  /// "Liked your Pulse answer · 🤨 Hard disagree, explain" plus the take
  /// they reacted to, so you know why before liking back.
  Widget _pulseContext(Map pulse) {
    final reaction = (pulse["reaction"] ?? "").toString();
    final take = (pulse["take"] ?? "").toString();
    final option = (pulse["optionLabel"] ?? "").toString();
    final yours = take.isNotEmpty ? take : option;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.2),
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            "⚡ Liked your Pulse${reaction.isEmpty ? "" : " · $reaction"}",
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 11),
          ),
        ),
        if (yours.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            "Your take: $yours",
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
                color: Colors.white.withValues(alpha: 0.85),
                fontStyle: FontStyle.italic,
                fontSize: 11.5),
          ),
        ],
      ],
    );
  }

  Widget _buildUserCard(Map<String, dynamic> user, bool isLocked) {
    final pulse = user["pulse"] is Map ? user["pulse"] as Map : null;
    Widget cardContent = Stack(
      fit: StackFit.expand,
      children: [
        // Photo
        user["photoUrl"] != null
            ? CachedNetworkImage(
                imageUrl: user["photoUrl"],
                fit: BoxFit.cover,
                errorWidget: (c, u, e) =>
                    _buildNoPhoto(user),
              )
            : _buildNoPhoto(user),

        // What you already did about this like (it stays listed).
        if (_statusLabel(user["status"]) != null)
          Positioned(
            top: 10,
            right: 10,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              decoration: BoxDecoration(
                // Over the photo, so a fixed dark scrim works in both themes.
                color: Colors.black.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(_statusIcon(user["status"]), color: Colors.white, size: 12),
                  const SizedBox(width: 4),
                  Text(
                    _statusLabel(user["status"])!,
                    style: const TextStyle(
                        color: Colors.white, fontWeight: FontWeight.w700, fontSize: 11),
                  ),
                ],
              ),
            ),
          ),

        // Gradient & Text Overlay
        Positioned(
          bottom: 0,
          left: 0,
          right: 0,
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.bottomCenter,
                end: Alignment.topCenter,
                colors: [
                  Colors.black.withValues(alpha: 0.9),
                  Colors.black.withValues(alpha: 0.4),
                  Colors.transparent,
                ],
              ),
            ),
            child: Column(
              crossAxisAlignment:
                  CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        "${user["name"] ?? "User"}, ${user["age"] ?? ""}",
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (user["verificationStatus"] == "verified") ...[
                      const SizedBox(width: 4),
                      const Icon(Icons.verified, color: Colors.blue, size: 16),
                    ],
                  ],
                ),
                const SizedBox(height: 4),
                if (pulse != null)
                  _pulseContext(pulse)
                else
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(4),
                        decoration: const BoxDecoration(
                          color: AppColors.primary,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.favorite, color: Colors.white, size: 10),
                      ),
                      const SizedBox(width: 6),
                      const Text(
                        "Liked you",
                        style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                            fontSize: 12,
                            letterSpacing: 0.5),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ],
    );

    if (isLocked) {
      cardContent = Stack(
        fit: StackFit.expand,
        children: [
          ImageFiltered(
            imageFilter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
            child: cardContent,
          ),
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [Colors.black.withValues(alpha: 0.6), Colors.transparent],
                begin: Alignment.bottomCenter,
                end: Alignment.topCenter,
              ),
            ),
          ),
          Center(
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.amber.shade500,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: Colors.amber.withValues(alpha: 0.5),
                    blurRadius: 15,
                    spreadRadius: 4,
                  )
                ],
              ),
              child: const Icon(Icons.lock, color: Colors.black87, size: 32),
            ),
          ),
          const Positioned(
            bottom: 20,
            left: 0,
            right: 0,
            child: Center(
              child: Text(
                "Unlock with Premium",
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                  letterSpacing: 1.1,
                ),
              ),
            ),
          ),
        ],
      );
    }

    return GestureDetector(
      onTap: () {
        if (isLocked) {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const PremiumPaywallScreen()),
          ).then((value) {
            if (value == true) loadLikedByUsers();
          });
          return;
        }
        _openProfile(user);
      },
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          border: isLocked
              ? Border.all(color: Colors.amber.withValues(alpha: 0.6), width: 2)
              : Border.all(color: AppColors.primary.withValues(alpha: 0.8), width: 3),
          boxShadow: [
            BoxShadow(
              color: isLocked 
                  ? Colors.amber.withValues(alpha: 0.15) 
                  : AppColors.primary.withValues(alpha: 0.3),
              blurRadius: 16,
              offset: const Offset(0, 6),
              spreadRadius: 1,
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(21),
          child: cardContent,
        ),
      ),
    );
  }

  /// Shows the full profile. Pass / Like appear only while the like is
  /// still unanswered; once you've decided, the profile is view-only.
  Future<void> _openProfile(Map<String, dynamic> preview) async {
    final uid = preview["uid"] as String? ?? "";
    if (uid.isEmpty) return;
    var user = preview;
    try {
      final doc = await FirebaseFirestore.instance.collection("users").doc(uid).get();
      if (doc.exists) user = {...preview, ...doc.data()!, "uid": uid};
    } catch (_) {
      // Fall back to the preview the server sent.
    }
    if (!mounted) return;
    final result = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => ProfileDetailScreen(
        user: user,
        // Already liked back, passed or matched: just the profile.
        showActions: _statusLabel(preview["status"]) == null,
      )),
    );
    // Ignore a second answer for the same like (e.g. a double tap).
    if (_statusLabel(_statusOf(uid)) != null) return;
    if (result == "like") {
      await _like(user);
    } else if (result == "nope") {
      await _pass(uid);
    }
  }

  static String? _statusLabel(Object? status) => switch (status) {
        "matched" => "Matched",
        "liked" => "You liked back",
        "passed" => "Passed",
        _ => null,
      };

  static IconData _statusIcon(Object? status) => switch (status) {
        "matched" => Icons.chat_bubble_rounded,
        "liked" => Icons.favorite_rounded,
        _ => Icons.close_rounded,
      };

  Object? _statusOf(String uid) =>
      likedByUsers.firstWhere((u) => u["uid"] == uid, orElse: () => const <String, dynamic>{})["status"];

  /// Likes stay in this list for good; answering one only updates its badge.
  void _setStatus(String uid, String status) {
    if (!mounted) return;
    setState(() {
      for (final u in likedByUsers) {
        if (u["uid"] == uid) u["status"] = status;
      }
    });
  }

  /// Same path as Discover: write the like; the server sees it's mutual and
  /// creates the match + chat.
  Future<void> _like(Map<String, dynamic> user) async {
    final uid = user["uid"] as String;
    if (!await SwipeLimitService.canSwipe()) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text("You're out of likes for today. They reset tomorrow."),
      ));
      return;
    }
    try {
      await MatchService().saveLike(currentUser.uid, uid);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Couldn't send your like. Try again.")));
      return;
    }
    _setStatus(uid, "liked");
    final matched = await MatchService()
        .waitForMatch(currentUser.uid, uid, timeout: const Duration(seconds: 10));
    if (!mounted) return;
    if (matched) {
      _setStatus(uid, "matched");
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => MatchPopupScreen(
            name: user["name"] ?? "User",
            photoUrl: user["photoUrl"] ?? "",
            otherUserId: uid,
          ),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text("Like sent. Your match will show up in Chats shortly."),
      ));
    }
  }

  Future<void> _pass(String uid) async {
    try {
      await MatchService().savePass(currentUser.uid, uid);
      _setStatus(uid, "passed");
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Couldn't save. Try again.")));
    }
  }

  Widget _buildNoPhoto(Map<String, dynamic> user) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [AppColors.primary, AppColors.primaryDark],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Center(
        child: Text(
          (user["name"] ?? "U")[0].toUpperCase(),
          style: const TextStyle(
              color: Colors.white,
              fontSize: 40,
              fontWeight: FontWeight.bold),
        ),
      ),
    );
  }
}