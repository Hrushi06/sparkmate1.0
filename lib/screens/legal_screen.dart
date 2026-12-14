import 'package:flutter/material.dart';
import 'package:sparkmate/data/legal_text.dart';
import 'package:url_launcher/url_launcher.dart';

/// Shows one legal document, with a link to its public web copy.
class LegalScreen extends StatelessWidget {
  const LegalScreen({
    super.key,
    required this.title,
    required this.sections,
    required this.webUrl,
  });

  final String title;
  final List<LegalSection> sections;
  final String webUrl;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      appBar: AppBar(title: Text(title), centerTitle: true),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text(LegalText.updated, style: TextStyle(color: Colors.grey.shade500)),
          const SizedBox(height: 24),
          for (final s in sections)
            Padding(
              padding: const EdgeInsets.only(bottom: 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(s.title,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white : Colors.black87,
                      )),
                  const SizedBox(height: 12),
                  Text(s.body,
                      style: TextStyle(
                        fontSize: 15,
                        height: 1.6,
                        color: isDark ? Colors.grey.shade300 : Colors.black54,
                      )),
                ],
              ),
            ),
          TextButton.icon(
            onPressed: () => launchUrl(Uri.parse(webUrl),
                mode: LaunchMode.externalApplication),
            icon: const Icon(Icons.open_in_new_rounded, size: 18),
            label: const Text('Open on the web'),
          ),
        ],
      ),
    );
  }
}
