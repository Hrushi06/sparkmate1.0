import 'package:flutter/material.dart';
import 'package:sparkmate/data/app_info.dart';
import 'package:sparkmate/data/legal_text.dart';
import 'package:sparkmate/screens/legal_screen.dart';

class TermsScreen extends StatelessWidget {
  const TermsScreen({super.key});

  @override
  Widget build(BuildContext context) => const LegalScreen(
        title: 'Terms & Conditions',
        sections: LegalText.terms,
        webUrl: AppInfo.termsUrl,
      );
}

class ChildSafetyScreen extends StatelessWidget {
  const ChildSafetyScreen({super.key});

  @override
  Widget build(BuildContext context) => const LegalScreen(
        title: 'Child Safety Standards',
        sections: LegalText.childSafety,
        webUrl: AppInfo.childSafetyUrl,
      );
}
