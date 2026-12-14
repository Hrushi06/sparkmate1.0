import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:sparkmate/theme/app_colors.dart';
import 'package:sparkmate/services/match_service.dart';

class ReportScreen extends StatefulWidget {
  final String reportedUserId;
  final String reportedUserName;

  const ReportScreen({
    super.key,
    required this.reportedUserId,
    required this.reportedUserName,
  });

  @override
  State<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends State<ReportScreen> {
  String selectedReason = "Inappropriate photos";
  bool isLoading = false;
  final _details = TextEditingController();

  /// Must match `REPORT_REASONS` in functions/index.js and firestore.rules.
  static const childSafetyReason = "Underage or child safety";

  final reasons = const [
    childSafetyReason,
    "Inappropriate photos",
    "Sexual or explicit messages",
    "Harassment or threats",
    "Scam or asking for money",
    "Fake profile",
    "Spam",
    "Other",
  ];

  @override
  void dispose() {
    _details.dispose();
    super.dispose();
  }

  Future<void> blockUser() async {
    setState(() => isLoading = true);
    final uid = FirebaseAuth.instance.currentUser!.uid;
    // The server records the block and removes the match, likes and chat.
    try {
      await MatchService().blockUser(uid, widget.reportedUserId);
    } catch (e) {
      setState(() => isLoading = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Couldn't block user: $e")),
        );
      }
      return;
    }
    setState(() => isLoading = false);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text(
                "${widget.reportedUserName} has been blocked")),
      );
      Navigator.pop(context, "blocked");
    }
  }

  Future<void> reportUser() async {
    setState(() => isLoading = true);
    final uid = FirebaseAuth.instance.currentUser!.uid;
    try {
      // The onReportCreated function prioritises it for review.
      await FirebaseFirestore.instance.collection("reports").add({
        "reportedBy": uid,
        "reportedUser": widget.reportedUserId,
        "reason": selectedReason,
        "details": _details.text.trim(),
        "timestamp": FieldValue.serverTimestamp(),
      });
      // The server records the block and removes the match, likes and chat.
      await MatchService().blockUser(uid, widget.reportedUserId);
    } catch (e) {
      setState(() => isLoading = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Couldn't send the report: $e")),
        );
      }
      return;
    }
    setState(() => isLoading = false);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content:
                Text("Report submitted. User has been blocked.")),
      );
      Navigator.pop(context, "blocked");
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background(context),
      appBar: AppBar(
        title: Text("Report ${widget.reportedUserName}", style: TextStyle(color: AppColors.textPrimary(context))),
        backgroundColor: AppColors.surface(context),
        foregroundColor: AppColors.textPrimary(context),
        elevation: 0,
      ),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              "Why are you reporting this user?",
              style: TextStyle(
                  fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            Expanded(
              child: ListView(
                children: [
                  ...reasons.map(
                    (reason) => RadioListTile<String>(
                      contentPadding: EdgeInsets.zero,
                      title: Text(reason, style: TextStyle(color: AppColors.textPrimary(context))),
                      value: reason,
                      groupValue: selectedReason,
                      activeColor: AppColors.themePrimary(context),
                      onChanged: (v) =>
                          setState(() => selectedReason = v!),
                    ),
                  ),
                  if (selectedReason == childSafetyReason)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(
                        "Child safety reports are reviewed first. If a child is "
                        "in immediate danger, call 112 or report at cybercrime.gov.in.",
                        style: TextStyle(color: AppColors.textSecondary(context), fontSize: 13),
                      ),
                    ),
                  TextField(
                    controller: _details,
                    maxLength: 500,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      hintText: "Anything else we should know? (optional)",
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: Colors.red),
                      padding:
                          const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14)),
                    ),
                    onPressed: isLoading ? null : blockUser,
                    child: const Text("Block Only",
                        style: TextStyle(color: Colors.red)),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.red,
                      padding:
                          const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14)),
                    ),
                    onPressed: isLoading ? null : reportUser,
                    child: isLoading
                        ? const CircularProgressIndicator(
                            color: Colors.white)
                        : const Text("Report & Block"),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}