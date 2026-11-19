import 'package:flutter/material.dart';
import 'package:sparkmate/theme/app_colors.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:sparkmate/screens/profile_edit_screen.dart';
import 'package:sparkmate/screens/verification_screen.dart';
import 'package:sparkmate/screens/photo_manager_screen.dart';
import 'package:sparkmate/screens/settings_screen.dart';
import 'package:sparkmate/screens/premium_paywall_screen.dart';
import 'package:sparkmate/theme/app_type.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final uid = FirebaseAuth.instance.currentUser!.uid;
  Map<String, dynamic>? userData;
  bool isLoading = true;

  @override
  void initState() {
    super.initState();
    loadProfile();
  }

  Future<void> loadProfile() async {
    final doc = await FirebaseFirestore.instance
        .collection("users")
        .doc(uid)
        .get();
    setState(() {
      userData = doc.data();
      isLoading = false;
    });
  }

  int get completionPercent {
    if (userData == null) return 0;
    int score = 0;
    if ((userData!["name"] ?? "").isNotEmpty) score += 20;
    if ((userData!["bio"] ?? "").isNotEmpty) score += 20;
    // Count as complete if photoUrl OR at least one in photos array
    final hasPhoto = (userData!["photoUrl"] ?? "").isNotEmpty ||
        (userData!["photos"] as List?)?.isNotEmpty == true;
    if (hasPhoto) score += 20;
    if ((userData!["interests"] as List?)?.isNotEmpty == true) score += 20;
    if ((userData!["lookingFor"] ?? "").isNotEmpty) score += 20;
    return score;
  }

  List<String> get allPhotos {
    final List<String> list =
        List<String>.from(userData?['photos'] ?? []);
    final String? main = userData?['photoUrl'] as String?;
    if (main != null && main.isNotEmpty && !list.contains(main)) {
      list.insert(0, main);
    }
    return list;
  }

  String _str(String key) => (userData?[key] ?? "").toString().trim();

  List<String> _list(String key) =>
      (userData?[key] as List?)?.map((e) => e.toString()).toList() ?? const [];

  /// Things still missing from the profile, shown as to-do chips.
  List<String> get _missing => [
        if (_str("bio").isEmpty) "Bio",
        if (allPhotos.isEmpty) "Photo",
        if (_list("interests").isEmpty) "Interests",
        if (_str("lookingFor").isEmpty) "What you're looking for",
        if (_str("name").isEmpty) "Name",
      ];

  Future<void> _push(Widget screen, {bool reload = true}) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
    if (reload && mounted) loadProfile();
  }

  @override
  Widget build(BuildContext context) {
    if (isLoading) {
      return Scaffold(
        backgroundColor: AppColors.background(context),
        body: Center(child: CircularProgressIndicator(color: AppColors.themePrimary(context))),
      );
    }

    return Scaffold(
      backgroundColor: AppColors.background(context),
      appBar: AppBar(
        title: Text("My profile", style: AppType.serif(context, size: 26, italic: true)),
        actions: [
          IconButton(
            tooltip: "Settings",
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => _push(const SettingsScreen()),
          ),
          IconButton(
            tooltip: "Log out",
            icon: const Icon(Icons.logout_rounded),
            onPressed: () async {
              await FirebaseAuth.instance.signOut();
            },
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: loadProfile,
        color: AppColors.themePrimary(context),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
          children: [
            _buildHero(),
            const SizedBox(height: 16),
            _buildPhotosCard(),
            const SizedBox(height: 12),
            if (completionPercent < 100) ...[
              _buildStrengthCard(),
              const SizedBox(height: 12),
            ],
            _buildPremiumCard(),
            const SizedBox(height: 12),
            _buildMenu(),
            const SizedBox(height: 12),
            _buildAboutCard(),
            if (_list("interests").isNotEmpty) ...[
              const SizedBox(height: 12),
              _buildChipsCard("My interests", _list("interests")),
            ],
            if (_list("hobbies").isNotEmpty) ...[
              const SizedBox(height: 12),
              _buildChipsCard("My hobbies", _list("hobbies")),
            ],
          ],
        ),
      ),
    );
  }

  // ─────────────────────────────── Hero ───────────────────────────────
  Widget _buildHero() {
    final photo = _str("photoUrl");
    final name = _str("name").isEmpty ? "Your name" : _str("name");
    final age = _str("age");
    final verified = userData?["verificationStatus"] == "verified";
    final subtitle = [
      if (_str("occupation").isNotEmpty) _str("occupation"),
      if (_str("location").isNotEmpty) _str("location"),
    ].join(" · ");

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            GestureDetector(
              onTap: () => _push(const PhotoManagerScreen()),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: SizedBox(
                  width: 92,
                  height: 116,
                  child: photo.isNotEmpty
                      ? CachedNetworkImage(imageUrl: photo, fit: BoxFit.cover)
                      : Container(
                          color: AppColors.surfaceAlt(context),
                          child: Icon(Icons.add_a_photo_outlined,
                              size: 30, color: AppColors.textTertiary(context)),
                        ),
                ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text.rich(
                    TextSpan(children: [
                      TextSpan(text: name, style: AppType.serif(context, size: 34, height: 1.05)),
                      if (age.isNotEmpty && age != "0")
                        TextSpan(
                          text: ", $age",
                          style: AppType.serif(context,
                              size: 34, italic: true, color: AppColors.textSecondary(context), height: 1.05),
                        ),
                    ]),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (subtitle.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.sans(context, size: 13, color: AppColors.textSecondary(context))),
                  ],
                  const SizedBox(height: 10),
                  GestureDetector(
                    onTap: verified ? null : () => _push(const VerificationScreen()),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: verified
                            ? AppColors.secondaryLight
                            : AppColors.themePrimaryLight(context),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            verified ? Icons.verified_rounded : Icons.shield_outlined,
                            size: 14,
                            color: verified ? AppColors.secondary : AppColors.themePrimary(context),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            verified ? "Photo verified" : "Get verified",
                            style: AppType.sans(context,
                                size: 12,
                                weight: FontWeight.w600,
                                color: verified ? AppColors.secondary : AppColors.themePrimary(context)),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            onPressed: () => _push(const ProfileEditScreen()),
            icon: const Icon(Icons.edit_outlined, size: 18),
            label: const Text("Edit profile"),
          ),
        ),
      ],
    );
  }

  // ───────────────────────────── Cards ────────────────────────────────
  BoxDecoration _cardDecoration() => BoxDecoration(
        color: AppColors.surface(context),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.divider(context)),
      );

  /// All of the user's photos, shown right on the profile. Tapping any tile
  /// (or the add tile) opens the photo manager to reorder, add or remove.
  Widget _buildPhotosCard() {
    final photos = allPhotos;
    const maxPhotos = 6;
    final showAdd = photos.length < maxPhotos;

    Widget addTile() => InkWell(
          onTap: () => _push(const PhotoManagerScreen()),
          borderRadius: BorderRadius.circular(14),
          child: Container(
            decoration: BoxDecoration(
              color: AppColors.surfaceAlt(context),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.divider(context)),
            ),
            child: Icon(Icons.add_rounded, size: 28, color: AppColors.textTertiary(context)),
          ),
        );

    Widget photoTile(String url, int index) => GestureDetector(
          onTap: () => _push(const PhotoManagerScreen()),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Stack(
              fit: StackFit.expand,
              children: [
                CachedNetworkImage(
                  imageUrl: url,
                  fit: BoxFit.cover,
                  placeholder: (_, __) => Container(color: AppColors.surfaceAlt(context)),
                  errorWidget: (_, __, ___) => Container(
                    color: AppColors.surfaceAlt(context),
                    child: Icon(Icons.broken_image_outlined, color: AppColors.textTertiary(context)),
                  ),
                ),
                if (index == 0)
                  Positioned(
                    left: 6,
                    bottom: 6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.55),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text("Main",
                          style: AppType.sans(context, size: 10, weight: FontWeight.w600, color: Colors.white)),
                    ),
                  ),
              ],
            ),
          ),
        );

    final tiles = <Widget>[
      for (var i = 0; i < photos.length; i++) photoTile(photos[i], i),
      if (showAdd) addTile(),
    ];

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text("MY PHOTOS", style: AppType.eyebrow(context))),
              GestureDetector(
                onTap: () => _push(const PhotoManagerScreen()),
                child: Text("Manage",
                    style: AppType.sans(context,
                        size: 13, weight: FontWeight.w600, color: AppColors.themePrimary(context))),
              ),
            ],
          ),
          const SizedBox(height: 12),
          GridView.count(
            crossAxisCount: 3,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: 3 / 4,
            children: tiles,
          ),
        ],
      ),
    );
  }

  Widget _buildStrengthCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text("Profile strength", style: AppType.serif(context, size: 21))),
              Text("$completionPercent%",
                  style: AppType.sans(context,
                      size: 14, weight: FontWeight.w700, color: AppColors.themePrimary(context))),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: completionPercent / 100,
              minHeight: 6,
              backgroundColor: AppColors.surfaceAlt(context),
              valueColor: AlwaysStoppedAnimation(AppColors.themePrimary(context)),
            ),
          ),
          const SizedBox(height: 12),
          Text("Complete profiles get up to 3× more matches. Add:",
              style: AppType.sans(context, size: 13, color: AppColors.textSecondary(context))),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: _missing
                .map((m) => GestureDetector(
                      onTap: () => _push(m == "Photo" ? const PhotoManagerScreen() : const ProfileEditScreen()),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: AppColors.textTertiary(context)),
                        ),
                        child: Text("+ $m",
                            style: AppType.sans(context,
                                size: 12, weight: FontWeight.w500, color: AppColors.textSecondary(context))),
                      ),
                    ))
                .toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildPremiumCard() {
    final isPremium = userData?['isPremium'] == true;
    const cream = Color(0xFFF5F0E8);

    return GestureDetector(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const PremiumPaywallScreen()),
        ).then((value) {
          if (value == true && mounted) loadProfile();
        });
      },
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          gradient: AppColors.premiumDarkGradient,
          borderRadius: BorderRadius.circular(22),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.workspace_premium_rounded, size: 16, color: AppColors.goldBright),
                const SizedBox(width: 6),
                Text(isPremium ? "SPARKMATE+ MEMBER" : "SPARKMATE PREMIUM",
                    style: AppType.eyebrow(context, color: const Color(0xFFD8C9AE))),
              ],
            ),
            const SizedBox(height: 8),
            Text.rich(
              TextSpan(children: isPremium
                  ? [
                      TextSpan(text: "You're all set. ", style: AppType.serif(context, size: 25, color: cream, height: 1.15)),
                      TextSpan(
                          text: "Enjoy the perks.",
                          style: AppType.serif(context,
                              size: 25, italic: true, color: AppColors.darkPrimary, height: 1.15)),
                    ]
                  : [
                      TextSpan(text: "See who likes you ", style: AppType.serif(context, size: 25, color: cream, height: 1.15)),
                      TextSpan(
                          text: "before you swipe.",
                          style: AppType.serif(context,
                              size: 25, italic: true, color: AppColors.darkPrimary, height: 1.15)),
                    ]),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: Text(
                    "Unlimited swipes · Who liked you",
                    style: AppType.sans(context, size: 12, color: const Color(0xFFB9AE9C)),
                  ),
                ),
                const SizedBox(width: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                  decoration: BoxDecoration(
                    color: isPremium ? Colors.white.withValues(alpha: 0.12) : AppColors.primary,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(isPremium ? "Manage" : "Upgrade",
                      style: AppType.sans(context, size: 13, weight: FontWeight.w700, color: Colors.white)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMenu() {
    Widget row(IconData icon, String label, String hint, VoidCallback onTap, {bool last = false}) {
      return InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            border: last ? null : Border(bottom: BorderSide(color: AppColors.divider(context))),
          ),
          child: Row(
            children: [
              Icon(icon, size: 20, color: AppColors.textPrimary(context)),
              const SizedBox(width: 12),
              Expanded(
                child: Text(label, style: AppType.sans(context, size: 14.5, weight: FontWeight.w500)),
              ),
              Text(hint, style: AppType.sans(context, size: 12, color: AppColors.textTertiary(context))),
              const SizedBox(width: 4),
              Icon(Icons.chevron_right_rounded, size: 20, color: AppColors.textTertiary(context)),
            ],
          ),
        ),
      );
    }

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: _cardDecoration(),
      child: Column(
        children: [
          // Boost is disabled for now; it returns in a later update.
          row(Icons.verified_outlined, "Verification", "Get the badge", () => _push(const VerificationScreen()), last: true),
        ],
      ),
    );
  }

  Widget _buildAboutCard() {
    final age = userData?["age"];
    final hasAge = (age is num && age > 0) || (age is String && (int.tryParse(age) ?? 0) > 0);
    final facts = <String>[
      if (hasAge) "🎂 $age years",
      if (_str("gender").isNotEmpty) "🧬 ${_str("gender")}",
      if (_str("location").isNotEmpty) "📍 ${_str("location")}",
      if (_str("height").isNotEmpty) "📏 ${_str("height")}",
      if (_str("lookingFor").isNotEmpty) "💞 ${_str("lookingFor")}",
      if (_str("education").isNotEmpty) "🎓 ${_str("education")}",
      if (_str("occupation").isNotEmpty) "💼 ${_str("occupation")}",
      if (_str("languages").isNotEmpty) "🗣️ ${_str("languages")}",
      if (_str("religion").isNotEmpty) "🛐 ${_str("religion")}",
      if (_str("smoking").isNotEmpty) "🚬 ${_str("smoking")}",
      if (_str("drinking").isNotEmpty) "🍷 ${_str("drinking")}",
      if (_str("workout").isNotEmpty) "🏋️ ${_str("workout")}",
    ];
    final bio = _str("bio");

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text("ABOUT ME", style: AppType.eyebrow(context)),
          const SizedBox(height: 10),
          Text(
            bio.isNotEmpty ? "“$bio”" : "Add a short bio so people know what you're about.",
            style: bio.isNotEmpty
                ? AppType.serif(context, size: 20, italic: true, height: 1.35)
                : AppType.sans(context, size: 14, color: AppColors.textSecondary(context)),
          ),
          if (facts.isNotEmpty) ...[
            const SizedBox(height: 14),
            Wrap(spacing: 8, runSpacing: 8, children: facts.map(_buildInfoChip).toList()),
          ],
        ],
      ),
    );
  }

  Widget _buildChipsCard(String title, List<String> items) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title.toUpperCase(), style: AppType.eyebrow(context)),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: items.map(_buildInfoChip).toList()),
        ],
      ),
    );
  }

  Widget _buildInfoChip(String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: AppColors.background(context),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: AppColors.divider(context)),
      ),
      child: Text(label, style: AppType.sans(context, size: 13)),
    );
  }
}
