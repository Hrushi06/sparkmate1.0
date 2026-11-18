import 'package:flutter/material.dart';

class PrivacyPolicyScreen extends StatelessWidget {
  const PrivacyPolicyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Privacy Policy'),
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Last Updated: May 2026',
              style: TextStyle(color: Colors.grey.shade500),
            ),
            const SizedBox(height: 24),
            _buildSection(
              '1. Information We Collect',
              'When you register for an account, you provide us with at least your login credentials, as well as some basic details necessary for the service to work, such as your gender and date of birth.',
              isDark,
            ),
            _buildSection(
              '2. How We Use Information',
              'The main reason we use your information is to deliver and improve our services. Additionally, we use your info to help keep you safe, and to provide you with advertising that may be of interest to you.',
              isDark,
            ),
            _buildSection(
              '3. How We Share Information',
              'Since our goal is to help you make meaningful connections, the main sharing of users\' information is, of course, with other users.',
              isDark,
            ),
            _buildSection(
              '4. Your Rights',
              'We want you to be in control of your information, so we have provided you with tools to access, rectify, or delete your information.',
              isDark,
            ),
            _buildSection(
              '5. Contact Us',
              'If you have any questions about this Privacy Policy, please contact us at privacy@sparkmate.app.',
              isDark,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSection(String title, String content, bool isDark) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 24.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: isDark ? Colors.white : Colors.black87,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            content,
            style: TextStyle(
              fontSize: 15,
              height: 1.6,
              color: isDark ? Colors.grey.shade300 : Colors.black54,
            ),
          ),
        ],
      ),
    );
  }
}
