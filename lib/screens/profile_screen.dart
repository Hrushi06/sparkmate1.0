import 'package:flutter/material.dart';
import 'package:sparkmate/theme/app_colors.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:sparkmate/screens/profile_edit_screen.dart';
// ignore: unused_import
import 'package:sparkmate/screens/verification_screen.dart';
import 'package:sparkmate/screens/photo_manager_screen.dart';
import 'package:sparkmate/screens/settings_screen.dart';
import 'package:sparkmate/screens/premium_paywall_screen.dart';
import 'package:sparkmate/theme/app_type.dart';
import 'package:sparkmate/data/profile_options.dart';
import 'package:sparkmate/services/pulse_service.dart';
import 'package:sparkmate/widgets/pulse_widgets.dart';
import 'package:sparkmate/utils/profile_completion.dart';
import 'package:sparkmate/data/premium_features.dart';
import 'package:sparkmate/widgets/profile_share_sheet.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final uid = FirebaseAuth.instance.currentUser!.uid;
  Map<String, dynamic>? userData;
  bool isLoading = true;
  bool _perksOpen = false;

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

  int get completionPercent => ProfileCompletion.percent(userData);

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
            onPressed: () => logOut(context),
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
            // Verification menu hidden until selfie verification returns.
            _buildAboutCard(),
            const SizedBox(height: 12),
            _buildPinnedPulsesCard(),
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
              // Small round avatar, chat-app style.
              child: Container(
                width: 68,
                height: 68,
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.divider(context), width: 1.5),
                ),
                child: ClipOval(
                  child: photo.isNotEmpty
                      ? CachedNetworkImage(
                          imageUrl: photo,
                          fit: BoxFit.cover,
                          placeholder: (_, __) => Container(color: AppColors.surfaceAlt(context)),
                        )
                      : Container(
                          color: AppColors.surfaceAlt(context),
                          child: Icon(Icons.person_rounded, size: 34, color: AppColors.textTertiary(context)),
                        ),
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Flexible(
                        child: Text.rich(
                          TextSpan(children: [
                            TextSpan(text: name, style: AppType.serif(context, size: 28, height: 1.05)),
                            if (age.isNotEmpty && age != "0")
                              TextSpan(
                                text: ", $age",
                                style: AppType.serif(context,
                                    size: 28, italic: true, color: AppColors.textSecondary(context), height: 1.05),
                              ),
                          ]),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 6),
                      IconButton(
                        tooltip: "Share profile",
                        visualDensity: VisualDensity.compact,
                        style: IconButton.styleFrom(backgroundColor: AppColors.surfaceAlt(context)),
                        icon: Icon(Icons.ios_share_rounded, size: 19, color: AppColors.textPrimary(context)),
                        onPressed: () => showProfileShareSheet(
                          context,
                          uid: uid,
                          name: _str("name").isEmpty ? "Me" : _str("name"),
                          photoUrl: photo,
                        ),
                      ),
                    ],
                  ),
                  if (subtitle.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.sans(context, size: 13, color: AppColors.textSecondary(context))),
                  ],
                  // Selfie verification is paused until a later update: show
                  // the badge only to users already verified.
                  if (verified) ...[
                  const SizedBox(height: 10),
                  GestureDetector(
                    onTap: null,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: verified
                            ? AppColors.surfaceAlt(context)
                            : AppColors.themePrimaryLight(context),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            verified ? Icons.verified_rounded : Icons.shield_outlined,
                            size: 14,
                            color: verified ? AppColors.textSecondary(context) : AppColors.themePrimary(context),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            verified ? "Photo verified" : "Get verified",
                            style: AppType.sans(context,
                                size: 12,
                                weight: FontWeight.w600,
                                color: verified ? AppColors.textSecondary(context) : AppColors.themePrimary(context)),
                          ),
                        ],
                      ),
                    ),
                  ),
                  ],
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
    const cream = Color(0xFFF2F2F2);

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
                    style: AppType.eyebrow(context, color: const Color(0xFFCFCFCF))),
                const SizedBox(width: 8),
                // Small toggle that opens the card to list every perk.
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => setState(() => _perksOpen = !_perksOpen),
                  child: Semantics(
                    button: true,
                    label: _perksOpen ? "Hide premium features" : "Show premium features",
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(8, 3, 4, 3),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text("Perks",
                              style: AppType.sans(context,
                                  size: 11, weight: FontWeight.w600, color: const Color(0xFFCFCFCF))),
                          AnimatedRotation(
                            turns: _perksOpen ? 0.5 : 0,
                            duration: const Duration(milliseconds: 250),
                            child: const Icon(Icons.keyboard_arrow_down_rounded,
                                size: 16, color: Color(0xFFCFCFCF)),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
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
                              size: 25, italic: true, color: AppColors.goldBright, height: 1.15)),
                    ]
                  : [
                      TextSpan(text: "See who likes you ", style: AppType.serif(context, size: 25, color: cream, height: 1.15)),
                      TextSpan(
                          text: "before you swipe.",
                          style: AppType.serif(context,
                              size: 25, italic: true, color: AppColors.goldBright, height: 1.15)),
                    ]),
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 280),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: _perksOpen
                  ? Padding(
                      padding: const EdgeInsets.only(top: 16),
                      child: Column(
                        children: [
                          for (final f in PremiumFeatures.all)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(7),
                                    decoration: BoxDecoration(
                                      color: AppColors.goldBright.withValues(alpha: 0.14),
                                      shape: BoxShape.circle,
                                    ),
                                    child: Icon(f.icon, size: 15, color: AppColors.goldBright),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(f.title,
                                            style: AppType.sans(context,
                                                size: 14, weight: FontWeight.w600, color: cream)),
                                        const SizedBox(height: 2),
                                        Text(f.subtitle,
                                            style: AppType.sans(context,
                                                size: 12, height: 1.35, color: const Color(0xFFA8A8A8))),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    )
                  : const SizedBox(width: double.infinity),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: Text(
                    isPremium
                        ? "${PremiumFeatures.all.length} perks active"
                        : "${PremiumFeatures.all.length} perks with Premium",
                    style: AppType.sans(context, size: 12, color: const Color(0xFFA8A8A8)),
                  ),
                ),
                const SizedBox(width: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                  decoration: BoxDecoration(
                    color: isPremium ? Colors.white.withValues(alpha: 0.12) : Colors.white,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(isPremium ? "Manage" : "Upgrade",
                      style: AppType.sans(context, size: 13, weight: FontWeight.w700,
                          color: isPremium ? Colors.white : AppColors.ink)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // ignore: unused_element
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
    final goal = _str("lookingFor");
    final goalEmoji = ProfileOptions.emojiFor(ProfileOptions.goals, goal);
    final facts = <String>[
      if (hasAge) "🎂 $age years",
      if (_str("gender").isNotEmpty) "🧬 ${_str("gender")}",
      if (goal.isNotEmpty) "${goalEmoji.isEmpty ? "💞" : goalEmoji} $goal",
      for (final f in ProfileOptions.facts(userData)) f.value,
      ...ProfileOptions.habitChips(userData),
      for (final p in _list("personality"))
        "${ProfileOptions.emojiFor(ProfileOptions.personality, p)} $p".trim(),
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

  // ─────────────────────────── Pinned Pulses ───────────────────────────
  List<Map<String, dynamic>> get _pinned => ((userData?["pinnedPulses"] as List?) ?? const [])
      .whereType<Map>()
      .map((e) => Map<String, dynamic>.from(e))
      .toList();

  Widget _buildPinnedPulsesCard() {
    final pinned = _pinned;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text("PINNED PULSES", style: AppType.eyebrow(context))),
              GestureDetector(
                onTap: _editPinnedPulses,
                child: Text(pinned.isEmpty ? "Choose" : "Edit",
                    style: AppType.sans(context, size: 13.5, weight: FontWeight.w700)),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (pinned.isEmpty)
            Text(
              "Pin up to ${PulseService.maxPinned} of your favourite Daily Pulse answers. They show on your profile and say more than a bio.",
              style: AppType.sans(context, size: 14, height: 1.4, color: AppColors.textSecondary(context)),
            )
          else
            for (var i = 0; i < pinned.length; i++) ...[
              if (i > 0) const SizedBox(height: 10),
              PulseQuote(
                question: (pinned[i]["question"] ?? "").toString(),
                option: "${pinned[i]["optionEmoji"] ?? ""} ${pinned[i]["optionLabel"] ?? ""}".trim(),
                take: (pinned[i]["take"] ?? "").toString(),
              ),
            ],
        ],
      ),
    );
  }

  Future<void> _editPinnedPulses() async {
    final messenger = ScaffoldMessenger.of(context);
    List<Map<String, dynamic>> history;
    try {
      history = await PulseService.history(uid);
    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text("Couldn't load your Pulse answers.")));
      return;
    }
    if (!mounted) return;
    if (history.isEmpty) {
      messenger.showSnackBar(const SnackBar(
          content: Text("Answer a Daily Pulse first, then pin your favourites here.")));
      return;
    }
    final chosen = await showModalBottomSheet<List<String>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: AppColors.surface(context),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (_) => _PinnedPulsePicker(
        history: history,
        initial: _pinned.map((p) => p["promptId"].toString()).toList(),
      ),
    );
    if (chosen == null) return;
    try {
      final pinned = await PulseService.setPinned(chosen);
      if (!mounted) return;
      setState(() => userData = {...?userData, "pinnedPulses": pinned});
    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text("Couldn't save. Try again.")));
    }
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


/// Pick up to three past Pulse answers to show on your profile.
class _PinnedPulsePicker extends StatefulWidget {
  const _PinnedPulsePicker({required this.history, required this.initial});
  final List<Map<String, dynamic>> history;
  final List<String> initial;

  @override
  State<_PinnedPulsePicker> createState() => _PinnedPulsePickerState();
}

class _PinnedPulsePickerState extends State<_PinnedPulsePicker> {
  late final List<String> _selected = [...widget.initial];

  void _toggle(String id) {
    setState(() {
      if (_selected.contains(id)) {
        _selected.remove(id);
      } else if (_selected.length < PulseService.maxPinned) {
        _selected.add(id);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
              child: Text("Pin your Pulses", style: AppType.serif(context, size: 26)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Text("${_selected.length} of ${PulseService.maxPinned} selected",
                  style: AppType.sans(context, size: 13, color: AppColors.textTertiary(context))),
            ),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: widget.history.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (context, i) {
                  final h = widget.history[i];
                  final id = h["promptId"].toString();
                  final on = _selected.contains(id);
                  return GestureDetector(
                    onTap: () => _toggle(id),
                    child: Opacity(
                      opacity: on || _selected.length < PulseService.maxPinned ? 1 : 0.45,
                      child: PulseQuote(
                        question: (h["question"] ?? "").toString(),
                        option: "${h["optionEmoji"] ?? ""} ${h["optionLabel"] ?? ""}".trim(),
                        take: (h["take"] ?? "").toString(),
                        trailing: Icon(
                          on ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                          size: 22,
                          color: on ? AppColors.textPrimary(context) : AppColors.textTertiary(context),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
              child: SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(context, _selected),
                  style: ElevatedButton.styleFrom(
                    elevation: 0,
                    backgroundColor: AppColors.cta(context),
                    foregroundColor: AppColors.onCta(context),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                  ),
                  child: Text("Save",
                      style: AppType.sans(context, size: 16, weight: FontWeight.w700, color: AppColors.onCta(context))),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
