import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sparkmate/services/backend.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:sparkmate/data/profile_options.dart';
import 'package:sparkmate/services/location_service.dart';
import 'package:sparkmate/screens/photo_manager_screen.dart';
import 'package:sparkmate/theme/app_colors.dart';
import 'package:sparkmate/theme/app_type.dart';
import 'package:sparkmate/widgets/spark_ui.dart';

class ProfileEditScreen extends StatefulWidget {
  const ProfileEditScreen({super.key});

  @override
  State<ProfileEditScreen> createState() => _ProfileEditScreenState();
}

class _ProfileEditScreenState extends State<ProfileEditScreen> {
  final nameController = TextEditingController();
  final bioController = TextEditingController();
  final ageController = TextEditingController();
  final locationController = TextEditingController();
  final educationController = TextEditingController();
  final occupationController = TextEditingController();

  String? selectedGender;
  bool isLoading = false;
  bool isSaving = false;
  List<String> selectedInterests = [];
  List<String> selectedHobbies = [];
  double? latitude;
  double? longitude;
  List<Map<String, dynamic>> userPrompts = [];
  List<String> userPhotos = [];

  // Profile details (same values as profile setup).
  String lookingFor = "";
  int heightCm = 0;
  String educationLevel = "";
  String religion = "";
  String motherTongue = "";
  List<String> languages = [];
  String smoking = "";
  String drinking = "";
  String workout = "";
  String diet = "";
  String familyPlans = "";
  List<String> personality = [];

  final List<String> availablePrompts = [
    "A shower thought I recently had...",
    "I geek out on...",
    "My most controversial opinion is...",
    "Two truths and a lie...",
    "The way to win me over is...",
    "I'm looking for someone who...",
    "A random fact I love is...",
    "My ideal Sunday looks like...",
    "We'll get along if...",
  ];

  final List<String> genderOptions = ["Man", "Woman", "Non-binary", "Other"];

  final List<String> allInterests = [
    "🎨 Art", "✍️ Writing", "🍜 Foodie", "⛺ Camping",
    "🏙️ City breaks", "🎵 Music", "📚 Reading", "🏋️ Fitness",
    "✈️ Travel", "🎮 Gaming", "🐾 Pets", "🍳 Cooking",
    "📸 Photography", "🧘 Yoga", "🎬 Movies", "🌿 Nature",
    "🏏 Cricket", "⚽ Football", "🎧 Podcasts", "☕ Coffee",
  ];

  final List<String> allHobbies = [
    "🎸 Guitar", "👗 Fashion", "🍷 Wine tasting", "💃 Dancing",
    "🎤 Karaoke", "🏄 Surfing", "🎭 Theater", "🧩 Puzzles",
    "🔭 Astronomy", "🪴 Gardening", "🛹 Skateboarding", "🚲 Cycling",
    "🏍️ Biking", "🥾 Trekking", "♟️ Chess", "🎨 Painting",
  ];

  @override
  void initState() {
    super.initState();
    loadProfile();
  }

  @override
  void dispose() {
    for (final c in [
      nameController, bioController, ageController, locationController,
      educationController, occupationController,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> loadProfile() async {
    final uid = FirebaseAuth.instance.currentUser!.uid;
    final doc = await FirebaseFirestore.instance.collection("users").doc(uid).get();
    final data = doc.data();
    if (data == null || !mounted) return;

    String pick(String v, List<ProfileOption> opts) => opts.any((o) => o.value == v) ? v : "";

    setState(() {
      nameController.text = data["name"] ?? "";
      bioController.text = data["bio"] ?? "";
      ageController.text = data["age"]?.toString() ?? "";
      locationController.text = data["location"] ?? "";
      educationController.text = data["education"] ?? "";
      occupationController.text = data["occupation"] ?? "";
      latitude = (data["latitude"] as num?)?.toDouble();
      longitude = (data["longitude"] as num?)?.toDouble();

      final mappedGender = _mapGender(data["gender"] ?? "");
      selectedGender = genderOptions.contains(mappedGender) ? mappedGender : null;

      lookingFor = ProfileOptions.str(data, "lookingFor");
      heightCm = ProfileOptions.heightCm(data["height"]);
      educationLevel = pick(ProfileOptions.str(data, "educationLevel"), ProfileOptions.educationLevels);
      religion = ProfileOptions.str(data, "religion");
      motherTongue = ProfileOptions.str(data, "motherTongue");
      languages = ProfileOptions.list(data, "languages").where((l) => l != motherTongue).toList();
      smoking = pick(ProfileOptions.smokingValue(data), ProfileOptions.smoking);
      drinking = pick(ProfileOptions.drinkingValue(data), ProfileOptions.drinking);
      workout = pick(ProfileOptions.workoutValue(data), ProfileOptions.workout);
      diet = pick(ProfileOptions.str(data, "diet"), ProfileOptions.diet);
      familyPlans = pick(ProfileOptions.str(data, "familyPlans"), ProfileOptions.familyPlans);
      personality = ProfileOptions.list(data, "personality");

      selectedInterests = List<String>.from(data["interests"] ?? []);
      selectedHobbies = List<String>.from(data["hobbies"] ?? []);
      if (data["prompts"] != null) {
        userPrompts = List<Map<String, dynamic>>.from(data["prompts"]);
      }

      final List<String> list = List<String>.from(data['photos'] ?? []);
      final String? main = data['photoUrl'] as String?;
      if (main != null && main.isNotEmpty && !list.contains(main)) list.insert(0, main);
      userPhotos = list;
    });
  }

  // Map old values to new ones
  String _mapGender(String gender) {
    switch (gender.toLowerCase()) {
      case "male":
      case "man":
        return "Man";
      case "female":
      case "woman":
        return "Woman";
      default:
        return gender;
    }
  }

  Future<void> saveProfile() async {
    if (nameController.text.trim().length < 2) {
      _toast("Please enter your name");
      return;
    }
    setState(() => isSaving = true);
    final uid = FirebaseAuth.instance.currentUser!.uid;
    try {
      await FirebaseFirestore.instance.collection("users").doc(uid).update({
        "name": nameController.text.trim(),
        "bio": bioController.text.trim(),
        "gender": selectedGender ?? "",
        "location": locationController.text.trim(),
        "latitude": Backend.coarse(latitude),
        "longitude": Backend.coarse(longitude),
        if (heightCm > 0) "height": heightCm,
        "education": educationController.text.trim(),
        "educationLevel": educationLevel,
        "occupation": occupationController.text.trim(),
        "lookingFor": lookingFor,
        "religion": religion,
        "motherTongue": motherTongue,
        "languages": [if (motherTongue.isNotEmpty) motherTongue, ...languages],
        "smoking": smoking,
        "drinking": drinking,
        "workout": workout,
        "diet": diet,
        "familyPlans": familyPlans,
        "personality": personality,
        "interests": selectedInterests,
        "hobbies": selectedHobbies,
        "prompts": userPrompts,
      });
      if (!mounted) return;
      setState(() => isSaving = false);
      _toast("Profile updated");
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      setState(() => isSaving = false);
      _toast("Couldn't save: $e");
    }
  }

  void _toast(String msg) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg)));
  }

  // ── Pickers ───────────────────────────────────────────────────────────

  Future<void> _sheet(String title, Widget Function(StateSetter setSheet) body) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.background(context),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.85),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(22, 12, 22, 22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                          color: AppColors.divider(context), borderRadius: BorderRadius.circular(4)),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(title, style: AppType.serif(context, size: 26)),
                  const SizedBox(height: 18),
                  body(setSheet),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _pickOne(String title, List<ProfileOption> options, String current, ValueChanged<String> onPick) {
    _sheet(
      title,
      (_) => SparkChoiceWrap(
        options: options.map((o) => o.value).toList(),
        emojis: {for (final o in options) o.value: o.emoji},
        isSelected: (o) => o == current,
        onTap: (o) {
          setState(() => onPick(o));
          Navigator.pop(context);
        },
      ),
    );
  }

  void _pickHeight() {
    var value = heightCm > 0 ? heightCm : 170;
    _sheet("Height", (setSheet) {
      final inches = (value / 2.54).round();
      return Column(
        children: [
          Text("${inches ~/ 12}′ ${inches % 12}″", style: AppType.serif(context, size: 44)),
          Text("$value cm", style: AppType.sans(context, size: 14, color: AppColors.textSecondary(context))),
          Slider(
            value: value.toDouble(),
            min: ProfileOptions.minHeightCm.toDouble(),
            max: ProfileOptions.maxHeightCm.toDouble(),
            divisions: ProfileOptions.maxHeightCm - ProfileOptions.minHeightCm,
            activeColor: AppColors.cta(context),
            inactiveColor: AppColors.surfaceAlt(context),
            onChanged: (v) {
              HapticFeedback.selectionClick();
              setSheet(() => value = v.round());
            },
          ),
          const SizedBox(height: 8),
          _sheetDone(() => setState(() => heightCm = value)),
        ],
      );
    });
  }

  void _pickLanguages() {
    var mother = motherTongue;
    final others = {...languages};
    _sheet("Languages", (setSheet) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text("MOTHER TONGUE", style: AppType.eyebrow(context)),
          const SizedBox(height: 10),
          SparkChoiceWrap(
            options: ProfileOptions.languages,
            dense: true,
            isSelected: (l) => l == mother,
            onTap: (l) => setSheet(() {
              mother = l;
              others.remove(l);
            }),
          ),
          const SizedBox(height: 22),
          Text("ALSO SPEAK", style: AppType.eyebrow(context)),
          const SizedBox(height: 10),
          SparkChoiceWrap(
            options: ProfileOptions.languages.where((l) => l != mother).toList(),
            dense: true,
            isSelected: others.contains,
            onTap: (l) => setSheet(() => others.contains(l) ? others.remove(l) : others.add(l)),
          ),
          const SizedBox(height: 20),
          _sheetDone(() => setState(() {
                motherTongue = mother;
                languages = others.toList();
              })),
        ],
      );
    });
  }

  void _pickPersonality() {
    final picked = [...personality];
    _sheet("Personality", (setSheet) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text("Pick up to 4", style: AppType.sans(context, size: 13.5, color: AppColors.textSecondary(context))),
          const SizedBox(height: 14),
          SparkChoiceWrap(
            options: ProfileOptions.personality.map((o) => o.value).toList(),
            emojis: {for (final o in ProfileOptions.personality) o.value: o.emoji},
            isSelected: picked.contains,
            onTap: (p) => setSheet(() {
              if (picked.contains(p)) {
                picked.remove(p);
              } else if (picked.length < 4) {
                picked.add(p);
              }
            }),
          ),
          const SizedBox(height: 20),
          _sheetDone(() => setState(() => personality = picked)),
        ],
      );
    });
  }

  Widget _sheetDone(VoidCallback apply) {
    return SizedBox(
      width: double.infinity,
      height: 52,
      child: FilledButton(
        onPressed: () {
          apply();
          Navigator.pop(context);
        },
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.cta(context),
          foregroundColor: AppColors.onCta(context),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
        child: const Text("Done"),
      ),
    );
  }

  // ── Build ─────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final langs = [if (motherTongue.isNotEmpty) motherTongue, ...languages];
    return Scaffold(
      backgroundColor: AppColors.background(context),
      appBar: AppBar(
        title: Text("Edit profile", style: AppType.serif(context, size: 24, italic: true)),
        backgroundColor: AppColors.background(context),
        foregroundColor: AppColors.textPrimary(context),
        elevation: 0,
        actions: [
          TextButton(
            onPressed: isSaving ? null : saveProfile,
            child: isSaving
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : Text("Save",
                    style: AppType.sans(context, size: 15.5, weight: FontWeight.w700)),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildPhotoStrip(),
            const SizedBox(height: 28),
            _eyebrow("About you"),
            _buildField("Name", nameController),
            const SizedBox(height: 14),
            // Age comes from the birthday given at signup, so it can't be edited.
            _buildField("Age", ageController,
                readOnly: true, helper: "Based on your birthday. Updates automatically."),
            const SizedBox(height: 14),
            _buildLocationField(),
            const SizedBox(height: 14),
            _buildDropdown("Gender", selectedGender, genderOptions, (v) => setState(() => selectedGender = v)),
            const SizedBox(height: 14),
            _buildField("Bio", bioController, maxLines: 4),
            const SizedBox(height: 28),

            _eyebrow("Relationship"),
            _detailGroup([
              _detailRow(Icons.favorite_outline_rounded, "Looking for", lookingFor,
                  () => _pickOne("What brings you here?", ProfileOptions.goals, lookingFor, (v) => lookingFor = v)),
              _detailRow(Icons.child_friendly_outlined, "Family plans", familyPlans,
                  () => _pickOne("Family plans", ProfileOptions.familyPlans, familyPlans, (v) => familyPlans = v)),
            ]),
            const SizedBox(height: 28),

            _eyebrow("Basics"),
            _detailGroup([
              _detailRow(Icons.straighten_rounded, "Height", ProfileOptions.formatHeight(heightCm), _pickHeight),
              _detailRow(Icons.school_outlined, "Education", educationLevel,
                  () => _pickOne("Highest education", ProfileOptions.educationLevels, educationLevel,
                      (v) => educationLevel = v)),
              _detailRow(Icons.self_improvement_rounded, "Religion", religion,
                  () => _pickOne("Religion", ProfileOptions.religions, religion, (v) => religion = v)),
              _detailRow(Icons.translate_rounded, "Languages", langs.join(", "), _pickLanguages),
            ]),
            const SizedBox(height: 14),
            _buildField("College or university (optional)", educationController),
            const SizedBox(height: 14),
            _buildField("Job title (optional)", occupationController),
            const SizedBox(height: 28),

            _eyebrow("Lifestyle"),
            _detailGroup([
              _detailRow(Icons.smoke_free_rounded, "Smoking", smoking,
                  () => _pickOne("Do you smoke?", ProfileOptions.smoking, smoking, (v) => smoking = v)),
              _detailRow(Icons.local_bar_outlined, "Drinking", drinking,
                  () => _pickOne("Do you drink?", ProfileOptions.drinking, drinking, (v) => drinking = v)),
              _detailRow(Icons.fitness_center_rounded, "Workout", workout,
                  () => _pickOne("How often do you work out?", ProfileOptions.workout, workout, (v) => workout = v)),
              _detailRow(Icons.restaurant_rounded, "Diet", diet,
                  () => _pickOne("What do you eat?", ProfileOptions.diet, diet, (v) => diet = v)),
              _detailRow(Icons.emoji_emotions_outlined, "Personality", personality.join(", "), _pickPersonality),
            ]),
            const SizedBox(height: 28),

            _eyebrow("Interests · up to 6"),
            _chipPicker(allInterests, selectedInterests),
            const SizedBox(height: 28),
            _eyebrow("Hobbies · up to 6"),
            _chipPicker(allHobbies, selectedHobbies),
            const SizedBox(height: 32),
            _buildPromptsSection(),
            const SizedBox(height: 32),
            SizedBox(
              width: double.infinity,
              height: 56,
              child: FilledButton(
                onPressed: isSaving ? null : saveProfile,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.cta(context),
                  foregroundColor: AppColors.onCta(context),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                ),
                child: isSaving
                    ? SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2.4, color: AppColors.onCta(context)))
                    : const Text("Save changes", style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _eyebrow(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 12, left: 2),
        child: Text(text.toUpperCase(), style: AppType.eyebrow(context)),
      );

  Widget _detailGroup(List<Widget> rows) {
    return SparkCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) Divider(height: 1, indent: 52, color: AppColors.divider(context)),
            rows[i],
          ],
        ],
      ),
    );
  }

  Widget _detailRow(IconData icon, String label, String value, VoidCallback onTap) {
    final empty = value.trim().isEmpty;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
        child: Row(
          children: [
            Icon(icon, size: 21, color: AppColors.textSecondary(context)),
            const SizedBox(width: 15),
            Text(label, style: AppType.sans(context, size: 15, weight: FontWeight.w500)),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                empty ? "Add" : value,
                textAlign: TextAlign.right,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppType.sans(context,
                    size: 14,
                    weight: empty ? FontWeight.w600 : FontWeight.w400,
                    color: empty ? AppColors.textPrimary(context) : AppColors.textSecondary(context)),
              ),
            ),
            const SizedBox(width: 4),
            Icon(Icons.chevron_right_rounded, size: 20, color: AppColors.textTertiary(context)),
          ],
        ),
      ),
    );
  }

  Widget _chipPicker(List<String> options, List<String> selected) {
    return SparkChoiceWrap(
      options: options,
      dense: true,
      isSelected: selected.contains,
      onTap: (o) => setState(() {
        if (selected.contains(o)) {
          selected.remove(o);
        } else if (selected.length < 6) {
          selected.add(o);
        } else {
          _toast("You can pick up to 6");
        }
      }),
    );
  }

  Widget _buildPhotoStrip() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text("Profile Photos", style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            GestureDetector(
              onTap: () async {
                await Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const PhotoManagerScreen()),
                );
                loadProfile();
              },
              child: Text(
                'Manage Photos →',
                style: TextStyle(
                    color: AppColors.themePrimary(context),
                    fontWeight: FontWeight.w600,
                    fontSize: 13),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (userPhotos.isEmpty)
          GestureDetector(
            onTap: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const PhotoManagerScreen()),
              );
              loadProfile();
            },
            child: Container(
              height: 90,
              decoration: BoxDecoration(
                color: AppColors.themePrimaryLight(context),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.themePrimary(context).withValues(alpha: 0.4)),
              ),
              child: Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.add_a_photo_outlined, color: AppColors.themePrimary(context), size: 28),
                    const SizedBox(height: 6),
                    Text('Add photos to get more matches!',
                        style: TextStyle(
                            color: AppColors.themePrimary(context),
                            fontWeight: FontWeight.w600,
                            fontSize: 12)),
                  ],
                ),
              ),
            ),
          )
        else
          SizedBox(
            height: 90,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              itemCount: userPhotos.length < 6 ? userPhotos.length + 1 : 6,
              itemBuilder: (context, i) {
                if (i == userPhotos.length && userPhotos.length < 6) {
                  return GestureDetector(
                    onTap: () async {
                      await Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const PhotoManagerScreen()),
                      );
                      loadProfile();
                    },
                    child: Container(
                      width: 70,
                      margin: const EdgeInsets.only(left: 8),
                      decoration: BoxDecoration(
                        color: AppColors.themePrimaryLight(context),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.themePrimary(context).withValues(alpha: 0.4)),
                      ),
                      child: Icon(Icons.add, color: AppColors.themePrimary(context), size: 26),
                    ),
                  );
                }
                return GestureDetector(
                  onTap: () async {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const PhotoManagerScreen()),
                    );
                    loadProfile();
                  },
                  child: Container(
                    width: 70,
                    margin: EdgeInsets.only(right: i == userPhotos.length - 1 ? 0 : 8, left: i == 0 ? 0 : 8),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceAlt(context),
                      borderRadius: BorderRadius.circular(12),
                      image: DecorationImage(
                        image: NetworkImage(userPhotos[i]),
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }

  Widget _buildLocationField() {
    return TextField(
      controller: locationController,
      decoration: InputDecoration(
        labelText: "Location",
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: AppColors.themePrimary(context), width: 2),
        ),
        suffixIcon: IconButton(
          icon: Icon(Icons.my_location, color: AppColors.themePrimary(context)),
          onPressed: () async {
            setState(() => isLoading = true);
            final pos = await LocationService.getCurrentPosition();
            if (pos != null) {
              final city = await LocationService.getCityName(pos);
              if (mounted) {
                setState(() {
                  locationController.text = city ?? "Unknown";
                  latitude = pos.latitude;
                  longitude = pos.longitude;
                  isLoading = false;
                });
              }
            } else {
              if (mounted) {
                setState(() => isLoading = false);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text("Failed to get location.")),
                );
              }
            }
          },
        ),
      ),
    );
  }

  Widget _buildField(String label, TextEditingController ctrl,
      {TextInputType type = TextInputType.text,
      int maxLines = 1,
      bool readOnly = false,
      String? helper}) {
    return TextField(
      controller: ctrl,
      keyboardType: type,
      maxLines: maxLines,
      readOnly: readOnly,
      enableInteractiveSelection: !readOnly,
      decoration: InputDecoration(
        labelText: label,
        helperText: helper,
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12)),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide:
              BorderSide(color: AppColors.themePrimary(context), width: 2),
        ),
      ),
    );
  }

  Widget _buildDropdown(String label, String? value,
      List<String> options, Function(String?) onChanged) {
    return DropdownButtonFormField<String>(
      initialValue: value,
      decoration: InputDecoration(
        labelText: label,
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12)),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide:
              BorderSide(color: AppColors.themePrimary(context), width: 2),
        ),
      ),
      items: options
          .map((o) => DropdownMenuItem(value: o, child: Text(o)))
          .toList(),
      onChanged: onChanged,
    );
  }

  Widget _buildPromptsSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text("Profile Prompts",
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            if (userPrompts.length < 3)
              TextButton.icon(
                onPressed: () => _editPrompt(-1),
                icon: const Icon(Icons.add, size: 16),
                label: const Text("Add"),
                style: TextButton.styleFrom(foregroundColor: AppColors.themePrimary(context)),
              ),
          ],
        ),
        const SizedBox(height: 4),
        Text("Add up to 3 prompts to show your personality.",
            style: TextStyle(color: AppColors.textSecondary(context), fontSize: 13)),
        const SizedBox(height: 12),
        if (userPrompts.isEmpty)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.surfaceAlt(context),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.divider(context), style: BorderStyle.solid),
            ),
            child: Center(
              child: Text("No prompts added yet.", style: TextStyle(color: AppColors.textTertiary(context))),
            ),
          )
        else
          ...userPrompts.asMap().entries.map((entry) {
            final idx = entry.key;
            final prompt = entry.value;
            return GestureDetector(
              onTap: () => _editPrompt(idx),
              child: Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.surface(context),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.themePrimary(context).withValues(alpha: 0.3)),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.02),
                      blurRadius: 4,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            prompt["question"] ?? "",
                            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppColors.textSecondary(context)),
                          ),
                        ),
                        Icon(Icons.edit, size: 14, color: AppColors.textTertiary(context)),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      prompt["answer"] ?? "",
                      style: TextStyle(fontSize: 15, color: AppColors.textPrimary(context)),
                    ),
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }

  void _editPrompt(int index) {
    String selectedQ = index >= 0 ? userPrompts[index]["question"] : availablePrompts.first;
    final answerCtrl = TextEditingController(text: index >= 0 ? userPrompts[index]["answer"] : "");

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) {
        return StatefulBuilder(builder: (context, setSheetState) {
          return Padding(
            padding: EdgeInsets.only(
                bottom: MediaQuery.of(ctx).viewInsets.bottom, left: 24, right: 24, top: 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(index >= 0 ? "Edit Prompt" : "New Prompt",
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  initialValue: availablePrompts.contains(selectedQ) ? selectedQ : availablePrompts.first,
                  isExpanded: true,
                  decoration: InputDecoration(
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16),
                  ),
                  items: availablePrompts.map((q) => DropdownMenuItem(value: q, child: Text(q))).toList(),
                  onChanged: (val) {
                    if (val != null) setSheetState(() => selectedQ = val);
                  },
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: answerCtrl,
                  maxLines: 3,
                  decoration: InputDecoration(
                    hintText: "Your answer...",
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: AppColors.themePrimary(context), width: 2),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                Row(
                  children: [
                    if (index >= 0) ...[
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () {
                            setState(() => userPrompts.removeAt(index));
                            Navigator.pop(ctx);
                          },
                          style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.red,
                              padding: const EdgeInsets.symmetric(vertical: 16),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                          child: const Text("Delete"),
                        ),
                      ),
                      const SizedBox(width: 12),
                    ],
                    Expanded(
                      flex: 2,
                      child: ElevatedButton(
                        onPressed: () {
                          if (answerCtrl.text.trim().isEmpty) return;
                          setState(() {
                            final p = {"question": selectedQ, "answer": answerCtrl.text.trim()};
                            if (index >= 0) {
                              userPrompts[index] = p;
                            } else {
                              userPrompts.add(p);
                            }
                          });
                          Navigator.pop(ctx);
                        },
                        style: ElevatedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                        child: const Text("Save Prompt"),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
              ],
            ),
          );
        });
      },
    );
  }
}