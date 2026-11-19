import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:sparkmate/screens/main_screen.dart';
import 'package:sparkmate/theme/app_colors.dart';
import 'package:sparkmate/theme/app_type.dart';

/// Step-by-step profile setup shown after signup.
/// Location is not asked here; the home screen asks for it once you're in.
class ProfileSetupScreen extends StatefulWidget {
  const ProfileSetupScreen({super.key});

  @override
  State<ProfileSetupScreen> createState() => _ProfileSetupScreenState();
}

enum SetupStep {
  name,
  birthday,
  gender,
  interestedIn,
  lookingFor,
  lifestyle,
  personality,
  photo,
}

class _ProfileSetupScreenState extends State<ProfileSetupScreen> {
  static const _maxPersonality = 4;
  static const _maxBio = 150;

  int currentStep = 0;
  List<SetupStep> activeSteps = SetupStep.values.toList();
  bool isLoadingInitial = true;

  final nameController = TextEditingController();
  final bioController = TextEditingController();

  DateTime? birthday;
  String selectedGender = "";
  String selectedInterestedIn = "";
  String selectedLookingFor = "";
  List<String> selectedLifestyle = [];
  List<String> selectedPersonality = [];
  List<String> selectedInterests = [];
  File? imageFile;
  bool isLoading = false;

  int get totalSteps => activeSteps.length;

  @override
  void initState() {
    super.initState();
    _preloadFromSignup();
  }

  @override
  void dispose() {
    nameController.dispose();
    bioController.dispose();
    super.dispose();
  }

  /// Reads the name (and a birth date, for older accounts) saved earlier.
  /// Anything already present is skipped so it is never asked twice.
  Future<void> _preloadFromSignup() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) {
      if (mounted) setState(() => isLoadingInitial = false);
      return;
    }

    try {
      final doc = await FirebaseFirestore.instance.collection('users').doc(uid).get();
      final privateDoc = await doc.reference.collection('private').doc('info').get();
      // Legacy profiles kept dob on the public doc; new ones keep it private.
      final data = <String, dynamic>{...?doc.data(), ...?privateDoc.data()};

      bool hasName = false;
      bool hasBirthday = false;

      final fullName = (data['fullName'] ?? data['name']) as String?;
      final dob = (data['dob'] ?? data['birthday']) as String?;
      if (fullName != null && fullName.trim().isNotEmpty) {
        nameController.text = fullName.trim();
        hasName = true;
      }
      if (dob != null && dob.trim().isNotEmpty) {
        try {
          birthday = DateTime.parse(dob.trim());
          hasBirthday = true;
        } catch (_) {}
      }

      final steps = <SetupStep>[
        if (!hasName) SetupStep.name,
        if (!hasBirthday) SetupStep.birthday,
        SetupStep.gender,
        SetupStep.interestedIn,
        SetupStep.lookingFor,
        SetupStep.lifestyle,
        SetupStep.personality,
        SetupStep.photo,
      ];

      if (mounted) {
        setState(() {
          activeSteps = steps;
          currentStep = 0;
          isLoadingInitial = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => isLoadingInitial = false);
    }
  }

  final lifestyleOptions = const [
    {"emoji": "🍷", "label": "Drinks occasionally"},
    {"emoji": "🚭", "label": "Non-smoker"},
    {"emoji": "🏋️", "label": "Works out"},
    {"emoji": "🐾", "label": "Has pets"},
    {"emoji": "🌱", "label": "Vegan"},
    {"emoji": "🎵", "label": "Music lover"},
    {"emoji": "🌙", "label": "Night owl"},
    {"emoji": "☀️", "label": "Early bird"},
  ];

  final personalityOptions = const [
    {"emoji": "😂", "label": "Funny"},
    {"emoji": "🧠", "label": "Intellectual"},
    {"emoji": "🎨", "label": "Creative"},
    {"emoji": "💪", "label": "Ambitious"},
    {"emoji": "🤗", "label": "Empathetic"},
    {"emoji": "🏄", "label": "Adventurous"},
    {"emoji": "📚", "label": "Bookworm"},
    {"emoji": "🍳", "label": "Homebody"},
  ];

  final lookingForOptions = const [
    {"emoji": "💍", "label": "Something serious"},
    {"emoji": "😍", "label": "Long-term, open to short"},
    {"emoji": "🥂", "label": "Short-term, open to long"},
    {"emoji": "🎉", "label": "Short-term fun"},
    {"emoji": "👋", "label": "New friends"},
    {"emoji": "🤔", "label": "Still figuring it out"},
  ];

  int get age {
    if (birthday == null) return 0;
    final now = DateTime.now();
    int a = now.year - birthday!.year;
    if (now.month < birthday!.month ||
        (now.month == birthday!.month && now.day < birthday!.day)) {
      a--;
    }
    return a;
  }

  SetupStep? get _step =>
      currentStep < activeSteps.length ? activeSteps[currentStep] : null;

  bool canProceed() {
    switch (_step) {
      case null:
        return false;
      case SetupStep.name:
        return nameController.text.trim().isNotEmpty;
      case SetupStep.birthday:
        return birthday != null && age >= 18;
      case SetupStep.gender:
        return selectedGender.isNotEmpty;
      case SetupStep.interestedIn:
        return selectedInterestedIn.isNotEmpty;
      case SetupStep.lookingFor:
        return selectedLookingFor.isNotEmpty;
      case SetupStep.lifestyle:
        return true;
      case SetupStep.personality:
        return selectedPersonality.isNotEmpty;
      case SetupStep.photo:
        return imageFile != null;
    }
  }

  Future<void> pickImage() async {
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        imageQuality: 75,
        maxWidth: 1080,
        maxHeight: 1080,
      );
      if (picked == null) return;
      setState(() => imageFile = File(picked.path));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not open gallery. Please allow photo access in Settings.'),
          backgroundColor: AppColors.error,
        ),
      );
    }
  }

  Future<void> saveProfile() async {
    setState(() => isLoading = true);
    try {
      final user = FirebaseAuth.instance.currentUser!;
      String? photoUrl;

      // Upload photo to user_photos/{uid}/profile.jpg (allowed by Storage rules).
      if (imageFile != null) {
        final ref = FirebaseStorage.instance
            .ref()
            .child("user_photos")
            .child(user.uid)
            .child("profile.jpg");
        final uploadTask =
            await ref.putFile(imageFile!, SettableMetadata(contentType: 'image/jpeg'));
        if (uploadTask.state != TaskState.success) {
          throw Exception("Photo upload failed. Please try again.");
        }
        photoUrl = await ref.getDownloadURL();
      }

      final userRef = FirebaseFirestore.instance.collection("users").doc(user.uid);

      // Birth date is private; only the computed age goes on the profile.
      await userRef
          .collection("private")
          .doc("info")
          .set({"dob": birthday?.toIso8601String()}, SetOptions(merge: true));

      await userRef.set({
        "name": nameController.text.trim(),
        "fullName": nameController.text.trim(),
        "age": age,
        "gender": selectedGender,
        "bio": bioController.text.trim(),
        "interests": selectedInterests,
        "lifestyle": selectedLifestyle,
        "personality": selectedPersonality,
        "lookingFor": selectedLookingFor,
        "createdAt": FieldValue.serverTimestamp(),
        "filters": {"interestedIn": selectedInterestedIn},
        "profileCompleted": true,
        if (photoUrl != null) ...{
          "photoUrl": photoUrl,
          "photos": [photoUrl],
        },
      }, SetOptions(merge: true));

      if (mounted) {
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(builder: (_) => const MainScreen()),
          (route) => false,
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("Error: $e"), backgroundColor: AppColors.error),
      );
    }
  }

  void nextStep() {
    FocusScope.of(context).unfocus();
    if (currentStep < totalSteps - 1) {
      setState(() => currentStep++);
    } else {
      saveProfile();
    }
  }

  void prevStep() {
    FocusScope.of(context).unfocus();
    if (currentStep > 0) setState(() => currentStep--);
  }

  bool get _canSkip => _step == SetupStep.lifestyle || _step == SetupStep.photo;

  // ─────────────────────────────── Shell ───────────────────────────────
  @override
  Widget build(BuildContext context) {
    if (isLoadingInitial) {
      return Scaffold(
        backgroundColor: AppColors.background(context),
        body: Center(child: CircularProgressIndicator(color: AppColors.themePrimary(context))),
      );
    }

    return PopScope(
      canPop: currentStep == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) prevStep();
      },
      child: Scaffold(
        backgroundColor: AppColors.background(context),
        body: SafeArea(
          child: Column(
            children: [
              _buildTopBar(),
              Expanded(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 260),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  transitionBuilder: (child, anim) => FadeTransition(
                    opacity: anim,
                    child: SlideTransition(
                      position: Tween(begin: const Offset(0.04, 0), end: Offset.zero).animate(anim),
                      child: child,
                    ),
                  ),
                  child: SingleChildScrollView(
                    key: ValueKey(currentStep),
                    padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
                    child: _buildCurrentStep(),
                  ),
                ),
              ),
              _buildBottomButton(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTopBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: Column(
        children: [
          SizedBox(
            height: 44,
            child: Row(
              children: [
                if (currentStep > 0)
                  _roundButton(Icons.arrow_back_rounded, "Back", prevStep)
                else
                  const SizedBox(width: 44),
                Expanded(
                  child: Center(
                    child: Text(
                      "STEP ${currentStep + 1} OF $totalSteps",
                      style: AppType.eyebrow(context),
                    ),
                  ),
                ),
                SizedBox(
                  width: 56,
                  child: _canSkip
                      ? TextButton(
                          onPressed: isLoading ? null : nextStep,
                          style: TextButton.styleFrom(
                            padding: EdgeInsets.zero,
                            foregroundColor: AppColors.textSecondary(context),
                          ),
                          child: Text("Skip",
                              style: AppType.sans(context,
                                  size: 14,
                                  weight: FontWeight.w600,
                                  color: AppColors.textSecondary(context))),
                        )
                      : null,
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: List.generate(totalSteps, (i) {
                final done = i <= currentStep;
                return Expanded(
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    height: 4,
                    margin: const EdgeInsets.symmetric(horizontal: 2),
                    decoration: BoxDecoration(
                      color: done ? AppColors.themePrimary(context) : AppColors.divider(context),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                );
              }),
            ),
          ),
        ],
      ),
    );
  }

  Widget _roundButton(IconData icon, String tooltip, VoidCallback onTap) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: AppColors.surface(context),
        shape: CircleBorder(side: BorderSide(color: AppColors.divider(context))),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: 44,
            height: 44,
            child: Icon(icon, size: 20, color: AppColors.textPrimary(context)),
          ),
        ),
      ),
    );
  }

  Widget _buildBottomButton() {
    final enabled = canProceed() && !isLoading;
    final isLast = currentStep == totalSteps - 1;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
      child: SizedBox(
        width: double.infinity,
        height: 56,
        child: ElevatedButton(
          onPressed: enabled ? nextStep : null,
          style: ElevatedButton.styleFrom(
            elevation: 0,
            backgroundColor: AppColors.cta(context),
            foregroundColor: AppColors.onCta(context),
            disabledBackgroundColor: AppColors.surfaceAlt(context),
            disabledForegroundColor: AppColors.textTertiary(context),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
          ),
          child: isLoading
              ? SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2.4, color: AppColors.onCta(context)),
                )
              : Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(isLast ? "Finish profile" : "Continue",
                        style: AppType.sans(context,
                            size: 16,
                            weight: FontWeight.w700,
                            color: enabled
                                ? AppColors.onCta(context)
                                : AppColors.textTertiary(context))),
                    const SizedBox(width: 8),
                    Icon(isLast ? Icons.check_rounded : Icons.arrow_forward_rounded, size: 19),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _buildCurrentStep() {
    switch (_step) {
      case null:
        return const SizedBox();
      case SetupStep.name:
        return _buildNameStep();
      case SetupStep.birthday:
        return _buildBirthdayStep();
      case SetupStep.gender:
        return _buildGenderStep();
      case SetupStep.interestedIn:
        return _buildInterestedInStep();
      case SetupStep.lookingFor:
        return _buildLookingForStep();
      case SetupStep.lifestyle:
        return _buildLifestyleStep();
      case SetupStep.personality:
        return _buildPersonalityStep();
      case SetupStep.photo:
        return _buildPhotoStep();
    }
  }

  // ─────────────────────────────── Shared pieces ───────────────────────────────

  /// Serif headline with an italic coral accent, plus a short subtitle.
  Widget _heading(String lead, String accent, String subtitle) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 20),
        Text.rich(
          TextSpan(children: [
            TextSpan(text: lead, style: AppType.serif(context, size: 36, height: 1.1)),
            TextSpan(
              text: accent,
              style: AppType.serif(context,
                  size: 36, italic: true, height: 1.1, color: AppColors.themePrimary(context)),
            ),
          ]),
        ),
        const SizedBox(height: 10),
        Text(subtitle,
            style: AppType.sans(context, size: 15, height: 1.4, color: AppColors.textSecondary(context))),
        const SizedBox(height: 28),
      ],
    );
  }

  Widget _emojiBadge(String emoji, bool selected, {double size = 40}) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: selected ? AppColors.surface(context) : AppColors.background(context),
      ),
      child: Text(emoji, style: TextStyle(fontSize: size * 0.48)),
    );
  }

  BoxDecoration _optionDecoration(bool selected, {double radius = 18}) {
    return BoxDecoration(
      color: selected ? AppColors.themePrimaryLight(context) : AppColors.surface(context),
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(
        color: selected ? AppColors.themePrimary(context) : AppColors.divider(context),
        width: selected ? 1.6 : 1,
      ),
    );
  }

  Widget _buildSelectTile({
    required String emoji,
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Semantics(
        selected: selected,
        button: true,
        child: GestureDetector(
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: _optionDecoration(selected),
            child: Row(
              children: [
                _emojiBadge(emoji, selected),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(label,
                      style: AppType.sans(context,
                          size: 16,
                          weight: selected ? FontWeight.w600 : FontWeight.w500,
                          color: selected
                              ? AppColors.themePrimary(context)
                              : AppColors.textPrimary(context))),
                ),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 180),
                  child: selected
                      ? Icon(Icons.check_circle_rounded,
                          key: const ValueKey(true), color: AppColors.themePrimary(context), size: 22)
                      : Icon(Icons.circle_outlined,
                          key: const ValueKey(false), color: AppColors.divider(context), size: 22),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildChipOption(String emoji, String label, bool selected, VoidCallback onTap) {
    return Semantics(
      selected: selected,
      button: true,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: _optionDecoration(selected, radius: 999),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(emoji, style: const TextStyle(fontSize: 16)),
              const SizedBox(width: 8),
              Text(label,
                  style: AppType.sans(context,
                      size: 14,
                      weight: selected ? FontWeight.w600 : FontWeight.w500,
                      color: selected ? AppColors.themePrimary(context) : AppColors.textPrimary(context))),
              if (selected) ...[
                const SizedBox(width: 6),
                Icon(Icons.check_rounded, size: 16, color: AppColors.themePrimary(context)),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _hint(IconData icon, String text) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 16, color: AppColors.textTertiary(context)),
        const SizedBox(width: 8),
        Expanded(
          child: Text(text,
              style: AppType.sans(context, size: 13, height: 1.4, color: AppColors.textTertiary(context))),
        ),
      ],
    );
  }

  InputDecoration _fieldDecoration(String hint) {
    OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: c, width: w),
        );
    return InputDecoration(
      hintText: hint,
      hintStyle: AppType.sans(context, size: 15, color: AppColors.textTertiary(context)),
      filled: true,
      fillColor: AppColors.inputFill(context),
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      border: border(AppColors.inputBorder(context)),
      enabledBorder: border(AppColors.inputBorder(context)),
      focusedBorder: border(AppColors.themePrimary(context), 1.6),
    );
  }

  // ─────────────────────────────── Steps ───────────────────────────────

  Widget _buildNameStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _heading("What's your ", "first name?", "This is how you'll appear on SparkMate."),
        TextField(
          controller: nameController,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) {
            if (canProceed()) nextStep();
          },
          style: AppType.serif(context, size: 24),
          decoration: _fieldDecoration("Your name"),
        ),
        const SizedBox(height: 14),
        _hint(Icons.auto_awesome_outlined, "Use your real name — authenticity attracts authenticity."),
      ],
    );
  }

  Future<void> _pickBirthday() async {
    final now = DateTime.now();
    final latest = DateTime(now.year - 18, now.month, now.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: birthday ?? DateTime(now.year - 22, now.month, now.day),
      firstDate: DateTime(now.year - 100),
      lastDate: latest,
      helpText: "Your birthday",
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: Theme.of(context).colorScheme.copyWith(
                primary: AppColors.themePrimary(context),
                onPrimary: Colors.white,
                surface: AppColors.surface(context),
                onSurface: AppColors.textPrimary(context),
              ),
        ),
        child: child!,
      ),
    );
    if (picked != null) setState(() => birthday = picked);
  }

  Widget _buildBirthdayStep() {
    const months = [
      "Jan", "Feb", "Mar", "Apr", "May", "Jun",
      "Jul", "Aug", "Sep", "Oct", "Nov", "Dec",
    ];
    final has = birthday != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _heading("When's your ", "birthday?", "Your profile shows your age, never your birth date."),
        GestureDetector(
          onTap: _pickBirthday,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.all(18),
            decoration: _optionDecoration(has),
            child: Row(
              children: [
                Icon(Icons.cake_outlined,
                    color: has ? AppColors.themePrimary(context) : AppColors.textTertiary(context)),
                const SizedBox(width: 14),
                Expanded(
                  child: has
                      ? Text("${birthday!.day} ${months[birthday!.month - 1]} ${birthday!.year}",
                          style: AppType.serif(context, size: 22))
                      : Text("Select your birthday",
                          style: AppType.sans(context, size: 16, color: AppColors.textTertiary(context))),
                ),
                if (has)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: AppColors.surface(context),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text("Age $age",
                        style: AppType.sans(context,
                            size: 13, weight: FontWeight.w700, color: AppColors.themePrimary(context))),
                  )
                else
                  Icon(Icons.chevron_right_rounded, color: AppColors.textTertiary(context)),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        if (has && age < 18)
          Text("You must be 18 or older to use SparkMate",
              style: AppType.sans(context, size: 13, color: AppColors.error))
        else
          _hint(Icons.lock_outline_rounded, "SparkMate is for adults 18+. Your birth date stays private."),
      ],
    );
  }

  Widget _buildGenderStep() {
    const genders = [
      {"emoji": "👨", "label": "Man"},
      {"emoji": "👩", "label": "Woman"},
      {"emoji": "🧑", "label": "Non-binary"},
      {"emoji": "🌈", "label": "Other"},
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _heading("How do you ", "identify?", "Select what feels right for you."),
        ...genders.map((g) => _buildSelectTile(
              emoji: g["emoji"]!,
              label: g["label"]!,
              selected: selectedGender == g["label"],
              onTap: () => setState(() => selectedGender = g["label"]!),
            )),
      ],
    );
  }

  Widget _buildInterestedInStep() {
    const options = [
      {"emoji": "👨", "label": "Men"},
      {"emoji": "👩", "label": "Women"},
      {"emoji": "🧑", "label": "Non-binary people"},
      {"emoji": "💞", "label": "Everyone"},
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _heading("Who do you ", "want to meet?", "This helps us find the right people for you."),
        ...options.map((o) => _buildSelectTile(
              emoji: o["emoji"]!,
              label: o["label"]!,
              selected: selectedInterestedIn == o["label"],
              onTap: () => setState(() => selectedInterestedIn = o["label"]!),
            )),
      ],
    );
  }

  Widget _buildLookingForStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _heading("What are you ", "looking for?", "No wrong answers — be honest with yourself."),
        GridView.count(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisCount: 2,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
          childAspectRatio: 1.15,
          children: lookingForOptions.map((o) {
            final selected = selectedLookingFor == o["label"];
            return Semantics(
              selected: selected,
              button: true,
              child: GestureDetector(
                onTap: () => setState(() => selectedLookingFor = o["label"]!),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding: const EdgeInsets.all(14),
                  decoration: _optionDecoration(selected, radius: 20),
                  child: Stack(
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          _emojiBadge(o["emoji"]!, selected, size: 44),
                          Text(
                            o["label"]!,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: AppType.sans(context,
                                size: 14,
                                height: 1.3,
                                weight: selected ? FontWeight.w600 : FontWeight.w500,
                                color: selected
                                    ? AppColors.themePrimary(context)
                                    : AppColors.textPrimary(context)),
                          ),
                        ],
                      ),
                      if (selected)
                        Positioned(
                          top: 0,
                          right: 0,
                          child: Icon(Icons.check_circle_rounded,
                              size: 20, color: AppColors.themePrimary(context)),
                        ),
                    ],
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _buildLifestyleStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _heading("Your ", "lifestyle", "Select all that describe you. You can change these later."),
        Wrap(
          spacing: 8,
          runSpacing: 10,
          children: lifestyleOptions.map((o) {
            final selected = selectedLifestyle.contains(o["label"]);
            return _buildChipOption(o["emoji"]!, o["label"]!, selected, () {
              setState(() {
                selected ? selectedLifestyle.remove(o["label"]) : selectedLifestyle.add(o["label"]!);
              });
            });
          }).toList(),
        ),
      ],
    );
  }

  Widget _buildPersonalityStep() {
    final count = selectedPersonality.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _heading("Your ", "personality", "Pick up to $_maxPersonality that describe you best."),
        Wrap(
          spacing: 8,
          runSpacing: 10,
          children: personalityOptions.map((o) {
            final selected = selectedPersonality.contains(o["label"]);
            return _buildChipOption(o["emoji"]!, o["label"]!, selected, () {
              setState(() {
                if (selected) {
                  selectedPersonality.remove(o["label"]);
                } else if (count < _maxPersonality) {
                  selectedPersonality.add(o["label"]!);
                } else {
                  ScaffoldMessenger.of(context)
                    ..hideCurrentSnackBar()
                    ..showSnackBar(const SnackBar(
                        content: Text("You can pick up to 4 — tap one to swap it out.")));
                }
              });
            });
          }).toList(),
        ),
        const SizedBox(height: 10),
        Text("$count of $_maxPersonality selected",
            style: AppType.sans(context,
                size: 12,
                weight: FontWeight.w600,
                color: count > 0 ? AppColors.themePrimary(context) : AppColors.textTertiary(context))),
        const SizedBox(height: 28),
        Row(
          children: [
            Text("SHORT BIO", style: AppType.eyebrow(context)),
            const SizedBox(width: 8),
            Text("Optional", style: AppType.sans(context, size: 12, color: AppColors.textTertiary(context))),
          ],
        ),
        const SizedBox(height: 10),
        TextField(
          controller: bioController,
          minLines: 3,
          maxLines: 5,
          maxLength: _maxBio,
          textCapitalization: TextCapitalization.sentences,
          style: AppType.sans(context, size: 15, height: 1.4),
          decoration: _fieldDecoration("Tell people something fun about you…").copyWith(
            counterStyle: AppType.sans(context, size: 12, color: AppColors.textTertiary(context)),
          ),
        ),
      ],
    );
  }

  Widget _buildPhotoStep() {
    final has = imageFile != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _heading("Add your ", "best photo", "Profiles with a clear photo of your face get far more matches."),
        Center(
          child: GestureDetector(
            onTap: pickImage,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: 220,
              height: 290,
              decoration: BoxDecoration(
                color: AppColors.surface(context),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(
                  color: has ? AppColors.themePrimary(context) : AppColors.divider(context),
                  width: has ? 1.6 : 1,
                ),
              ),
              child: has
                  ? Stack(
                      fit: StackFit.expand,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(22),
                          child: Image.file(imageFile!, fit: BoxFit.cover),
                        ),
                        Positioned(
                          right: 10,
                          bottom: 10,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.55),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.edit_outlined, size: 14, color: Colors.white),
                                const SizedBox(width: 5),
                                Text("Change",
                                    style: AppType.sans(context,
                                        size: 12, weight: FontWeight.w600, color: Colors.white)),
                              ],
                            ),
                          ),
                        ),
                      ],
                    )
                  : Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          width: 64,
                          height: 64,
                          decoration: BoxDecoration(
                            color: AppColors.themePrimaryLight(context),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(Icons.add_a_photo_outlined,
                              color: AppColors.themePrimary(context), size: 28),
                        ),
                        const SizedBox(height: 16),
                        Text("Tap to add a photo", style: AppType.sans(context, size: 15, weight: FontWeight.w600)),
                        const SizedBox(height: 4),
                        Text("From your gallery",
                            style: AppType.sans(context, size: 13, color: AppColors.textTertiary(context))),
                      ],
                    ),
            ),
          ),
        ),
        const SizedBox(height: 20),
        Center(
          child: Text("You can add up to 6 photos later from your profile.",
              textAlign: TextAlign.center,
              style: AppType.sans(context, size: 13, color: AppColors.textTertiary(context))),
        ),
      ],
    );
  }
}
