import 'package:flutter/material.dart';
import 'package:sparkmate/theme/app_colors.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:sparkmate/screens/terms_screen.dart';
import 'package:sparkmate/screens/privacy_policy_screen.dart';
import 'package:sparkmate/services/revenue_cat_service.dart';
import 'package:provider/provider.dart';
import 'package:sparkmate/providers/theme_provider.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final currentUser = FirebaseAuth.instance.currentUser!;
  bool isLoading = true;
  bool isSaving = false;

  // Filter state
  String selectedInterestedIn = "Everyone";
  double minAge = 18;
  double maxAge = 60;
  double maxDistance = 50; // in km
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
          maxDistance = (filters["maxDistance"] ?? 50).toDouble();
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
          .update({
        "filters": {
          "interestedIn": selectedInterestedIn,
          "minAge": minAge.toInt(),
          "maxAge": maxAge.toInt(),
          "maxDistance": maxDistance.toInt(),
          "passportLocation": passportLocation,
          "minHeight": minHeight.toInt(),
        },
        "settings": {
          "pushNewMatches": pushNewMatches,
          "pushNewMessages": pushNewMessages,
          "pushProfileLikes": pushProfileLikes,
          "isLocationHidden": isLocationHidden,
        }
      });

      setState(() => isSaving = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text("Settings saved successfully! ✅"),
            backgroundColor: AppColors.themePrimary(context),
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
          "Settings ⚙️",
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

                  // Legal & About
                  _buildSectionHeader("LEGAL & ABOUT"),
                  _buildLegalCard(),
                  const SizedBox(height: 32),

                  // Save Button
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.themePrimary(context),
                      minimumSize: const Size(double.infinity, 54),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      elevation: 2,
                    ),
                    onPressed: isSaving ? null : saveSettings,
                    child: isSaving
                        ? CircularProgressIndicator(color: AppColors.surface(context))
                        : const Text("Save Preferences", style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  ),
                  const SizedBox(height: 40),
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
                  color: AppColors.themePrimary(context).withOpacity(0.3),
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
                      ? "💎 Unlimited swipes • See who liked you • VIP badges active"
                      : "⚡ Capped at 10 free swipes/day. Upgrade to unlock all.",
                  style: TextStyle(
                    color: isPremium ? AppColors.lightSurface.withOpacity(0.7) : AppColors.textSecondary(context),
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
            color: Colors.black.withOpacity(0.02),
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
              DropdownButton<String>(
                value: selectedInterestedIn,
                underline: const SizedBox(),
                items: ["Everyone", "Men", "Women", "Non-binary people"].map((gender) {
                  return DropdownMenuItem(value: gender, child: Text(gender));
                }).toList(),
                onChanged: (val) {
                  if (val != null) setState(() => selectedInterestedIn = val);
                },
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
                      "${maxDistance.toInt()} km",
                      style: TextStyle(fontWeight: FontWeight.bold, color: AppColors.themePrimary(context)),
                    ),
                  ],
                ),
                Slider(
                  value: maxDistance,
                  min: 5,
                  max: 100,
                  divisions: 19,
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
            color: Colors.black.withOpacity(0.02),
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
            color: Colors.black.withOpacity(0.04),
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
            activeThumbColor: AppColors.themePrimary(context),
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
            icon: Icons.restore,
            label: "Restore Purchases",
            onTap: () async {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: const Text("Restoring purchases..."),
                  backgroundColor: AppColors.themePrimary(context),
                ),
              );
              final restored = await RevenueCatService.restorePurchases();
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(restored
                        ? "Premium restored successfully! ✅"
                        : "No previous purchases found."),
                    backgroundColor: restored ? AppColors.success : AppColors.textSecondary(context),
                  ),
                );
                if (restored) setState(() => isPremium = true);
              }
            },
          ),
          const Divider(height: 1),
          _buildLegalRow(
            icon: Icons.info_outline,
            label: "App Version",
            trailing: Text("1.0.0", style: TextStyle(color: AppColors.textSecondary(context), fontSize: 14)),
            onTap: () {},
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
  }) {
    return ListTile(
      leading: Icon(icon, color: AppColors.themePrimary(context), size: 22),
      title: Text(label, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500)),
      trailing: trailing ?? Icon(Icons.chevron_right, color: AppColors.textSecondary(context)),
      onTap: onTap,
    );
  }
}
