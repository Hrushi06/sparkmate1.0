import 'package:flutter/material.dart';
import 'package:sparkmate/services/backend.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:sparkmate/screens/main_screen.dart';
import 'dart:io';
import 'package:image_picker/image_picker.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:sparkmate/services/location_service.dart';
import 'package:sparkmate/theme/app_colors.dart';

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
  location,
  photo,
}

class _ProfileSetupScreenState extends State<ProfileSetupScreen> {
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
  String? locationCity;
  double? latitude;
  double? longitude;

  int get totalSteps => activeSteps.length;

  @override
  void initState() {
    super.initState();
    _preloadFromSignup();
  }

  /// Reads name & dob saved during signup.
  /// If already present, skips those steps so they are never asked twice.
  Future<void> _preloadFromSignup() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) {
      if (mounted) {
        setState(() {
          activeSteps = SetupStep.values.toList();
          isLoadingInitial = false;
        });
      }
      return;
    }

    try {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .get();
      final privateDoc = await doc.reference
          .collection('private')
          .doc('info')
          .get();
      // Legacy profiles kept dob on the public doc; new ones keep it private.
      final data = <String, dynamic>{
        ...?doc.data(),
        ...?privateDoc.data(),
      };

      bool hasName = false;
      bool hasBirthday = false;

      if (data.isNotEmpty) {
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
      }

      final steps = <SetupStep>[];
      if (!hasName) steps.add(SetupStep.name);
      if (!hasBirthday) steps.add(SetupStep.birthday);
      steps.addAll([
        SetupStep.gender,
        SetupStep.interestedIn,
        SetupStep.lookingFor,
        SetupStep.lifestyle,
        SetupStep.personality,
        SetupStep.location,
        SetupStep.photo,
      ]);

      if (mounted) {
        setState(() {
          activeSteps = steps;
          currentStep = 0;
          isLoadingInitial = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          activeSteps = SetupStep.values.toList();
          isLoadingInitial = false;
        });
      }
    }
  }


  final lifestyleOptions = [
    {"emoji": "🍷", "label": "Drinks occasionally"},
    {"emoji": "🚭", "label": "Non-smoker"},
    {"emoji": "🏋️", "label": "Works out"},
    {"emoji": "🐾", "label": "Has pets"},
    {"emoji": "🌱", "label": "Vegan"},
    {"emoji": "🎵", "label": "Music lover"},
    {"emoji": "🌙", "label": "Night owl"},
    {"emoji": "☀️", "label": "Early bird"},
  ];

  final personalityOptions = [
    {"emoji": "😂", "label": "Funny"},
    {"emoji": "🧠", "label": "Intellectual"},
    {"emoji": "🎨", "label": "Creative"},
    {"emoji": "💪", "label": "Ambitious"},
    {"emoji": "🤗", "label": "Empathetic"},
    {"emoji": "🏄", "label": "Adventurous"},
    {"emoji": "📚", "label": "Bookworm"},
    {"emoji": "🍳", "label": "Homebody"},
  ];

  final lookingForOptions = [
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

  bool canProceed() {
    if (currentStep >= activeSteps.length) return false;
    switch (activeSteps[currentStep]) {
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
      case SetupStep.location:
        return locationCity != null;
      case SetupStep.photo:
        return imageFile != null;
    }
  }

  Future<void> pickImage() async {
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 75,
        maxWidth: 1080,
        maxHeight: 1080,
      );
      if (picked == null) return;
      setState(() => imageFile = File(picked.path));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text(
              'Could not open gallery. Please allow photo access in Settings.',
            ),
            backgroundColor: Colors.red,
            action: SnackBarAction(
              label: 'OK',
              textColor: Colors.white,
              onPressed: () {},
            ),
          ),
        );
      }
    }
  }

  Future<void> saveProfile() async {
    setState(() => isLoading = true);
    try {
      final user = FirebaseAuth.instance.currentUser!;
      String? photoUrl;

      // Upload photo to user_photos/{uid}/profile.jpg (allowed by Storage security rules)
      if (imageFile != null) {
        final ref = FirebaseStorage.instance
            .ref()
            .child("user_photos")
            .child(user.uid)
            .child("profile.jpg");

        final uploadTask = await ref.putFile(
          imageFile!,
          SettableMetadata(contentType: 'image/jpeg'),
        );

        if (uploadTask.state == TaskState.success) {
          photoUrl = await ref.getDownloadURL();
        } else {
          throw Exception("Photo upload failed. Please try again.");
        }
      }

      // Birth date is private; only the computed age goes on the profile.
      await FirebaseFirestore.instance
          .collection("users")
          .doc(user.uid)
          .collection("private")
          .doc("info")
          .set({"dob": birthday?.toIso8601String()}, SetOptions(merge: true));

      // Use set with merge — works even if document is new or missing fields
      await FirebaseFirestore.instance
          .collection("users")
          .doc(user.uid)
          .set({
        "name": nameController.text.trim(),
        "fullName": nameController.text.trim(), // keep both fields in sync
        "age": age,
        "gender": selectedGender,
        "bio": bioController.text.trim(),
        "interests": selectedInterests,
        "lifestyle": selectedLifestyle,
        "personality": selectedPersonality,
        "location": locationCity ?? "",
        "latitude": Backend.coarse(latitude),
        "longitude": Backend.coarse(longitude),
        "createdAt": FieldValue.serverTimestamp(),
        "filters": {
          "interestedIn": selectedInterestedIn,
        },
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
      setState(() => isLoading = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Error: $e"),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  void nextStep() {
    if (currentStep < totalSteps - 1) {
      setState(() => currentStep++);
    } else {
      saveProfile();
    }
  }

  void prevStep() {
    if (currentStep > 0) {
      setState(() => currentStep--);
    }
  }

  bool get _canSkip {
    if (currentStep >= activeSteps.length) return false;
    final step = activeSteps[currentStep];
    return step == SetupStep.lifestyle || step == SetupStep.photo;
  }

  @override
  Widget build(BuildContext context) {
    if (isLoadingInitial) {
      return Scaffold(
        backgroundColor: AppColors.background(context),
        body: const Center(
          child: CircularProgressIndicator(color: AppColors.primary),
        ),
      );
    }

    return Scaffold(
      backgroundColor: AppColors.background(context),
      body: SafeArea(
        child: Column(
          children: [
            _buildProgressBar(),
            Padding(
              padding: const EdgeInsets.symmetric(
                  horizontal: 16, vertical: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  if (currentStep > 0)
                    GestureDetector(
                      onTap: prevStep,
                      child: Icon(Icons.arrow_back,
                          color: AppColors.textPrimary(context), size: 26),
                    )
                  else
                    const SizedBox(width: 26),
                  if (_canSkip)
                    TextButton(
                      onPressed: nextStep,
                      child: const Text(
                        "Skip",
                        style: TextStyle(
                            color: Colors.grey, fontSize: 16),
                      ),
                    )
                  else
                    const SizedBox(width: 40),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding:
                    const EdgeInsets.symmetric(horizontal: 24),
                child: _buildCurrentStep(),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(24),
              child: GestureDetector(
                onTap: canProceed() ? nextStep : null,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  width: double.infinity,
                  height: 56,
                  decoration: BoxDecoration(
                    gradient: canProceed()
                        ? const LinearGradient(
                            colors: [
                              AppColors.primary,
                              AppColors.primaryDark,
                            ],
                          )
                        : null,
                    color: canProceed()
                        ? null
                        : Colors.grey.shade200,
                    borderRadius: BorderRadius.circular(30),
                  ),
                  child: Center(
                    child: isLoading
                        ? const CircularProgressIndicator(
                            color: Colors.white)
                        : Text(
                            currentStep == totalSteps - 1
                                ? "Let's Go! 🔥"
                                : "Next →",
                            style: TextStyle(
                              color: canProceed()
                                  ? Colors.white
                                  : Colors.grey,
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }


  Widget _buildProgressBar() {
    return SizedBox(
      height: 4,
      child: Row(
        children: List.generate(totalSteps, (index) {
          return Expanded(
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 1),
              decoration: BoxDecoration(
                gradient: index <= currentStep
                    ? const LinearGradient(
                        colors: [
                          AppColors.primary,
                          AppColors.primaryDark,
                        ],
                      )
                    : null,
                color: index <= currentStep
                    ? null
                    : Colors.grey.shade200,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          );
        }),
      ),
    );
  }

  Widget _buildCurrentStep() {
    if (currentStep >= activeSteps.length) return const SizedBox();
    switch (activeSteps[currentStep]) {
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
      case SetupStep.location:
        return _buildLocationStep();
      case SetupStep.photo:
        return _buildPhotoStep();
    }
  }


  Widget _buildNameStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 32),
        const Text(
          "What's your\nfirst name?",
          style: TextStyle(
              fontSize: 32, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        const Text(
          "This is how you'll appear on SparkMate.",
          style: TextStyle(color: Colors.grey, fontSize: 15),
        ),
        const SizedBox(height: 40),
        TextField(
          controller: nameController,
          autofocus: true,
          onChanged: (_) => setState(() {}),
          style: const TextStyle(fontSize: 22),
          decoration: const InputDecoration(
            hintText: "Your name",
            border: InputBorder.none,
            enabledBorder: UnderlineInputBorder(
              borderSide: BorderSide(color: Colors.grey),
            ),
            focusedBorder: UnderlineInputBorder(
              borderSide: BorderSide(
                  color: AppColors.primary, width: 2),
            ),
          ),
        ),
        const SizedBox(height: 16),
        const Text(
          "Use your real name — authenticity attracts authenticity ✨",
          style: TextStyle(color: Colors.grey, fontSize: 13),
        ),
      ],
    );
  }

  Widget _buildBirthdayStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 32),
        const Text(
          "Your birthday? 🎂",
          style: TextStyle(
              fontSize: 32, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        const Text(
          "Your profile shows your age, not your birth date.",
          style: TextStyle(color: Colors.grey, fontSize: 15),
        ),
        const SizedBox(height: 40),
        GestureDetector(
          onTap: () async {
            final picked = await showDatePicker(
              context: context,
              initialDate: DateTime(2000, 1, 1),
              firstDate: DateTime(1950),
              lastDate: DateTime.now()
                  .subtract(const Duration(days: 365 * 18)),
              builder: (context, child) {
                return Theme(
                  data: Theme.of(context).copyWith(
                    colorScheme: const ColorScheme.light(
                      primary: AppColors.primary,
                    ),
                  ),
                  child: child!,
                );
              },
            );
            if (picked != null) {
              setState(() => birthday = picked);
            }
          },
          child: Container(
            padding: const EdgeInsets.symmetric(
                horizontal: 20, vertical: 18),
            decoration: BoxDecoration(
              color: AppColors.surfaceAlt(context),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: birthday != null
                    ? AppColors.primary
                    : AppColors.divider(context),
              ),
            ),
            child: Row(
              children: [
                const Icon(Icons.cake_outlined,
                    color: AppColors.primary),
                const SizedBox(width: 12),
                Text(
                  birthday != null
                      ? "${birthday!.day}/${birthday!.month}/${birthday!.year}  •  Age $age"
                      : "Select your birthday",
                  style: TextStyle(
                    fontSize: 16,
                    color: birthday != null
                        ? AppColors.textPrimary(context)
                        : AppColors.textTertiary(context),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (birthday != null && age < 18) ...[
          const SizedBox(height: 12),
          const Text(
            "You must be 18 or older to use SparkMate",
            style: TextStyle(color: Colors.red, fontSize: 13),
          ),
        ],
      ],
    );
  }

  Widget _buildGenderStep() {
    final genders = [
      {"emoji": "👨", "label": "Man"},
      {"emoji": "👩", "label": "Woman"},
      {"emoji": "🧑", "label": "Non-binary"},
      {"emoji": "🌈", "label": "Other"},
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 32),
        const Text(
          "How do you\nidentify?",
          style: TextStyle(
              fontSize: 32, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        const Text(
          "Select what feels right for you.",
          style: TextStyle(color: Colors.grey, fontSize: 15),
        ),
        const SizedBox(height: 32),
        ...genders.map((g) => _buildSelectTile(
              emoji: g["emoji"]!,
              label: g["label"]!,
              selected: selectedGender == g["label"],
              onTap: () =>
                  setState(() => selectedGender = g["label"]!),
            )),
      ],
    );
  }

  Widget _buildInterestedInStep() {
    final options = [
      {"emoji": "👨", "label": "Men"},
      {"emoji": "👩", "label": "Women"},
      {"emoji": "🧑", "label": "Non-binary people"},
      {"emoji": "💞", "label": "Everyone"},
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 32),
        const Text(
          "Who do you\nwant to meet?",
          style: TextStyle(
              fontSize: 32, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        const Text(
          "This helps us find the right people for you.",
          style: TextStyle(color: Colors.grey, fontSize: 15),
        ),
        const SizedBox(height: 32),
        ...options.map((o) => _buildSelectTile(
              emoji: o["emoji"]!,
              label: o["label"]!,
              selected: selectedInterestedIn == o["label"],
              onTap: () => setState(
                  () => selectedInterestedIn = o["label"]!),
            )),
      ],
    );
  }

  Widget _buildLookingForStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 32),
        const Text(
          "What are you\nlooking for?",
          style: TextStyle(
              fontSize: 32, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        const Text(
          "No wrong answers — be honest with yourself.",
          style: TextStyle(color: Colors.grey, fontSize: 15),
        ),
        const SizedBox(height: 24),
        GridView.count(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisCount: 2,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
          childAspectRatio: 1.4,
          children: lookingForOptions.map((o) {
            final selected = selectedLookingFor == o["label"];
            return GestureDetector(
              onTap: () => setState(
                  () => selectedLookingFor = o["label"]!),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                decoration: BoxDecoration(
                  color: selected
                      ? AppColors.primaryLight
                      : Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: selected
                        ? AppColors.primary
                        : AppColors.divider(context),
                    width: selected ? 2 : 1,
                  ),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(o["emoji"]!,
                        style: const TextStyle(fontSize: 28)),
                    const SizedBox(height: 8),
                    Text(
                      o["label"]!,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: selected
                            ? AppColors.themePrimary(context)
                            : AppColors.textPrimary(context),
                      ),
                    ),
                  ],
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
        const SizedBox(height: 32),
        const Text(
          "Your lifestyle ✨",
          style: TextStyle(
              fontSize: 32, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        const Text(
          "Select all that describe you.",
          style: TextStyle(color: Colors.grey, fontSize: 15),
        ),
        const SizedBox(height: 24),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: lifestyleOptions.map((o) {
            final selected =
                selectedLifestyle.contains(o["label"]);
            return GestureDetector(
              onTap: () {
                setState(() {
                  if (selected) {
                    selectedLifestyle.remove(o["label"]);
                  } else {
                    selectedLifestyle.add(o["label"]!);
                  }
                });
              },
              child: _buildChipOption(
                  context, o["emoji"]!, o["label"]!, selected),
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _buildPersonalityStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 32),
        const Text(
          "Your personality 🧬",
          style: TextStyle(
              fontSize: 32, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        const Text(
          "Pick up to 4 that describe you best.",
          style: TextStyle(color: Colors.grey, fontSize: 15),
        ),
        const SizedBox(height: 24),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: personalityOptions.map((o) {
            final selected =
                selectedPersonality.contains(o["label"]);
            return GestureDetector(
              onTap: () {
                setState(() {
                  if (selected) {
                    selectedPersonality.remove(o["label"]);
                  } else if (selectedPersonality.length < 4) {
                    selectedPersonality.add(o["label"]!);
                  }
                });
              },
              child: _buildChipOption(
                  context, o["emoji"]!, o["label"]!, selected),
            );
          }).toList(),
        ),
        const SizedBox(height: 24),
        const Text(
          "Add a short bio (optional)",
          style: TextStyle(
              fontWeight: FontWeight.bold, fontSize: 16),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: bioController,
          maxLines: 3,
          maxLength: 150,
          decoration: InputDecoration(
            hintText: "Tell people something fun about you...",
            border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12)),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(
                  color: AppColors.primary, width: 2),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildLocationStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          "Where are you?",
          style: TextStyle(fontSize: 32, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        const Text(
          "We use your location to find potential matches nearby.",
          style: TextStyle(fontSize: 16, color: Colors.grey),
        ),
        const SizedBox(height: 40),
        Center(
          child: Container(
            padding: const EdgeInsets.all(30),
            decoration: const BoxDecoration(
              color: AppColors.primaryLight,
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.location_on, size: 80, color: AppColors.primary),
          ),
        ),
        const SizedBox(height: 40),
        if (locationCity != null)
          Center(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.check_circle, color: Colors.green),
                const SizedBox(width: 8),
                Text(
                  locationCity!,
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
              ],
            ),
          )
        else
          Center(
            child: ElevatedButton.icon(
              onPressed: () async {
                setState(() => isLoading = true);
                final position = await LocationService.getCurrentPosition();
                if (position != null) {
                  final city = await LocationService.getCityName(position);
                  if (mounted) {
                    setState(() {
                      locationCity = city ?? "Unknown Location";
                      latitude = position.latitude;
                      longitude = position.longitude;
                      isLoading = false;
                    });
                  }
                } else {
                  if (mounted) {
                    setState(() => isLoading = false);
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text("Could not get location. Please enable GPS and allow permissions.")),
                    );
                  }
                }
              },
              icon: const Icon(Icons.my_location),
              label: const Text("Allow Location"),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                padding: const EdgeInsets.symmetric(horizontal: 30, vertical: 15),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildPhotoStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 32),
        const Text(
          "Add your photo 📸",
          style: TextStyle(
              fontSize: 32, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        const Text(
          "Profiles with photos get 10x more matches!",
          style: TextStyle(color: Colors.grey, fontSize: 15),
        ),
        const SizedBox(height: 40),
        Center(
          child: GestureDetector(
            onTap: pickImage,
            child: Container(
              width: 200,
              height: 260,
              decoration: BoxDecoration(
                color: AppColors.surfaceAlt(context),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: imageFile != null
                      ? AppColors.primary
                      : AppColors.divider(context),
                  width: 2,
                ),
              ),
              child: imageFile != null
                  ? ClipRRect(
                      borderRadius: BorderRadius.circular(18),
                      child: Image.file(imageFile!,
                          fit: BoxFit.cover),
                    )
                  : Column(
                      mainAxisAlignment:
                          MainAxisAlignment.center,
                      children: [
                        Container(
                          width: 60,
                          height: 60,
                          decoration: const BoxDecoration(
                            color: AppColors.primary,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.add,
                              color: Colors.white, size: 32),
                        ),
                        const SizedBox(height: 16),
                        const Text(
                          "Tap to add photo",
                          style: TextStyle(
                              color: Colors.grey, fontSize: 15),
                        ),
                      ],
                    ),
            ),
          ),
        ),
        const SizedBox(height: 20),
        const Center(
          child: Text(
            "You can add more photos later",
            style: TextStyle(color: Colors.grey, fontSize: 13),
          ),
        ),
      ],
    );
  }

  Widget _buildSelectTile({
    required String emoji,
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.symmetric(
            horizontal: 20, vertical: 16),
        decoration: BoxDecoration(
          color: selected
              ? AppColors.primaryLight
              : Colors.grey.shade100,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected
                ? AppColors.primary
                : AppColors.divider(context),
            width: selected ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            Text(emoji,
                style: const TextStyle(fontSize: 22)),
            const SizedBox(width: 16),
            Text(
              label,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w500,
                color: selected
                    ? AppColors.themePrimary(context)
                    : AppColors.textPrimary(context),
              ),
            ),
            const Spacer(),
            if (selected)
              Icon(Icons.check_circle,
                  color: AppColors.themePrimary(context), size: 22),
          ],
        ),
      ),
    );
  }

  Widget _buildChipOption(
      BuildContext context, String emoji, String label, bool selected) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      padding: const EdgeInsets.symmetric(
          horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: selected
            ? AppColors.themePrimaryLight(context)
            : AppColors.surfaceAlt(context),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: selected
              ? AppColors.themePrimary(context)
              : AppColors.divider(context),
          width: selected ? 2 : 1,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(emoji,
              style: const TextStyle(fontSize: 16)),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: selected
                  ? AppColors.themePrimary(context)
                  : AppColors.textPrimary(context),
            ),
          ),
        ],
      ),
    );
  }
}