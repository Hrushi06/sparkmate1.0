import 'dart:io' show Platform;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:sparkmate/services/auth_service.dart';
import 'package:sparkmate/data/app_info.dart';
import 'package:sparkmate/theme/app_colors.dart';
import 'package:sparkmate/theme/app_type.dart';

/// Settings → Contact us → Feedback. Saved to the `feedback` collection,
/// which only the team can read.
class FeedbackScreen extends StatefulWidget {
  const FeedbackScreen({super.key, this.initialCategory});
  final String? initialCategory;

  /// Must match the list in firestore.rules.
  static const categories = <(String id, IconData icon, String label, String hint)>[
    ("safety", Icons.shield_outlined, "Safety concern", "Tell us what happened and who was involved."),
    ("bug", Icons.bug_report_outlined, "Report a bug", "What did you do, what did you expect, and what happened instead?"),
    ("idea", Icons.lightbulb_outline_rounded, "Suggest an idea", "What would make SparkMate better for you?"),
    ("billing", Icons.receipt_long_outlined, "Billing & Premium", "Include the plan and roughly when you paid."),
    ("account", Icons.manage_accounts_outlined, "Account & profile", "Sign-in, photos, verification, deleting your account…"),
    ("other", Icons.chat_bubble_outline_rounded, "Something else", "Anything on your mind."),
  ];

  @override
  State<FeedbackScreen> createState() => _FeedbackScreenState();
}

class _FeedbackScreenState extends State<FeedbackScreen> {
  static const _maxLength = 1500;
  late String _category = widget.initialCategory ?? "idea";
  final _message = TextEditingController();
  bool _contactOk = true;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _message.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  String get _platform {
    if (kIsWeb) return "web";
    if (Platform.isIOS) return "ios";
    if (Platform.isAndroid) return "android";
    return "other";
  }

  Future<void> _send() async {
    final text = _message.text.trim();
    if (text.length < 10) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Please add a few more details (at least 10 characters).")),
      );
      return;
    }
    setState(() => _sending = true);
    final user = FirebaseAuth.instance.currentUser!;
    try {
      await FirebaseFirestore.instance.collection("feedback").add({
        "uid": user.uid,
        "category": _category,
        "message": text,
        "contactOk": _contactOk,
        if (_contactOk && user.email != null && !AuthService.isPhoneEmail(user.email)) "email": user.email,
        if (_contactOk && user.phoneNumber != null) "phone": user.phoneNumber,
        "platform": _platform,
        "appVersion": "${AppInfo.version}+${AppInfo.build}",
        "createdAt": FieldValue.serverTimestamp(),
      });
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text("Thank you"),
          content: Text(_category == "safety"
              ? "Our safety team will look into this as a priority."
              : "We read every message. It really helps us make SparkMate better."),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text("Done")),
          ],
        ),
      );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      setState(() => _sending = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Couldn't send right now. Check your connection and try again.")),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final selected = FeedbackScreen.categories.firstWhere((c) => c.$1 == _category);
    return Scaffold(
      backgroundColor: AppColors.background(context),
      appBar: AppBar(
        title: Text("Feedback", style: AppType.serif(context, size: 24, italic: true)),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: [
            Text("What's this about?", style: AppType.eyebrow(context)),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final c in FeedbackScreen.categories)
                  ChoiceChip(
                    avatar: Icon(c.$2,
                        size: 18,
                        color: c.$1 == _category ? AppColors.onCta(context) : AppColors.textSecondary(context)),
                    label: Text(c.$3),
                    selected: c.$1 == _category,
                    showCheckmark: false,
                    selectedColor: AppColors.cta(context),
                    labelStyle: AppType.sans(context,
                        size: 13.5,
                        weight: FontWeight.w600,
                        color: c.$1 == _category ? AppColors.onCta(context) : AppColors.textPrimary(context)),
                    backgroundColor: AppColors.surface(context),
                    side: BorderSide(color: AppColors.divider(context)),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                    onSelected: (_) => setState(() => _category = c.$1),
                  ),
              ],
            ),
            if (_category == "safety") ...[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.error.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.error.withValues(alpha: 0.25)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.info_outline_rounded, color: AppColors.error, size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        "If you're in immediate danger, contact your local emergency services first. "
                        "To report a specific person, you can also use Report or Block from their profile or your chat.",
                        style: AppType.sans(context, size: 13, height: 1.4),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 22),
            Text("Tell us more", style: AppType.eyebrow(context)),
            const SizedBox(height: 10),
            TextField(
              controller: _message,
              maxLines: 7,
              minLines: 5,
              maxLength: _maxLength,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                hintText: selected.$4,
                filled: true,
                fillColor: AppColors.surface(context),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide(color: AppColors.divider(context)),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide(color: AppColors.divider(context)),
                ),
              ),
            ),
            const SizedBox(height: 4),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              value: _contactOk,
              onChanged: (v) => setState(() => _contactOk = v),
              title: Text("You can contact me about this", style: AppType.sans(context, size: 14.5, weight: FontWeight.w500)),
              subtitle: Text("We'll only use it for this message.",
                  style: AppType.sans(context, size: 12.5, color: AppColors.textSecondary(context))),
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 54,
              child: ElevatedButton(
                onPressed: _sending || _message.text.trim().isEmpty ? null : _send,
                style: ElevatedButton.styleFrom(
                  elevation: 0,
                  backgroundColor: AppColors.cta(context),
                  foregroundColor: AppColors.onCta(context),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                ),
                child: _sending
                    ? SizedBox(
                        width: 22, height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2.4, color: AppColors.onCta(context)))
                    : Text("Send feedback",
                        style: AppType.sans(context, size: 16, weight: FontWeight.w700, color: AppColors.onCta(context))),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
