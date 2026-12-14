import 'package:flutter/material.dart';
import 'package:sparkmate/data/app_info.dart';
import 'package:sparkmate/data/legal_text.dart';
import 'package:sparkmate/screens/legal_screen.dart';

class PrivacyPolicyScreen extends StatelessWidget {
  const PrivacyPolicyScreen({super.key});

  @override
  Widget build(BuildContext context) => const LegalScreen(
        title: 'Privacy Policy',
        sections: LegalText.privacy,
        webUrl: AppInfo.privacyUrl,
      );
}
