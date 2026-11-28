import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:image_picker/image_picker.dart';
import 'dart:io';
import 'dart:math';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:sparkmate/theme/app_colors.dart';

class VerificationScreen extends StatefulWidget {
  const VerificationScreen({super.key});

  @override
  State<VerificationScreen> createState() => _VerificationScreenState();
}

class _VerificationScreenState extends State<VerificationScreen> {
  final uid = FirebaseAuth.instance.currentUser!.uid;
  String verificationStatus = "unverified";
  File? selfieFile;
  bool isLoading = false;
  
  // Strict poses using custom 3D asset hand gesture illustrations
  final List<Map<String, String>> poses = [
    {"image": "assets/poses/pose_peace.png", "name": "Peace Sign"},
    {"image": "assets/poses/pose_thumbs_up.png", "name": "Thumbs Up"},
    {"image": "assets/poses/pose_ok.png", "name": "Okay Sign"},
    {"image": "assets/poses/pose_heart.png", "name": "Finger Heart"}
  ];
  late Map<String, String> targetPose;

  @override
  void initState() {
    super.initState();
    // Pick a random pose when they open the screen
    targetPose = poses[Random().nextInt(poses.length)];
    loadStatus();
  }

  Future<void> loadStatus() async {
    try {
      final doc = await FirebaseFirestore.instance.collection("users").doc(uid).get();
      if (mounted) {
        setState(() {
          verificationStatus = doc.data()?["verificationStatus"] ?? "unverified";
        });
      }
    } catch (e) {
      debugPrint("Error loading status: $e");
    }
  }

  Future<void> takeSelfie() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: ImageSource.camera,
      imageQuality: 70,
    );
    if (picked == null) return;
    setState(() => selfieFile = File(picked.path));
  }

  Future<void> submitVerification() async {
    if (selfieFile == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Please take a selfie first")),
      );
      return;
    }

    setState(() => isLoading = true);

    try {
      final ref = FirebaseStorage.instance.ref().child("verifications/$uid.jpg");

      // Upload with metadata
      final metadata = SettableMetadata(contentType: 'image/jpeg');
      final uploadTask = await ref.putFile(selfieFile!, metadata);

      if (uploadTask.state == TaskState.success) {
        final url = await ref.getDownloadURL();

        // The selfie link stays private; reviewers read it from the private
        // doc or from Storage (verifications/{uid}.jpg).
        await FirebaseFirestore.instance
            .collection("users")
            .doc(uid)
            .collection("private")
            .doc("info")
            .set({"verificationSelfie": url}, SetOptions(merge: true));
        await FirebaseFirestore.instance.collection("users").doc(uid).update({
          "verificationStatus": "pending",
          "verificationPoseRequested": targetPose["name"],
          "verificationSubmittedAt": FieldValue.serverTimestamp(),
        });

        if (mounted) {
          setState(() {
            verificationStatus = "pending";
            isLoading = false;
          });
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Text("Submitted! We'll review within 24hrs ✅"),
              backgroundColor: AppColors.success,
            ),
          );
        }
      } else {
        throw Exception("Upload failed with state: ${uploadTask.state}");
      }
    } catch (e) {
      debugPrint("Error: $e");
      if (mounted) {
        setState(() => isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Error: $e"),
            backgroundColor: AppColors.error,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background(context),
      appBar: AppBar(
        title: Text(
          "Get Verified ✅",
          style: TextStyle(fontWeight: FontWeight.bold, color: AppColors.textPrimary(context)),
        ),
        backgroundColor: AppColors.surface(context),
        foregroundColor: AppColors.textPrimary(context),
        elevation: 0,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
          child: Column(
            children: [
              // Status banner
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: _statusColor().withOpacity(0.15),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: _statusColor().withOpacity(0.3)),
                ),
                child: Row(
                  children: [
                    Icon(_statusIcon(), color: _statusColor(), size: 28),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _statusTitle(),
                            style: TextStyle(
                              color: _statusColor(),
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                          Text(
                            _statusSubtitle(),
                            style: TextStyle(
                              color: AppColors.textSecondary(context),
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 24),

              if (verificationStatus == "unverified") ...[
                Text(
                  "Mimic this pose!",
                  style: TextStyle(
                    fontWeight: FontWeight.bold, 
                    fontSize: 22, 
                    color: AppColors.textPrimary(context),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  "To prove you're real, take a live selfie mimicking the pose below. No old photos allowed.",
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.textSecondary(context), fontSize: 14),
                ),
                const SizedBox(height: 24),
                
                // Pose Image Container
                Container(
                  width: 140,
                  height: 140,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.surfaceAlt(context),
                    border: Border.all(
                      color: AppColors.themePrimary(context).withOpacity(0.2),
                      width: 2,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.themePrimary(context).withOpacity(0.08),
                        blurRadius: 12,
                        spreadRadius: 2,
                      ),
                    ],
                  ),
                  padding: const EdgeInsets.all(12),
                  child: ClipOval(
                    child: Image.asset(
                      targetPose["image"]!,
                      fit: BoxFit.cover,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  targetPose["name"]!,
                  style: TextStyle(
                    fontSize: 18, 
                    fontWeight: FontWeight.bold, 
                    color: AppColors.themePrimary(context),
                  ),
                ),

                const SizedBox(height: 28),

                // Selfie preview
                GestureDetector(
                  onTap: takeSelfie,
                  child: Container(
                    width: 170,
                    height: 210,
                    decoration: BoxDecoration(
                      color: AppColors.surfaceAlt(context),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: selfieFile != null 
                            ? AppColors.themePrimary(context) 
                            : AppColors.divider(context),
                        width: 2,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.03),
                          blurRadius: 8,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: selfieFile != null
                        ? ClipRRect(
                            borderRadius: BorderRadius.circular(14),
                            child: Image.file(selfieFile!, fit: BoxFit.cover),
                          )
                        : Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Container(
                                width: 52,
                                height: 52,
                                decoration: BoxDecoration(
                                  color: AppColors.themePrimary(context),
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(Icons.camera_alt, color: AppColors.onThemePrimary(context), size: 28),
                              ),
                              const SizedBox(height: 12),
                              Text(
                                "Open Camera",
                                style: TextStyle(color: AppColors.textTertiary(context), fontSize: 13),
                              ),
                            ],
                          ),
                  ),
                ),
                const SizedBox(height: 32),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.themePrimary(context),
                    minimumSize: const Size(double.infinity, 54),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  onPressed: isLoading ? null : submitVerification,
                  child: isLoading
                      ? CircularProgressIndicator(color: AppColors.onThemePrimary(context))
                      : Text("Submit for Verification", style: TextStyle(fontSize: 16, color: AppColors.onThemePrimary(context), fontWeight: FontWeight.bold)),
                ),
              ],

              if (verificationStatus == "pending") ...[
                const SizedBox(height: 60),
                const Icon(Icons.hourglass_top, size: 80, color: Colors.orange),
                const SizedBox(height: 20),
                Text(
                  "Under Review",
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: AppColors.textPrimary(context)),
                ),
                const SizedBox(height: 12),
                Text(
                  "Your selfie is being reviewed against your profile photos.\nThis usually takes less than 24 hours.",
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.textSecondary(context), fontSize: 15),
                ),
                const SizedBox(height: 60),
              ],

              if (verificationStatus == "verified") ...[
                const SizedBox(height: 60),
                Icon(Icons.verified, size: 80, color: AppColors.verified),
                const SizedBox(height: 20),
                Text(
                  "You're Verified! ✅",
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: AppColors.textPrimary(context)),
                ),
                const SizedBox(height: 12),
                Text(
                  "Your profile now shows a blue verified badge.\nThis builds trust and gets more matches!",
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.textSecondary(context), fontSize: 15),
                ),
                const SizedBox(height: 60),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Color _statusColor() {
    switch (verificationStatus) {
      case "verified":
        return AppColors.success;
      case "pending":
        return Colors.orange;
      case "rejected":
        return AppColors.error;
      default:
        return AppColors.textTertiary(context);
    }
  }

  IconData _statusIcon() {
    switch (verificationStatus) {
      case "verified":
        return Icons.verified;
      case "pending":
        return Icons.hourglass_top;
      case "rejected":
        return Icons.error_outline;
      default:
        return Icons.shield_outlined;
    }
  }

  String _statusTitle() {
    switch (verificationStatus) {
      case "verified":
        return "Verified Profile";
      case "pending":
        return "Verification Pending";
      case "rejected":
        return "Not Approved";
      default:
        return "Not Verified";
    }
  }

  String _statusSubtitle() {
    switch (verificationStatus) {
      case "verified":
        return "You have a blue verified badge ✅";
      case "pending":
        return "Under review — usually 24hrs";
      case "rejected":
        return "We couldn't match your selfie to your photos. Please try again.";
      default:
        return "Verify to get more matches";
    }
  }
}