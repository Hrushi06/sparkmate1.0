import 'package:flutter/material.dart';
import 'package:sparkmate/theme/app_colors.dart';
import 'package:sparkmate/data/profile_options.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:sparkmate/screens/terms_screen.dart';
import 'package:sparkmate/screens/privacy_policy_screen.dart';
import 'package:provider/provider.dart';
import 'package:sparkmate/providers/theme_provider.dart';
import 'package:sparkmate/screens/delete_account_screen.dart';
import 'package:sparkmate/services/auth_service.dart';
import 'package:sparkmate/services/swipe_limit_service.dart';
import 'package:sparkmate/screens/feedback_screen.dart';
import 'package:sparkmate/screens/help_support_screen.dart';
import 'package:sparkmate/data/app_info.dart';
import 'package:sparkmate/theme/app_type.dart';
import 'package:url_launcher/url_launcher.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final currentUser = FirebaseAuth.instance.currentUser!;
  bool isLoading = true;
  bool isSaving = false;
  static const double _distMin = 5, _distMax = ProfileOptions.anywhereKm; // km

  // Filter state
  String selectedInterestedIn = "Everyone";
  double minAge = 18;
  double maxAge = 60;
  double maxDistance = 50; // in km (same field as the Filters screen)
  String passportLocation = ""; // Travel mode location (city name)
  double minHeight = 140; // in cm, 140 = no preference


  // Notification state
  bool pushNewMatches = true;
  bool pushNewMessages = true;
  bool pushProfileLikes = true;

  // Privacy state
  bool isLocationHidden = false;

  // Account status
  bool isPremium = false;
  String verificationStatus = "unverified";

  @override
  void initState() {
    super.initState();
    loadSettings();
  }

  Future<void> loadSettings() async {
    try {
      final doc = await FirebaseFirestore.instance
          .collection("users")
          .doc(currentUser.uid)
          .get();

      if (!doc.exists) {
        setState(() => isLoading = false);
        return;
      }

      final data = doc.data()!;
      final filters = data["filters"] as Map<String, dynamic>?;
      final settings = data["settings"] as Map<String, dynamic>?;

      setState(() {
        isPremium = data["isPremium"] ?? false;
        verificationStatus = data["verificationStatus"] ?? "unverified";

        // Load filters
        if (filters != null) {
          final String rawInterestedIn = filters["interestedIn"] ?? "Everyone";
          if (rawInterestedIn == "Man") {
            selectedInterestedIn = "Men";
          } else if (rawInterestedIn == "Woman") {
            selectedInterestedIn = "Women";
          } else if (rawInterestedIn == "Other" || rawInterestedIn == "Non-binary") {
            selectedInterestedIn = "Non-binary people";
          } else {
            selectedInterestedIn = rawInterestedIn;
          }
          minAge = (filters["minAge"] ?? 18).toDouble();
          maxAge = (filters["maxAge"] ?? 60).toDouble();
          maxDistance = ProfileOptions.maxDistanceKm(filters, fallback: 50).clamp(_distMin, _distMax);
          passportLocation = filters["passportLocation"] ?? "";
          minHeight = (filters["minHeight"] ?? 140).toDouble();
        }

        // Load settings
        if (settings != null) {
          pushNewMatches = settings["pushNewMatches"] ?? true;
          pushNewMessages = settings["pushNewMessages"] ?? true;
          pushProfileLikes = settings["pushProfileLikes"] ?? true;
          isLocationHidden = settings["isLocationHidden"] ?? false;
        }

        isLoading = false;
      });
    } catch (e) {
      debugPrint("Error loading settings: $e");
      setState(() => isLoading = false);
    }
  }

  Future<void> saveSettings() async {
    setState(() => isSaving = true);
    try {
      await FirebaseFirestore.instance
          .collection("users")
          .doc(currentUser.uid)
          // Dotted paths so filters set on the Filters screen (education,
          // profession, interest…) are kept.
          .update({
        "filters.interestedIn": selectedInterestedIn,
        "filters.minAge": minAge.toInt(),
        "filters.maxAge": maxAge.toInt(),
        "filters.maxDistance": maxDistance.toInt(),
        "filters.distanceUnit": "km",
        "filters.passportLocation": passportLocation,
        "filters.minHeight": minHeight.toInt(),
        "settings.pushNewMatches": pushNewMatches,
        "settings.pushNewMessages": pushNewMessages,
        "settings.pushProfileLikes": pushProfileLikes,
        "settings.isLocationHidden": isLocationHidden,
      });

      setState(() => isSaving = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Settings saved"),
          ),
        );
        Navigator.pop(context);
      }
    } catch (e) {
      setState(() => isSaving = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Failed to save settings: $e")),
        );
      }
    }
  }

  // Developer panel helpers removed

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background(context),
      appBar: AppBar(
        title: Text(
          "Settings",
          style: TextStyle(fontWeight: FontWeight.bold, color: AppColors.textPrimary(context)),
        ),
        backgroundColor: AppColors.surface(context),
        foregroundColor: AppColors.textPrimary(context),
        elevation: 0,
      ),
      body: isLoading
          ? Center(child: CircularProgressIndicator(color: AppColors.themePrimary(context)))
          : SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Plan Banner card
                  _buildPlanCard(),
                  const SizedBox(height: 24),

                  // Discovery Preferences
                  _buildSectionHeader("Discovery Settings"),
                  _buildPreferencesCard(),

                  const SizedBox(height: 32),
                  _buildSectionHeader("APP SETTINGS"),
                  _buildAppSettingsCard(context),

                  const SizedBox(height: 32),

                  // Notification Preferences
                  _buildSectionHeader("NOTIFICATIONS"),
                  _buildNotificationsCard(),
                  const SizedBox(height: 24),

                  // Contact us
                  _buildSectionHeader("CONTACT US"),
                  _buildContactCard(),
                  const SizedBox(height: 24),

                  // Community
                  _buildSectionHeader("COMMUNITY"),
                  _buildCommunityCard(),
                  const SizedBox(height: 24),

                  // Legal
                  _buildSectionHeader("LEGAL"),
                  _buildLegalCard(),
                  const SizedBox(height: 24),

                  // Account
                  _buildSectionHeader("ACCOUNT"),
                  _buildAccountCard(),
                  const SizedBox(height: 32),

                  // Save Button
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size(double.infinity, 54),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      elevation: 2,
                    ),
                    onPressed: isSaving ? null : saveSettings,
                    child: isSaving
                        ? CircularProgressIndicator(color: AppColors.onCta(context))
                        : const Text("Save Preferences", style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  ),
                  const SizedBox(height: 20),
                  Center(
                    child: Text(
                      "SparkMate · Version ${AppInfo.version} (${AppInfo.build})",
                      style: TextStyle(fontSize: 12, color: AppColors.textTertiary(context)),
                    ),
                  ),
                  const SizedBox(height: 32),
                ],
              ),
            ),
    );
  }

Widget _buildSectionHeader(String title) {
  return Padding(
    padding: const EdgeInsets.only(left: 8, bottom: 8),
    child: Text(
      title,
      style: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.bold,
        color: AppColors.textSecondary(context),
        letterSpacing: 1.2,
      ),
    ),
  );
}
  Widget _buildPlanCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: isPremium
            ? AppColors.brandGradient
            : LinearGradient(
                colors: [AppColors.surfaceAlt(context), AppColors.divider(context)],
              ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: isPremium
            ? [
                BoxShadow(
                  color: AppColors.themePrimary(context).withValues(alpha: 0.3),
                  blurRadius: 15,
                  offset: const Offset(0, 5),
                )
              ]
            : [],
      ),
      child: Row(
        children: [
          Icon(
            isPremium ? Icons.diamond : Icons.workspace_premium,
            color: isPremium ? AppColors.lightSurface : AppColors.textSecondary(context),
            size: 40,
          ).animate(onPlay: (c) => c.repeat(reverse: true)).scale(
                begin: const Offset(0.9, 0.9),
                end: const Offset(1.1, 1.1),
                duration: 1000.ms,
              ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isPremium ? "SparkMate Premium Member" : "SparkMate Free Plan",
                  style: TextStyle(
                    color: isPremium ? AppColors.lightSurface : AppColors.textPrimary(context),
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  isPremium
                      ? "${SwipeLimitService.premiumSwipeLimit} swipes a day • See who liked you • VIP badges active"
                      : "${SwipeLimitService.freeSwipeLimit} free swipes a day. Upgrade for ${SwipeLimitService.premiumSwipeLimit}.",
                  style: TextStyle(
                    color: isPremium ? AppColors.lightSurface.withValues(alpha: 0.7) : AppColors.textSecondary(context),
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPreferencesCard() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.surface(context),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 10,
            offset: const Offset(0, 4),
          )
        ],
      ),
      child: Column(
        children: [
          // Interested In
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                "Interested In",
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: AppColors.textPrimary(context)),
              ),
              InkWell(
                borderRadius: BorderRadius.circular(999),
                onTap: _pickInterestedIn,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceAlt(context),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(selectedInterestedIn,
                          style: TextStyle(fontWeight: FontWeight.w600, color: AppColors.textPrimary(context))),
                      const SizedBox(width: 2),
                      Icon(Icons.keyboard_arrow_down_rounded, size: 20, color: AppColors.textSecondary(context)),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const Divider(),

          // Max distance slider
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      "Maximum Distance",
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: AppColors.textPrimary(context)),
                    ),
                    Text(
                      maxDistance >= _distMax ? "Anywhere" : "${maxDistance.toInt()} km",
                      style: TextStyle(fontWeight: FontWeight.bold, color: AppColors.themePrimary(context)),
                    ),
                  ],
                ),
                Slider(
                  value: maxDistance,
                  min: _distMin,
                  max: _distMax,
                  divisions: 29,
                  activeColor: AppColors.themePrimary(context),
                  inactiveColor: AppColors.themePrimaryLight(context),
                  onChanged: (val) => setState(() => maxDistance = val),
                ),
              ],
            ),
          ),
          const Divider(),

          // Age Range Slider
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      "Age Range",
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: AppColors.textPrimary(context)),
                    ),
                    Text(
                      "${minAge.toInt()} - ${maxAge.toInt()}",
                      style: TextStyle(fontWeight: FontWeight.bold, color: AppColors.themePrimary(context)),
                    ),
                  ],
                ),
                RangeSlider(
                  values: RangeValues(minAge, maxAge),
                  min: 18,
                  max: 80,
                  divisions: 62,
                  activeColor: AppColors.themePrimary(context),
                  inactiveColor: AppColors.themePrimaryLight(context),
                  onChanged: (val) {
                    setState(() {
                      minAge = val.start;
                      maxAge = val.end;
                    });
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // Advanced filters UI helper removed

  Widget _buildNotificationsCard() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.surface(context),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 10,
            offset: const Offset(0, 4),
          )
        ],
      ),
      child: Column(
        children: [
          _buildToggleRow("New Matches", pushNewMatches, (val) => setState(() => pushNewMatches = val)),
          const Divider(),
          _buildToggleRow("New Messages", pushNewMessages, (val) => setState(() => pushNewMessages = val)),
          const Divider(),
          _buildToggleRow("Profile Likes", pushProfileLikes, (val) => setState(() => pushProfileLikes = val)),
        ],
      ),
    );
  }

  Widget _buildAppSettingsCard(BuildContext context) {
    final themeProvider = Provider.of<ThemeProvider>(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.surface(context),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 4),
          )
        ],
      ),
      child: Column(
        children: [
          _buildToggleRow(
            "Dark Mode 🌙", 
            themeProvider.isDarkMode, 
            (val) => themeProvider.toggleTheme()
          ),
        ],
      ),
    );
  }

  Widget _buildToggleRow(String label, bool value, Function(bool) onChanged) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: AppColors.textPrimary(context))),
          Switch(
            value: value,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }

  // Developer panel UI helper removed

  Widget _buildLegalCard() {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface(context),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 10,
            offset: const Offset(0, 4),
          )
        ],
      ),
      child: Column(
        children: [
          _buildLegalRow(
            icon: Icons.description_outlined,
            label: "Terms & Conditions",
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const TermsScreen()),
            ),
          ),
          const Divider(height: 1),
          _buildLegalRow(
            icon: Icons.privacy_tip_outlined,
            label: "Privacy Policy",
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const PrivacyPolicyScreen()),
            ),
          ),
          const Divider(height: 1),
          _buildLegalRow(
            icon: Icons.child_care_outlined,
            label: "Child Safety Standards",
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const ChildSafetyScreen()),
            ),
          ),
        ],
      ),
    );
  }

  BoxDecoration _cardBox() => BoxDecoration(
        color: AppColors.surface(context),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 10,
            offset: const Offset(0, 4),
          )
        ],
      );

  Widget _buildContactCard() {
    return Container(
      decoration: _cardBox(),
      child: Column(
        children: [
          _buildLegalRow(
            icon: Icons.rate_review_outlined,
            label: "Feedback",
            subtitle: "Safety concerns, bugs, ideas and more",
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const FeedbackScreen()),
            ),
          ),
          const Divider(height: 1),
          _buildLegalRow(
            icon: Icons.support_agent_outlined,
            label: "Help & support",
            subtitle: "User guide, FAQs, billing and troubleshooting",
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const HelpSupportScreen()),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCommunityCard() {
    return Container(
      decoration: _cardBox(),
      child: _buildLegalRow(
        icon: Icons.camera_alt_outlined,
        label: "Instagram",
        subtitle: "Follow SparkMate for news and dating tips",
        trailing: Icon(Icons.open_in_new_rounded, size: 18, color: AppColors.textSecondary(context)),
        onTap: _openInstagram,
      ),
    );
  }

  Future<void> _openInstagram() async {
    final messenger = ScaffoldMessenger.of(context);
    final ok = await launchUrl(Uri.parse(AppInfo.instagramUrl), mode: LaunchMode.externalApplication)
        .catchError((_) => false);
    if (!ok) {
      messenger.showSnackBar(const SnackBar(content: Text("Couldn't open Instagram.")));
    }
  }

  /// A polished bottom sheet for choosing who shows up in Discover.
  Future<void> _pickInterestedIn() async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => _InterestedInSheet(current: selectedInterestedIn),
    );
    if (picked != null && mounted) setState(() => selectedInterestedIn = picked);
  }

  Widget _buildAccountCard() {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface(context),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          _buildLegalRow(
            icon: Icons.logout_rounded,
            label: "Log out",
            trailing: const SizedBox.shrink(),
            onTap: () => logOut(context),
          ),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.delete_outline_rounded, color: AppColors.error, size: 22),
            title: const Text("Delete account",
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: AppColors.error)),
            trailing: Icon(Icons.chevron_right, color: AppColors.textSecondary(context)),
            onTap: () => confirmDeleteAccount(context),
          ),
        ],
      ),
    );
  }

  Widget _buildLegalRow({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    Widget? trailing,
    String? subtitle,
  }) {
    return ListTile(
      leading: Icon(icon, color: AppColors.textPrimary(context), size: 22),
      title: Text(label, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500)),
      subtitle: subtitle == null
          ? null
          : Text(subtitle, style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary(context))),
      trailing: trailing ?? Icon(Icons.chevron_right, color: AppColors.textSecondary(context)),
      onTap: onTap,
    );
  }
}

/// Asks for confirmation, signs out everywhere and returns to the login screen.
Future<void> logOut(BuildContext context) async {
  final sure = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text("Log out?"),
      content: const Text("You can log back in any time."),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: Text("Cancel", style: TextStyle(color: AppColors.textSecondary(dialogContext))),
        ),
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: Text("Log out", style: TextStyle(color: AppColors.textPrimary(dialogContext))),
        ),
      ],
    ),
  );
  if (sure != true || !context.mounted) return;
  final navigator = Navigator.of(context);
  await AuthService().signOut();
  navigator.popUntil((route) => route.isFirst);
}


class _InterestedInSheet extends StatefulWidget {
  const _InterestedInSheet({required this.current});
  final String current;

  @override
  State<_InterestedInSheet> createState() => _InterestedInSheetState();
}

class _InterestedInSheetState extends State<_InterestedInSheet> {
  static const _options = <(String value, IconData icon, String hint)>[
    ("Everyone", Icons.all_inclusive_rounded, "Show me everyone"),
    ("Men", Icons.male_rounded, "Show me men"),
    ("Women", Icons.female_rounded, "Show me women"),
    ("Non-binary people", Icons.transgender_rounded, "Show me non-binary people"),
  ];
  late String _selected = widget.current;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Container(
        margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
        decoration: BoxDecoration(
          color: AppColors.surface(context),
          borderRadius: BorderRadius.circular(28),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.divider(context),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Text("Who would you like to meet?", style: AppType.serif(context, size: 25)),
            const SizedBox(height: 6),
            Text("We'll show you people who match. You can change this any time.",
                style: AppType.sans(context, size: 13.5, color: AppColors.textSecondary(context))),
            const SizedBox(height: 18),
            for (final o in _options) ...[
              _option(o.$1, o.$2, o.$3),
              const SizedBox(height: 10),
            ],
            const SizedBox(height: 6),
            SizedBox(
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
                child: Text("Done",
                    style: AppType.sans(context, size: 16, weight: FontWeight.w700, color: AppColors.onCta(context))),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _option(String value, IconData icon, String hint) {
    final on = value == _selected;
    return GestureDetector(
      onTap: () => setState(() => _selected = value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        decoration: BoxDecoration(
          color: on ? AppColors.textPrimary(context) : AppColors.surfaceAlt(context),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: on ? AppColors.textPrimary(context) : AppColors.divider(context)),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: on
                    ? AppColors.background(context).withValues(alpha: 0.15)
                    : AppColors.surface(context),
              ),
              child: Icon(icon, size: 20, color: on ? AppColors.background(context) : AppColors.textPrimary(context)),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(value,
                      style: AppType.sans(context,
                          size: 15.5,
                          weight: FontWeight.w600,
                          color: on ? AppColors.background(context) : AppColors.textPrimary(context))),
                  const SizedBox(height: 2),
                  Text(hint,
                      style: AppType.sans(context,
                          size: 12.5,
                          color: on
                              ? AppColors.background(context).withValues(alpha: 0.7)
                              : AppColors.textSecondary(context))),
                ],
              ),
            ),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: Icon(
                on ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                key: ValueKey(on),
                size: 22,
                color: on ? AppColors.background(context) : AppColors.textTertiary(context),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
