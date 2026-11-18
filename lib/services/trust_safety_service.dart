import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:sparkmate/services/match_service.dart';

class TrustSafetyService {
  static Future<void> showBlockReportMenu(BuildContext context, String targetUserId, String targetUserName) async {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.block, color: Colors.orange),
                title: Text("Block $targetUserName"),
                subtitle: const Text("You won't see them again, and they won't see you."),
                onTap: () {
                  Navigator.pop(ctx);
                  _confirmBlock(context, targetUserId, targetUserName);
                },
              ),
              ListTile(
                leading: const Icon(Icons.report_problem, color: Colors.red),
                title: Text("Report $targetUserName"),
                subtitle: const Text("Report inappropriate behavior or content."),
                onTap: () {
                  Navigator.pop(ctx);
                  _showReportDialog(context, targetUserId, targetUserName);
                },
              ),
            ],
          ),
        );
      },
    );
  }

  static void _confirmBlock(BuildContext context, String targetUserId, String targetUserName) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text("Block $targetUserName?"),
        content: const Text("Are you sure? This action cannot be undone. They will be removed from your matches and feed."),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text("Cancel"),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () async {
              Navigator.pop(ctx);
              await _blockUser(context, targetUserId);
            },
            child: const Text("Block"),
          ),
        ],
      ),
    );
  }

  static Future<void> _blockUser(BuildContext context, String targetUserId) async {
    final currentUserId = FirebaseAuth.instance.currentUser?.uid;
    if (currentUserId == null) return;

    try {
      await MatchService().blockUser(currentUserId, targetUserId);

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("User blocked successfully.")),
        );
        // Pop back to the main feed if we are in chat or profile detail
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Error blocking user: $e")),
        );
      }
    }
  }

  static void _showReportDialog(BuildContext context, String targetUserId, String targetUserName) {
    final reasons = [
      "Inappropriate Content",
      "Spam or Scam",
      "Underage User",
      "Fake Profile",
      "Harassment or Hate Speech",
      "Other"
    ];

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text("Report $targetUserName"),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView.builder(
            shrinkWrap: true,
            itemCount: reasons.length,
            itemBuilder: (context, index) {
              return ListTile(
                title: Text(reasons[index]),
                onTap: () async {
                  Navigator.pop(ctx);
                  await _submitReport(context, targetUserId, reasons[index]);
                },
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text("Cancel"),
          ),
        ],
      ),
    );
  }

  static Future<void> _submitReport(BuildContext context, String targetUserId, String reason) async {
    final currentUserId = FirebaseAuth.instance.currentUser?.uid;
    if (currentUserId == null) return;

    try {
      await FirebaseFirestore.instance.collection('reports').add({
        'reporterId': currentUserId,
        'reportedUserId': targetUserId,
        'reason': reason,
        'timestamp': FieldValue.serverTimestamp(),
        'status': 'pending',
      });

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Report submitted. Thank you for keeping SparkMate safe.")),
        );
        // Ask if they also want to block
        _confirmBlock(context, targetUserId, "the user you just reported");
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Error submitting report: $e")),
        );
      }
    }
  }
}
