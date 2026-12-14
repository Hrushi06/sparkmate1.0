import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sparkmate/config/launch_flags.dart';
import 'package:sparkmate/services/age_service.dart';
import 'package:sparkmate/data/profile_options.dart';
import 'package:sparkmate/services/photo_upload_service.dart';
import 'package:sparkmate/theme/app_colors.dart';
import 'package:sparkmate/theme/app_type.dart';
import 'package:sparkmate/widgets/photo_grid.dart';
import 'package:sparkmate/widgets/spark_ui.dart';

/// Step-by-step profile setup shown after signup. Every step must be
/// answered (no skipping) so every profile in the deck is complete and real.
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
  goal,
  basics,
  religion,
  languages,
  habits,
  lifestyle,
  personality,
  photos,
}

class _ProfileSetupScreenState extends State<ProfileSetupScreen> {
  static const _maxPersonality = 4;
  static const _maxBio = 200;

  int currentStep = 0;
  List<SetupStep> activeSteps = SetupStep.values.toList();
  bool isLoadingInitial = true;
  bool isLoading = false;
  double uploadProgress = 0;

  final nameController = TextEditingController();
  final bioController = TextEditingController();
  final languageSearch = TextEditingController();

  DateTime? birthday;
  String gender = "";
  String interestedIn = "";
  String goal = "";
  int heightCm = 170;
  bool heightTouched = false;
  String educationLevel = "";
  String religion = "";
  String motherTongue = "";
  final Set<String> otherLanguages = {};
  bool showAllLanguages = false;
  String smoking = "";
  String drinking = "";
  String workout = "";
  String diet = "";
  final List<String> personality = [];
  List<PhotoItem> photos = [];
  List<String> _savedPhotoUrls = [];

  int get totalSteps => activeSteps.length;

  @override
  void initState() {
    super.initState();
    _preload();
  }

  @override
  void dispose() {
    nameController.dispose();
    bioController.dispose();
    languageSearch.dispose();
    super.dispose();
  }

  /// Fills in anything saved earlier (signup, or a setup that was left
  /// half-way). Name and birthday are skipped when already known.
  Future<void> _preload() async {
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

      var hasName = false, hasBirthday = false;
      final fullName = (data['fullName'] ?? data['name']) as String?;
      final dob = (data['dob'] ?? data['birthday']) as String?;
      if (fullName != null && fullName.trim().isNotEmpty) {
        nameController.text = fullName.trim();
        hasName = true;
      }
      if (dob != null && dob.trim().isNotEmpty) {
        birthday = DateTime.tryParse(dob.trim());
        hasBirthday = birthday != null;
      }

      String pick(String key, List<ProfileOption> opts) {
        final v = ProfileOptions.str(data, key);
        return opts.any((o) => o.value == v) ? v : '';
      }

      final g = ProfileOptions.str(data, 'gender');
      gender = const ["Man", "Woman", "Non-binary", "Other"].contains(g) ? g : "";
      goal = pick('lookingFor', ProfileOptions.goals);
      religion = pick('religion', ProfileOptions.religions);
      educationLevel = pick('educationLevel', ProfileOptions.educationLevels);
      diet = pick('diet', ProfileOptions.diet);
      final h = ProfileOptions.heightCm(data['height']);
      if (h > 0) {
        heightCm = h.clamp(ProfileOptions.minHeightCm, ProfileOptions.maxHeightCm);
        heightTouched = true;
      }
      final mt = ProfileOptions.str(data, 'motherTongue');
      if (ProfileOptions.languages.contains(mt)) motherTongue = mt;
      otherLanguages.addAll(ProfileOptions.list(data, 'languages')
          .where((l) => ProfileOptions.languages.contains(l) && l != motherTongue));
      final s = ProfileOptions.smokingValue(data);
      if (ProfileOptions.smoking.any((o) => o.value == s)) smoking = s;
      final d = ProfileOptions.drinkingValue(data);
      if (ProfileOptions.drinking.any((o) => o.value == d)) drinking = d;
      final w = ProfileOptions.workoutValue(data);
      if (ProfileOptions.workout.any((o) => o.value == w)) workout = w;
      personality.addAll(ProfileOptions.list(data, 'personality')
          .where((p) => ProfileOptions.personality.any((o) => o.value == p))
          .take(_maxPersonality));
      bioController.text = ProfileOptions.str(data, 'bio');
      photos = PhotoUploadService.itemsFrom(data);
      _savedPhotoUrls = photos.map((p) => p.url!).toList();

      if (mounted) {
        setState(() {
          activeSteps = [
            if (!hasName) SetupStep.name,
            if (!hasBirthday) SetupStep.birthday,
            ...SetupStep.values.where((s) => s != SetupStep.name && s != SetupStep.birthday),
          ];
          isLoadingInitial = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => isLoadingInitial = false);
    }
  }

  int get age => birthday == null ? 0 : AgeService.fromBirthday(birthday!);

  SetupStep? get _step => currentStep < activeSteps.length ? activeSteps[currentStep] : null;

  bool canProceed() {
    switch (_step) {
      case null:
        return false;
      case SetupStep.name:
        return nameController.text.trim().length >= 2;
      case SetupStep.birthday:
        return birthday != null && age >= 18;
      case SetupStep.gender:
        return gender.isNotEmpty;
      case SetupStep.interestedIn:
        return interestedIn.isNotEmpty;
      case SetupStep.goal:
        return goal.isNotEmpty;
      case SetupStep.basics:
        return heightTouched && educationLevel.isNotEmpty;
      case SetupStep.religion:
        return religion.isNotEmpty;
      case SetupStep.languages:
        return motherTongue.isNotEmpty;
      case SetupStep.habits:
        return smoking.isNotEmpty && drinking.isNotEmpty;
      case SetupStep.lifestyle:
        return workout.isNotEmpty && diet.isNotEmpty;
      case SetupStep.personality:
        return personality.isNotEmpty;
      case SetupStep.photos:
        return PhotoGrid.problem(photos) == null;
    }
  }

  /// Short reason shown under the button while it's disabled.
  String? get _blockedHint => switch (_step) {
        SetupStep.basics when !heightTouched => 'Set your height to continue',
        SetupStep.basics => 'Pick your education to continue',
        SetupStep.languages => 'Choose your mother tongue to continue',
        SetupStep.habits || SetupStep.lifestyle => 'Answer both questions to continue',
        SetupStep.photos => PhotoGrid.problem(photos),
        _ => null,
      };

  Future<void> saveProfile() async {
    setState(() {
      isLoading = true;
      uploadProgress = 0;
    });
    try {
      final user = FirebaseAuth.instance.currentUser!;
      final userRef = FirebaseFirestore.instance.collection("users").doc(user.uid);

      await PhotoUploadService.save(user.uid, photos,
          previousUrls: _savedPhotoUrls,
          onProgress: (p) => mounted ? setState(() => uploadProgress = p) : null);

      // Birth date is private; only the computed age goes on the profile.
      await userRef
          .collection("private")
          .doc("info")
          .set({"dob": birthday?.toIso8601String()}, SetOptions(merge: true));

      await userRef.set({
        "name": nameController.text.trim(),
        "fullName": nameController.text.trim(),
        "age": age,
        "gender": gender,
        "bio": bioController.text.trim(),
        "lookingFor": goal,
        "height": heightCm,
        "educationLevel": educationLevel,
        "religion": religion,
        "motherTongue": motherTongue,
        "languages": [motherTongue, ...otherLanguages.where((l) => l != motherTongue)],
        "smoking": smoking,
        "drinking": drinking,
        "workout": workout,
        "diet": diet,
        "personality": personality,
        "createdAt": FieldValue.serverTimestamp(),
        "filters": {"interestedIn": interestedIn},
        "profileCompleted": true,
      }, SetOptions(merge: true));

      // AuthGate is following this profile and switches to the main tabs
      // as soon as the save lands. Nothing to navigate here.
    } catch (e) {
      if (!mounted) return;
      setState(() => isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("Couldn't save your profile: $e"), backgroundColor: AppColors.error),
      );
    }
  }

  void nextStep() {
    FocusScope.of(context).unfocus();
    HapticFeedback.lightImpact();
    if (currentStep < totalSteps - 1) {
      setState(() => currentStep++);
    } else {
      saveProfile();
    }
  }

  /// TESTING ONLY (LaunchFlags.allowSkipPhotos): finish signup with just the
  /// photos that passed the face check, or none at all.
  void _skipPhotos() {
    FocusScope.of(context).unfocus();
    setState(() => photos = photos.where((p) => p.hasFace).toList());
    saveProfile();
  }

  void prevStep() {
    FocusScope.of(context).unfocus();
    if (currentStep > 0) setState(() => currentStep--);
  }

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
                  duration: const Duration(milliseconds: 280),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  transitionBuilder: (child, anim) => FadeTransition(
                    opacity: anim,
                    child: SlideTransition(
                      position: Tween(begin: const Offset(0.05, 0), end: Offset.zero).animate(anim),
                      child: child,
                    ),
                  ),
                  child: SingleChildScrollView(
                    key: ValueKey(currentStep),
                    padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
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
    final progress = (currentStep + 1) / totalSteps;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 20, 4),
      child: Row(
        children: [
          SizedBox(
            width: 44,
            height: 44,
            child: currentStep > 0
                ? IconButton(
                    tooltip: 'Back',
                    onPressed: isLoading ? null : prevStep,
                    icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 19),
                  )
                : null,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: TweenAnimationBuilder<double>(
                tween: Tween(end: progress),
                duration: const Duration(milliseconds: 380),
                curve: Curves.easeOutCubic,
                builder: (_, v, __) => LinearProgressIndicator(
                  value: v,
                  minHeight: 5,
                  backgroundColor: AppColors.surfaceAlt(context),
                  valueColor: AlwaysStoppedAnimation(AppColors.cta(context)),
                ),
              ),
            ),
          ),
          const SizedBox(width: 14),
          Text("${currentStep + 1}/$totalSteps",
              style: AppType.sans(context, size: 13, weight: FontWeight.w600, color: AppColors.textTertiary(context))),
        ],
      ),
    );
  }

  Widget _buildBottomButton() {
    final enabled = canProceed() && !isLoading;
    final isLast = currentStep == totalSteps - 1;
    final hint = enabled ? null : _blockedHint;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 6, 24, 18),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedSize(
            duration: const Duration(milliseconds: 180),
            child: hint == null || isLoading
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Text(hint,
                        textAlign: TextAlign.center,
                        style: AppType.sans(context, size: 12.5, color: AppColors.textTertiary(context))),
                  ),
          ),
          SizedBox(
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
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
              ),
              child: isLoading
                  ? Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2.2, color: AppColors.onCta(context)),
                        ),
                        const SizedBox(width: 12),
                        Text(
                          uploadProgress > 0 && uploadProgress < 1
                              ? "Uploading photos ${(uploadProgress * 100).round()}%"
                              : "Setting up your profile…",
                          style: AppType.sans(context, size: 15, weight: FontWeight.w600, color: AppColors.onCta(context)),
                        ),
                      ],
                    )
                  : Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(isLast ? "Finish profile" : "Continue",
                            style: AppType.sans(context,
                                size: 16,
                                weight: FontWeight.w700,
                                color: enabled ? AppColors.onCta(context) : AppColors.textTertiary(context))),
                        const SizedBox(width: 8),
                        Icon(isLast ? Icons.check_rounded : Icons.arrow_forward_rounded, size: 19),
                      ],
                    ),
            ),
          ),
          // TESTING ONLY: remove before the Play Store release
          // (set LaunchFlags.allowSkipPhotos to false).
          if (LaunchFlags.allowSkipPhotos && _step == SetupStep.photos && !enabled && !isLoading)
            TextButton(
              onPressed: _skipPhotos,
              style: TextButton.styleFrom(foregroundColor: AppColors.textSecondary(context)),
              child: Text("Skip for now",
                  style: AppType.sans(context, size: 14.5, weight: FontWeight.w600,
                      color: AppColors.textSecondary(context))),
            ),
        ],
      ),
    );
  }

  Widget _buildCurrentStep() {
    return switch (_step) {
      null => const SizedBox(),
      SetupStep.name => _buildNameStep(),
      SetupStep.birthday => _buildBirthdayStep(),
      SetupStep.gender => _buildGenderStep(),
      SetupStep.interestedIn => _buildInterestedInStep(),
      SetupStep.goal => _buildGoalStep(),
      SetupStep.basics => _buildBasicsStep(),
      SetupStep.religion => _buildReligionStep(),
      SetupStep.languages => _buildLanguagesStep(),
      SetupStep.habits => _buildHabitsStep(),
      SetupStep.lifestyle => _buildLifestyleStep(),
      SetupStep.personality => _buildPersonalityStep(),
      SetupStep.photos => _buildPhotosStep(),
    };
  }

  // ─────────────────────────────── Shared pieces ───────────────────────────────

  /// Serif headline with an italic accent, plus a short subtitle.
  Widget _heading(String lead, String accent, String subtitle) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 18),
        Text.rich(
          TextSpan(children: [
            TextSpan(text: lead, style: AppType.serif(context, size: 34, height: 1.12)),
            TextSpan(
              text: accent,
              style: AppType.serif(context, size: 34, italic: true, height: 1.12, color: AppColors.textSecondary(context)),
            ),
          ]),
        ),
        const SizedBox(height: 10),
        Text(subtitle, style: AppType.sans(context, size: 15, height: 1.4, color: AppColors.textSecondary(context))),
        const SizedBox(height: 26),
      ],
    );
  }

  /// Full-width option row with a radio mark.
  Widget _optionTile(String label, bool selected, VoidCallback onTap, {String emoji = ''}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Semantics(
        selected: selected,
        button: true,
        child: GestureDetector(
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 17),
            decoration: BoxDecoration(
              color: selected ? AppColors.cta(context) : AppColors.surface(context),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: selected ? AppColors.cta(context) : AppColors.divider(context)),
            ),
            child: Row(
              children: [
                if (emoji.isNotEmpty) ...[
                  Text(emoji, style: const TextStyle(fontSize: 20)),
                  const SizedBox(width: 14),
                ],
                Expanded(
                  child: Text(label,
                      style: AppType.sans(context,
                          size: 16,
                          weight: selected ? FontWeight.w600 : FontWeight.w500,
                          color: selected ? AppColors.onCta(context) : AppColors.textPrimary(context))),
                ),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 160),
                  child: Icon(
                    selected ? Icons.check_circle_rounded : Icons.circle_outlined,
                    key: ValueKey(selected),
                    size: 22,
                    color: selected ? AppColors.onCta(context) : AppColors.divider(context),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// A titled question inside a card, answered with chips.
  Widget _questionCard(String title, List<ProfileOption> options, String value, ValueChanged<String> onPick) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: SparkCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: AppType.sans(context, size: 16, weight: FontWeight.w600)),
            const SizedBox(height: 14),
            SparkChoiceWrap(
              options: options.map((o) => o.value).toList(),
              emojis: {for (final o in options) o.value: o.emoji},
              isSelected: (o) => o == value,
              onTap: (o) => setState(() => onPick(o)),
            ),
          ],
        ),
      ),
    );
  }

  InputDecoration _fieldDecoration(String hint, {Widget? prefix}) {
    OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: c, width: w),
        );
    return InputDecoration(
      hintText: hint,
      prefixIcon: prefix,
      hintStyle: AppType.sans(context, size: 15, color: AppColors.textTertiary(context)),
      filled: true,
      fillColor: AppColors.inputFill(context),
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      border: border(AppColors.inputBorder(context)),
      enabledBorder: border(AppColors.inputBorder(context)),
      focusedBorder: border(AppColors.textPrimary(context), 1.4),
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
        const SparkNote("Use your real name. You can't change it often, and real names build trust.",
            icon: Icons.verified_user_outlined),
      ],
    );
  }

  Future<void> _pickBirthday() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: birthday ?? DateTime(now.year - 22, now.month, now.day),
      firstDate: DateTime(now.year - 100),
      lastDate: DateTime(now.year - 18, now.month, now.day),
      helpText: "Your birthday",
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: Theme.of(context).colorScheme.copyWith(
                primary: AppColors.themePrimary(context),
                onPrimary: AppColors.onThemePrimary(context),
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
    const months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
    final has = birthday != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _heading("When's your ", "birthday?", "Your profile shows your age, never your birth date."),
        GestureDetector(
          onTap: _pickBirthday,
          child: SparkCard(
            padding: const EdgeInsets.all(18),
            child: Row(
              children: [
                Icon(Icons.cake_outlined, color: AppColors.textSecondary(context)),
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
                    decoration: BoxDecoration(color: AppColors.cta(context), borderRadius: BorderRadius.circular(999)),
                    child: Text("Age $age",
                        style: AppType.sans(context, size: 13, weight: FontWeight.w700, color: AppColors.onCta(context))),
                  )
                else
                  Icon(Icons.chevron_right_rounded, color: AppColors.textTertiary(context)),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        if (has && age < 18)
          Text("You must be 18 or older to use SparkMate", style: AppType.sans(context, size: 13, color: AppColors.error))
        else
          const SparkNote("SparkMate is for adults 18+. Your birth date stays private.", icon: Icons.lock_outline_rounded),
      ],
    );
  }

  Widget _buildGenderStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _heading("How do you ", "identify?", "Select what feels right for you."),
        for (final g in const ["Man", "Woman", "Non-binary", "Other"])
          _optionTile(g, gender == g, () => setState(() => gender = g)),
      ],
    );
  }

  Widget _buildInterestedInStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _heading("Who do you ", "want to meet?", "You can change this anytime in Preferences."),
        for (final o in const ["Men", "Women", "Non-binary people", "Everyone"])
          _optionTile(o, interestedIn == o, () => setState(() => interestedIn = o)),
      ],
    );
  }

  Widget _buildGoalStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _heading("What brings you ", "here?", "Be honest: it helps you meet people who want the same."),
        for (final o in ProfileOptions.goals)
          _optionTile(o.value, goal == o.value, () => setState(() => goal = o.value), emoji: o.emoji),
      ],
    );
  }

  Widget _buildBasicsStep() {
    final inches = (heightCm / 2.54).round();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _heading("A few ", "basics", "These show on your profile and help with Preferences."),
        SparkCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text("Height", style: AppType.sans(context, size: 16, weight: FontWeight.w600)),
              const SizedBox(height: 14),
              Center(
                child: Column(
                  children: [
                    Text("${inches ~/ 12}′ ${inches % 12}″",
                        style: AppType.serif(context,
                            size: 44,
                            color: heightTouched ? AppColors.textPrimary(context) : AppColors.textTertiary(context))),
                    Text("$heightCm cm",
                        style: AppType.sans(context, size: 14, color: AppColors.textSecondary(context))),
                  ],
                ),
              ),
              SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 4,
                  activeTrackColor: AppColors.cta(context),
                  inactiveTrackColor: AppColors.surfaceAlt(context),
                  thumbColor: AppColors.surface(context),
                  thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 13, elevation: 3),
                  overlayColor: AppColors.textPrimary(context).withValues(alpha: 0.06),
                ),
                child: Slider(
                  value: heightCm.toDouble(),
                  min: ProfileOptions.minHeightCm.toDouble(),
                  max: ProfileOptions.maxHeightCm.toDouble(),
                  divisions: ProfileOptions.maxHeightCm - ProfileOptions.minHeightCm,
                  onChanged: (v) {
                    if (v.round() != heightCm) HapticFeedback.selectionClick();
                    setState(() {
                      heightCm = v.round();
                      heightTouched = true;
                    });
                  },
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        _questionCard("Highest education", ProfileOptions.educationLevels, educationLevel, (v) => educationLevel = v),
      ],
    );
  }

  Widget _buildReligionStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _heading("Your ", "beliefs", "Pick what fits you best. You can change it later."),
        SparkChoiceWrap(
          options: ProfileOptions.religions.map((o) => o.value).toList(),
          isSelected: (o) => o == religion,
          onTap: (o) => setState(() => religion = o),
        ),
        const SizedBox(height: 22),
        const SparkNote("You can always edit this from your profile."),
      ],
    );
  }

  Widget _buildLanguagesStep() {
    final q = languageSearch.text.trim().toLowerCase();
    const all = ProfileOptions.languages;
    final filtered = q.isEmpty ? all : all.where((l) => l.toLowerCase().contains(q)).toList();
    final shown = q.isNotEmpty || showAllLanguages
        ? filtered
        : {...filtered.take(12), if (motherTongue.isNotEmpty) motherTongue, ...otherLanguages}.toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _heading("Languages you ", "speak", "Start with your mother tongue, then add any others."),
        TextField(
          controller: languageSearch,
          onChanged: (_) => setState(() {}),
          style: AppType.sans(context, size: 15),
          decoration: _fieldDecoration("Search languages",
              prefix: Icon(Icons.search_rounded, color: AppColors.textTertiary(context))),
        ),
        const SizedBox(height: 22),
        Row(
          children: [
            Text("MOTHER TONGUE", style: AppType.eyebrow(context)),
            const SizedBox(width: 8),
            Text("Required", style: AppType.sans(context, size: 12, color: AppColors.textTertiary(context))),
          ],
        ),
        const SizedBox(height: 12),
        SparkChoiceWrap(
          options: shown,
          dense: true,
          isSelected: (l) => l == motherTongue,
          onTap: (l) => setState(() {
            motherTongue = l;
            otherLanguages.remove(l);
          }),
        ),
        const SizedBox(height: 26),
        Row(
          children: [
            Text("ALSO SPEAK", style: AppType.eyebrow(context)),
            const SizedBox(width: 8),
            Text("Optional", style: AppType.sans(context, size: 12, color: AppColors.textTertiary(context))),
          ],
        ),
        const SizedBox(height: 12),
        SparkChoiceWrap(
          options: shown.where((l) => l != motherTongue).toList(),
          dense: true,
          isSelected: otherLanguages.contains,
          onTap: (l) => setState(() => otherLanguages.contains(l) ? otherLanguages.remove(l) : otherLanguages.add(l)),
        ),
        if (q.isEmpty)
          TextButton(
            onPressed: () => setState(() => showAllLanguages = !showAllLanguages),
            style: TextButton.styleFrom(
              padding: const EdgeInsets.only(top: 10),
              foregroundColor: AppColors.textPrimary(context),
            ),
            child: Text(showAllLanguages ? "Show fewer" : "Show all languages",
                style: AppType.sans(context, size: 13.5, weight: FontWeight.w600)
                    .copyWith(decoration: TextDecoration.underline)),
          ),
      ],
    );
  }

  Widget _buildHabitsStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _heading("Your ", "habits", "No judgement here, just honesty."),
        _questionCard("Do you smoke?", ProfileOptions.smoking, smoking, (v) => smoking = v),
        _questionCard("Do you drink?", ProfileOptions.drinking, drinking, (v) => drinking = v),
        const SparkNote("You can always edit this from your profile."),
      ],
    );
  }

  Widget _buildLifestyleStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _heading("How you ", "live", "Little things that make a big difference."),
        _questionCard("How often do you work out?", ProfileOptions.workout, workout, (v) => workout = v),
        _questionCard("What do you eat?", ProfileOptions.diet, diet, (v) => diet = v),
        const SparkNote("You can always edit this from your profile."),
      ],
    );
  }

  Widget _buildPersonalityStep() {
    final count = personality.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _heading("Describe ", "yourself", "Pick up to $_maxPersonality that sound most like you."),
        SparkChoiceWrap(
          options: ProfileOptions.personality.map((o) => o.value).toList(),
          emojis: {for (final o in ProfileOptions.personality) o.value: o.emoji},
          isSelected: personality.contains,
          onTap: (p) => setState(() {
            if (personality.contains(p)) {
              personality.remove(p);
            } else if (count < _maxPersonality) {
              personality.add(p);
            } else {
              ScaffoldMessenger.of(context)
                ..hideCurrentSnackBar()
                ..showSnackBar(const SnackBar(content: Text("You can pick up to 4. Tap one to swap it out.")));
            }
          }),
        ),
        const SizedBox(height: 10),
        Text("$count of $_maxPersonality selected",
            style: AppType.sans(context, size: 12, weight: FontWeight.w600, color: AppColors.textTertiary(context))),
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
          decoration: _fieldDecoration("A line or two that sounds like you…").copyWith(
            counterStyle: AppType.sans(context, size: 12, color: AppColors.textTertiary(context)),
          ),
        ),
      ],
    );
  }

  Widget _buildPhotosStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _heading("Show us ", "the real you",
            "Add at least ${ProfileOptions.facePhotoSlots} photos. The first ${ProfileOptions.facePhotoSlots} must clearly show your face."),
        PhotoGrid(items: photos, onChanged: (p) => setState(() => photos = p)),
        const SizedBox(height: 14),
        Row(
          children: [
            Icon(Icons.drag_indicator_rounded, size: 16, color: AppColors.textTertiary(context)),
            const SizedBox(width: 6),
            Expanded(
              child: Text("Hold and drag to reorder",
                  style: AppType.sans(context, size: 12.5, color: AppColors.textTertiary(context))),
            ),
            TextButton.icon(
              onPressed: () => showPhotoTips(context),
              icon: const Icon(Icons.lightbulb_outline_rounded, size: 17),
              label: const Text("Photo tips"),
              style: TextButton.styleFrom(foregroundColor: AppColors.textPrimary(context)),
            ),
          ],
        ),
        const SizedBox(height: 6),
        const SparkNote(
          "We check for a face on your device. Nothing is shared until you finish. Fake or misleading photos get profiles removed.",
          icon: Icons.shield_outlined,
        ),
      ],
    );
  }
}
