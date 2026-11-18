import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:sparkmate/screens/premium_paywall_screen.dart';
import 'package:sparkmate/theme/app_colors.dart';

class FilterScreen extends StatefulWidget {
  const FilterScreen({super.key});

  @override
  State<FilterScreen> createState() => _FilterScreenState();
}

class _FilterScreenState extends State<FilterScreen> {
  String interestedIn = "Everyone";
  RangeValues ageRange = const RangeValues(18, 35);
  double minHeight = 140;
  double maxDistance = 50; // miles
  
  String religionFilter = "Any";
  String smokingFilter = "Any";
  String educationFilter = "Any";
  String professionFilter = "Any";
  String interestFilter = "";

  bool isPremium = false;
  bool isLoading = false;

  final List<String> religionOptions = [
    "Any", "Christian", "Muslim", "Hindu", "Buddhist", 
    "Jewish", "Spiritual", "Agnostic", "Atheist", "Other"
  ];

  final List<String> smokingOptions = [
    "Any", "Yes", "No", "Sometimes"
  ];

  final List<String> educationOptions = [
    "Any", "High School", "Bachelors", "Masters", "PhD", "Other"
  ];

  final List<String> professionOptions = [
    "Any", "Tech", "Healthcare", "Business", "Arts", "Student", "Other"
  ];

  final TextEditingController _interestController = TextEditingController();

  @override
  void initState() {
    super.initState();
    loadFilters();
  }

  Future<void> loadFilters() async {
    final uid = FirebaseAuth.instance.currentUser!.uid;
    final doc = await FirebaseFirestore.instance.collection("users").doc(uid).get();
    final data = doc.data();
    
    if (data != null) {
      final premiumStatus = data["isPremium"] == true;
      
      setState(() {
        isPremium = premiumStatus;
        if (data["filters"] != null) {
          final String rawInterestedIn = data["filters"]["interestedIn"] ?? "Everyone";
          if (rawInterestedIn == "Man") {
            interestedIn = "Men";
          } else if (rawInterestedIn == "Woman") {
            interestedIn = "Women";
          } else if (rawInterestedIn == "Other" || rawInterestedIn == "Non-binary") {
            interestedIn = "Non-binary people";
          } else {
            interestedIn = rawInterestedIn;
          }
          ageRange = RangeValues(
            (data["filters"]["minAge"] ?? 18).toDouble(),
            (data["filters"]["maxAge"] ?? 35).toDouble(),
          );
          minHeight = (data["filters"]["minHeight"] ?? 140).toDouble();
          maxDistance = (data["filters"]["maxDistance"] ?? 50).toDouble();
          religionFilter = data["filters"]["religion"] ?? "Any";
          smokingFilter = data["filters"]["smoking"] ?? "Any";
          educationFilter = data["filters"]["education"] ?? "Any";
          professionFilter = data["filters"]["profession"] ?? "Any";
          interestFilter = data["filters"]["interest"] ?? "";
          _interestController.text = interestFilter;
        }
      });
    }
  }

  Future<void> saveFilters() async {
    setState(() => isLoading = true);
    final uid = FirebaseAuth.instance.currentUser!.uid;
    await FirebaseFirestore.instance.collection("users").doc(uid).set({
      "filters": {
        "interestedIn": interestedIn,
        "minAge": ageRange.start.round(),
        "maxAge": ageRange.end.round(),
        "minHeight": minHeight.round(),
        "maxDistance": maxDistance.round(),
        "religion": religionFilter,
        "smoking": smokingFilter,
        "education": educationFilter,
        "profession": professionFilter,
        "interest": _interestController.text.trim().toLowerCase(),
      }
    }, SetOptions(merge: true));
    
    setState(() => isLoading = false);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Filters saved ✅")),
      );
      Navigator.pop(context, true);
    }
  }

  void _handlePremiumFilterChange(String type, String? newValue) {
    if (!isPremium) {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const PremiumPaywallScreen()),
      ).then((purchased) {
        if (purchased == true) {
          setState(() {
            isPremium = true;
            _applyPremiumFilter(type, newValue);
          });
        }
      });
      return;
    }

    setState(() {
      _applyPremiumFilter(type, newValue);
    });
  }

  void _applyPremiumFilter(String type, String? newValue) {
    if (type == 'religion') religionFilter = newValue ?? "Any";
    if (type == 'smoking') smokingFilter = newValue ?? "Any";
    if (type == 'education') educationFilter = newValue ?? "Any";
    if (type == 'profession') professionFilter = newValue ?? "Any";
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background(context),
      appBar: AppBar(
        title: const Text("Discovery Filters", style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: AppColors.surface(context),
        foregroundColor: AppColors.textPrimary(context),
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text("Show Me", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.textPrimary(context))),
            const SizedBox(height: 12),
            ...["Everyone", "Men", "Women", "Non-binary people"].map(
              (option) => RadioListTile<String>(
                title: Text(option, style: TextStyle(color: AppColors.textSecondary(context))),
                value: option,
                groupValue: interestedIn,
                activeColor: AppColors.themePrimary(context),
                onChanged: (v) => setState(() => interestedIn = v!),
              ),
            ),
            
            Divider(height: 48, color: AppColors.divider(context)),

            // Distance
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text("Maximum Distance", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.textPrimary(context))),
                Text(
                  "${maxDistance.round()} miles",
                  style: TextStyle(color: AppColors.themePrimary(context), fontWeight: FontWeight.bold, fontSize: 16),
                ),
              ],
            ),
            Slider(
              value: maxDistance,
              min: 5, max: 100,
              divisions: 95,
              activeColor: AppColors.themePrimary(context),
              inactiveColor: AppColors.themePrimaryLight(context),
              label: "${maxDistance.round()} miles",
              onChanged: (val) => setState(() => maxDistance = val),
            ),

            Divider(height: 48, color: AppColors.divider(context)),

            // Age Range
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text("Age Range", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.textPrimary(context))),
                Text(
                  "${ageRange.start.round()} – ${ageRange.end.round()}",
                  style: TextStyle(color: AppColors.themePrimary(context), fontWeight: FontWeight.bold, fontSize: 16),
                ),
              ],
            ),
            RangeSlider(
              values: ageRange,
              min: 18, max: 60,
              divisions: 42,
              activeColor: AppColors.themePrimary(context),
              inactiveColor: AppColors.themePrimaryLight(context),
              labels: RangeLabels(ageRange.start.round().toString(), ageRange.end.round().toString()),
              onChanged: (values) => setState(() => ageRange = values),
            ),

            Divider(height: 48, color: AppColors.divider(context)),

            // Minimum Height
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text("Minimum Height", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.textPrimary(context))),
                Text(
                  minHeight == 140 ? "Any" : "${minHeight.round()} cm +",
                  style: TextStyle(color: AppColors.themePrimary(context), fontWeight: FontWeight.bold, fontSize: 16),
                ),
              ],
            ),
            Slider(
              value: minHeight,
              min: 140, max: 220,
              divisions: 80,
              activeColor: AppColors.themePrimary(context),
              inactiveColor: AppColors.themePrimaryLight(context),
              label: minHeight == 140 ? "Any" : "${minHeight.round()} cm",
              onChanged: (val) => setState(() => minHeight = val),
            ),

            Divider(height: 48, color: AppColors.divider(context)),

            // Interests
            Text("Must Have Interest", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.textPrimary(context))),
            const SizedBox(height: 8),
            Text("Type a specific interest (e.g. Travel, Gym) to only see users who share it.", style: TextStyle(color: AppColors.textSecondary(context), fontSize: 13)),
            const SizedBox(height: 12),
            TextField(
              controller: _interestController,
              decoration: InputDecoration(
                hintText: "Enter an interest...",
                filled: true,
                fillColor: AppColors.inputFill(context),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                prefixIcon: const Icon(Icons.star_border),
              ),
            ),

            Divider(height: 48, color: AppColors.divider(context)),

            // Advanced Premium Dealbreakers
            Row(
              children: [
                Text("Advanced Dealbreakers", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.textPrimary(context))),
                const SizedBox(width: 8),
                if (!isPremium)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(color: Colors.amber, borderRadius: BorderRadius.circular(10)),
                    child: const Text("PREMIUM", style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold)),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text("Filter out profiles that don't match your lifestyle.", style: TextStyle(color: AppColors.textSecondary(context), fontSize: 13)),
            const SizedBox(height: 20),

            _buildPremiumDropdown("Education", educationFilter, educationOptions, (v) => _handlePremiumFilterChange('education', v)),
            const SizedBox(height: 16),
            _buildPremiumDropdown("Profession", professionFilter, professionOptions, (v) => _handlePremiumFilterChange('profession', v)),
            const SizedBox(height: 16),
            _buildPremiumDropdown("Religion", religionFilter, religionOptions, (v) => _handlePremiumFilterChange('religion', v)),
            const SizedBox(height: 16),
            _buildPremiumDropdown("Smoking", smokingFilter, smokingOptions, (v) => _handlePremiumFilterChange('smoking', v)),

            const SizedBox(height: 40),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.themePrimary(context),
                minimumSize: const Size(double.infinity, 52),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              onPressed: isLoading ? null : saveFilters,
              child: isLoading
                  ? const CircularProgressIndicator(color: Colors.white)
                  : const Text("Apply Filters", style: TextStyle(fontSize: 16, color: Colors.white, fontWeight: FontWeight.bold)),
            ),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  Widget _buildPremiumDropdown(String label, String value, List<String> options, ValueChanged<String?> onChanged) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(fontWeight: FontWeight.bold, color: AppColors.textSecondary(context))),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: AppColors.surfaceAlt(context),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.divider(context)),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: value,
              isExpanded: true,
              icon: Icon(isPremium ? Icons.arrow_drop_down : Icons.lock, color: isPremium ? AppColors.textSecondary(context) : Colors.amber),
              dropdownColor: AppColors.surface(context),
              style: TextStyle(color: AppColors.textPrimary(context)),
              items: options.map((opt) => DropdownMenuItem(value: opt, child: Text(opt))).toList(),
              onChanged: onChanged,
            ),
          ),
        ),
      ],
    );
  }
}