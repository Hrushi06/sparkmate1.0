import 'package:flutter/material.dart';
import 'package:sparkmate/services/backend.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:sparkmate/services/location_service.dart';
import 'package:sparkmate/screens/photo_manager_screen.dart';
import 'package:sparkmate/theme/app_colors.dart';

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
  final heightController = TextEditingController();
  final educationController = TextEditingController();
  final occupationController = TextEditingController();
  final languagesController = TextEditingController();

  String? selectedGender;
  String? selectedLookingFor;
  String? selectedReligion;
  String? selectedSmoking;
  String? selectedDrinking;
  String? selectedWorkout;
  bool isLoading = false;
  List<String> selectedInterests = [];
  List<String> selectedHobbies = [];
  double? latitude;
  double? longitude;
  List<Map<String, dynamic>> userPrompts = [];
  List<String> userPhotos = [];

  final List<String> availablePrompts = [
    "A shower thought I recently had...",
    "I geek out on...",
    "My most controversial opinion is...",
    "Two truths and a lie...",
    "The way to win me over is...",
    "I'm looking for someone who...",
    "A random fact I love is...",
  ];

  final List<String> genderOptions = [
    "Man", "Woman", "Non-binary", "Other"
  ];

  final List<String> lookingForOptions = [
    "Something serious",
    "Something casual",
    "Long-term, open to short",
    "Short-term, open to long",
    "New friends",
    "Still figuring it out",
  ];

  final List<String> religionOptions = [
    "Christian", "Muslim", "Hindu", "Buddhist", 
    "Jewish", "Spiritual", "Agnostic", "Atheist", "Other"
  ];

  final List<String> smokingOptions = [
    "Yes", "No", "Sometimes"
  ];

  final List<String> drinkingOptions = [
    "Yes", "No", "Socially"
  ];

  final List<String> workoutOptions = [
    "Daily", "Sometimes", "Never"
  ];

  final List<String> allInterests = [
    "🎨 Art", "✍️ Writing", "🍜 Foodie", "⛺ Camping",
    "🏙️ City breaks", "🎵 Music", "📚 Reading", "🏋️ Fitness",
    "✈️ Travel", "🎮 Gaming", "🐾 Pets", "🍳 Cooking",
    "📸 Photography", "🧘 Yoga", "🎬 Movies", "🌿 Nature",
  ];

  final List<String> allHobbies = [
    "🎸 Guitar", "👗 Fashion", "🍷 Wine tasting", "💃 Dancing",
    "🎤 Karaoke", "🏄 Surfing", "🎭 Theater", "🧩 Puzzles",
    "🔭 Astronomy", "🪴 Gardening", "🛹 Skateboarding", "🚲 Cycling",
  ];

  @override
  void initState() {
    super.initState();
    loadProfile();
  }

  Future<void> loadProfile() async {
    final uid = FirebaseAuth.instance.currentUser!.uid;
    final doc = await FirebaseFirestore.instance
        .collection("users")
        .doc(uid)
        .get();
    final data = doc.data();
    if (data != null) {
      nameController.text = data["name"] ?? "";
      bioController.text = data["bio"] ?? "";
      ageController.text = data["age"]?.toString() ?? "";
      locationController.text = data["location"] ?? "";
      heightController.text = data["height"] ?? "";
      educationController.text = data["education"] ?? "";
      occupationController.text = data["occupation"] ?? "";
      languagesController.text = data["languages"] ?? "";
      latitude = data["latitude"];
      longitude = data["longitude"];

      // Safe gender loading
      final gender = data["gender"] ?? "";
      final mappedGender = _mapGender(gender);
      setState(() {
        selectedGender = genderOptions.contains(mappedGender)
            ? mappedGender
            : null;
        final lf = data["lookingFor"] ?? "";
        selectedLookingFor = lookingForOptions.contains(lf) ? lf : null;
        
        final rel = data["religion"] ?? "";
        selectedReligion = religionOptions.contains(rel) ? rel : null;

        final smo = data["smoking"] ?? "";
        selectedSmoking = smokingOptions.contains(smo) ? smo : null;

        final drk = data["drinking"] ?? "";
        selectedDrinking = drinkingOptions.contains(drk) ? drk : null;

        final wrk = data["workout"] ?? "";
        selectedWorkout = workoutOptions.contains(wrk) ? wrk : null;

        selectedInterests = List<String>.from(data["interests"] ?? []);
        selectedHobbies = List<String>.from(data["hobbies"] ?? []);
        
        if (data["prompts"] != null) {
          userPrompts = List<Map<String, dynamic>>.from(data["prompts"]);
        }

        final List<String> list = List<String>.from(data['photos'] ?? []);
        final String? main = data['photoUrl'] as String?;
        if (main != null && main.isNotEmpty && !list.contains(main)) {
          list.insert(0, main);
        }
        userPhotos = list;
      });
    }
  }

  // Map old values to new ones
  String _mapGender(String gender) {
    switch (gender.toLowerCase()) {
      case "male": return "Man";
      case "female": return "Woman";
      case "man": return "Man";
      case "woman": return "Woman";
      default: return gender;
    }
  }

  bool _validAge(String text) {
    final value = int.tryParse(text.trim());
    return value != null && value >= 18 && value <= 100;
  }

  Future<void> saveProfile() async {
    setState(() => isLoading = true);
    final uid = FirebaseAuth.instance.currentUser!.uid;
    try {
      await FirebaseFirestore.instance
          .collection("users")
          .doc(uid)
          .update({
        "name": nameController.text.trim(),
        "bio": bioController.text.trim(),
        // Ages under 18 are rejected by the security rules; keep the old one.
        if (_validAge(ageController.text)) "age": int.parse(ageController.text.trim()),
        "gender": selectedGender ?? "",
        "location": locationController.text.trim(),
        "latitude": Backend.coarse(latitude),
        "longitude": Backend.coarse(longitude),
        "height": heightController.text.trim(),
        "education": educationController.text.trim(),
        "occupation": occupationController.text.trim(),
        "languages": languagesController.text.trim(),
        "lookingFor": selectedLookingFor ?? "",
        "religion": selectedReligion ?? "",
        "smoking": selectedSmoking ?? "",
        "drinking": selectedDrinking ?? "",
        "workout": selectedWorkout ?? "",
        "interests": selectedInterests,
        "hobbies": selectedHobbies,
        "prompts": userPrompts,
      });
      setState(() => isLoading = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Profile updated ✅"),
            backgroundColor: AppColors.primary,
          ),
        );
        Navigator.pop(context);
      }
    } catch (e) {
      setState(() => isLoading = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Error: $e")),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background(context),
      appBar: AppBar(
        title: Text("Edit Profile",
            style: TextStyle(fontWeight: FontWeight.bold, color: AppColors.textPrimary(context))),
        backgroundColor: AppColors.surface(context),
        foregroundColor: AppColors.textPrimary(context),
        elevation: 0,
        automaticallyImplyLeading: true,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildPhotoStrip(),
            const SizedBox(height: 24),
            const Text("Basic Info", style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 14),
            _buildField("Name", nameController),
            const SizedBox(height: 14),
            _buildField("Age", ageController,
                type: TextInputType.number),
            const SizedBox(height: 14),
            _buildField("Height (e.g. 170 cm)", heightController),
            const SizedBox(height: 14),
            _buildLocationField(),
            const SizedBox(height: 14),
            _buildDropdown("Gender", selectedGender, genderOptions,
                (v) => setState(() => selectedGender = v)),
            const SizedBox(height: 14),
            _buildDropdown("I'm looking for", selectedLookingFor,
                lookingForOptions,
                (v) => setState(() => selectedLookingFor = v)),
            const SizedBox(height: 14),
            _buildDropdown("Religion", selectedReligion,
                religionOptions,
                (v) => setState(() => selectedReligion = v)),
            const SizedBox(height: 14),
            _buildDropdown("Smoking", selectedSmoking,
                smokingOptions,
                (v) => setState(() => selectedSmoking = v)),
            const SizedBox(height: 14),
            _buildField("Bio", bioController, maxLines: 3),
            const SizedBox(height: 20),
            const Text("My Interests",
                style: TextStyle(
                    fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            Text("Select up to 6",
                style:
                    TextStyle(color: AppColors.textSecondary(context), fontSize: 13)),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: allInterests.map((interest) {
                final selected =
                    selectedInterests.contains(interest);
                return GestureDetector(
                  onTap: () {
                    setState(() {
                      if (selected) {
                        selectedInterests.remove(interest);
                      } else if (selectedInterests.length < 6) {
                        selectedInterests.add(interest);
                      }
                    });
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(
                      color: selected
                          ? AppColors.themePrimary(context)
                          : AppColors.surfaceAlt(context),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: selected
                            ? AppColors.themePrimary(context)
                            : AppColors.divider(context),
                      ),
                    ),
                    child: Text(
                      interest,
                      style: TextStyle(
                        color: selected
                            ? Colors.white
                            : AppColors.textPrimary(context),
                        fontSize: 13,
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 20),
            const Text("My Hobbies",
                style: TextStyle(
                    fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            Text("Select up to 6",
                style:
                    TextStyle(color: AppColors.textSecondary(context), fontSize: 13)),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: allHobbies.map((hobby) {
                final selected =
                    selectedHobbies.contains(hobby);
                return GestureDetector(
                  onTap: () {
                    setState(() {
                      if (selected) {
                        selectedHobbies.remove(hobby);
                      } else if (selectedHobbies.length < 6) {
                        selectedHobbies.add(hobby);
                      }
                    });
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(
                      color: selected
                          ? AppColors.themePrimary(context)
                          : AppColors.surfaceAlt(context),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: selected
                            ? AppColors.themePrimary(context)
                            : AppColors.divider(context),
                      ),
                    ),
                    child: Text(
                      hobby,
                      style: TextStyle(
                        color: selected
                            ? Colors.white
                            : AppColors.textPrimary(context),
                        fontSize: 13,
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 24),
            const Text("Additional Details",
                style: TextStyle(
                    fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 14),
            _buildField("Education (e.g. B.S. in Computer Science)", educationController),
            const SizedBox(height: 14),
            _buildField("Occupation (e.g. Software Engineer)", occupationController),
            const SizedBox(height: 14),
            _buildField("Languages (e.g. English, Spanish)", languagesController),
            const SizedBox(height: 14),
            _buildDropdown("Drinking", selectedDrinking,
                drinkingOptions,
                (v) => setState(() => selectedDrinking = v)),
            const SizedBox(height: 14),
            _buildDropdown("Workout", selectedWorkout,
                workoutOptions,
                (v) => setState(() => selectedWorkout = v)),
            const SizedBox(height: 32),
            _buildPromptsSection(),
            const SizedBox(height: 32),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                minimumSize: const Size(double.infinity, 54),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)),
              ),
              onPressed: isLoading ? null : saveProfile,
              child: isLoading
                  ? const CircularProgressIndicator(
                      color: Colors.white)
                  : const Text("Save Changes",
                      style: TextStyle(fontSize: 16)),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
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
              child: const Text(
                'Manage Photos →',
                style: TextStyle(
                    color: AppColors.primary,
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
                color: AppColors.primaryLight,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.primary.withOpacity(0.4)),
              ),
              child: const Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.add_a_photo_outlined, color: AppColors.primary, size: 28),
                    SizedBox(height: 6),
                    Text('Add photos to get more matches!',
                        style: TextStyle(
                            color: AppColors.primary,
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
                        color: AppColors.primaryLight,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.primary.withOpacity(0.4)),
                      ),
                      child: const Icon(Icons.add, color: AppColors.primary, size: 26),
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
          borderSide: const BorderSide(color: AppColors.primary, width: 2),
        ),
        suffixIcon: IconButton(
          icon: const Icon(Icons.my_location, color: AppColors.primary),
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
      int maxLines = 1}) {
    return TextField(
      controller: ctrl,
      keyboardType: type,
      maxLines: maxLines,
      decoration: InputDecoration(
        labelText: label,
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12)),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide:
              const BorderSide(color: AppColors.primary, width: 2),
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
              const BorderSide(color: AppColors.primary, width: 2),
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
                  border: Border.all(color: AppColors.themePrimary(context).withOpacity(0.3)),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.02),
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
                      borderSide: const BorderSide(color: AppColors.primary, width: 2),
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
                            backgroundColor: AppColors.primary,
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