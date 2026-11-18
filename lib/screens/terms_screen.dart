import 'package:flutter/material.dart';

class TermsScreen extends StatelessWidget {
  const TermsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    
    return Scaffold(
      appBar: AppBar(
        title: const Text('Terms & Conditions'),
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
              '1. Acceptance of Terms',
              'By creating a SparkMate account, whether through a mobile device, mobile application, or computer, you agree to be bound by these Terms of Use.',
              isDark,
            ),
            _buildSection(
              '2. Eligibility',
              'You must be at least 18 years of age to create an account on SparkMate and use the Service.',
              isDark,
            ),
            _buildSection(
              '3. User Conduct',
              'You agree not to use the Service to:\n• Impersonate any person or entity.\n• Solicit passwords for any purpose.\n• Post any content that is hate speech, threatening, or pornographic.',
              isDark,
            ),
            _buildSection(
              '4. Premium Services',
              'If you purchase an auto-recurring periodic subscription through an in-app purchase, your account will be billed continuously for the subscription until you cancel.',
              isDark,
            ),
            _buildSection(
              '5. Contact Us',
              'If you have any questions about these Terms, please contact us at support@sparkmate.app.',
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
