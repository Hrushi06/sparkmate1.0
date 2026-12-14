import 'package:sparkmate/data/app_info.dart';

/// One heading and its text in a legal document.
class LegalSection {
  const LegalSection(this.title, this.body);
  final String title;
  final String body;
}

/// The legal texts shown in the app.
///
/// The same documents are on the web in hosting/privacy.html,
/// hosting/terms.html, hosting/child-safety.html and
/// hosting/delete-account.html. Change both together.
class LegalText {
  LegalText._();

  static const String updated = 'Last updated: 14 December 2026';

  static const List<LegalSection> privacy = [
    LegalSection(
      'Who we are',
      'SparkMate is a dating app for adults aged 18 and over. This policy '
          'explains what we collect, why, who we share it with, and the '
          'choices you have. Contact: ${AppInfo.supportEmail}.',
    ),
    LegalSection(
      'What we collect',
      '• Account: your phone number and a password (stored by Firebase '
          'Authentication as a secure hash, never readable by us).\n'
          '• Profile: name, date of birth (kept private; only your age is '
          'shown), gender, who you want to meet, photos, bio, prompts and '
          'the other details you choose to add.\n'
          '• Location: your device location while you use the app, to show '
          'people nearby. We store it rounded to about 1 km and show others '
          'only an approximate distance. We do not track you in the '
          'background.\n'
          '• Activity: likes, passes, matches, profile views, Daily Pulse '
          'answers and the settings you choose.\n'
          '• Messages: chat text, photos and voice notes you send to your '
          'matches, and call history (who called, when, how long). Voice '
          'calls themselves are not recorded.\n'
          '• Verification: the selfie you take to get a verified badge.\n'
          '• Safety: reports you make or that are made about you, and an '
          'identifier for your device, used to stop banned accounts from '
          'coming back.\n'
          '• Technical: a notification token so we can send you alerts, '
          'and basic device information.\n'
          '• Purchases: if you buy Premium, Google Play processes the '
          'payment. We receive only the plan, its status and its expiry, '
          'never your card or bank details.',
    ),
    LegalSection(
      'How we use it',
      'To create and run your account; to show you people and show you to '
          'people who match your preferences; to deliver messages, calls '
          'and notifications; to verify profiles; to keep members safe, '
          'review reports and enforce our Terms; to provide Premium; and to '
          'fix bugs. We do not show ads and we do not sell your data.',
    ),
    LegalSection(
      'What other members see',
      'Your public profile (name, age, photos, the details you add, verified '
          'badge and an approximate distance) is visible to other signed-in '
          'members. Your phone number, date of birth, exact location and '
          'verification selfie are never shown. Messages, photos and voice '
          'notes in a chat are seen only by you and that match. If you share '
          'your profile link, anyone with the link can see your name, age, '
          'first photo and bio.',
    ),
    LegalSection(
      'Service providers',
      'We share data only with providers that run parts of SparkMate for us:\n'
          '• Google Firebase (authentication, database, file storage, cloud '
          'functions, notifications, website), hosted in India (asia-south1).\n'
          '• Google ML Kit, on your device, to check that profile photos '
          'show a face. These photos do not leave your phone for this check.\n'
          '• Anthropic (Claude API), which compares your verification selfie '
          'with your profile photos. Anthropic does not use this data to '
          'train its models.\n'
          '• Metered, which relays voice-call audio when a direct connection '
          "between phones isn't possible. Audio is encrypted end to end and "
          'not stored.\n'
          '• Google Play and RevenueCat, for Premium purchases.\n'
          '• Apple, which returns song previews when you search in Listen '
          'Together. Only your search words are sent.\n'
          'We may also disclose data when the law requires it, or to protect '
          'someone from serious harm.',
    ),
    LegalSection(
      'How long we keep it',
      'We keep your data while your account is open. When you delete your '
          'account we delete your profile, photos, verification selfie, '
          'matches, chats with their photos and voice notes, likes and '
          'Pulse answers straight away. We keep reports about rule-breaking, '
          'records of bans (including device identifiers) and purchase '
          'records for as long as needed for safety, legal and tax reasons, '
          'up to 3 years.',
    ),
    LegalSection(
      'Your choices and rights',
      'You can see and edit your profile at any time, turn off '
          'notifications and location in your phone settings, block or '
          'report anyone, and delete your account in Settings → Delete '
          'account or at sparkmate1.web.app/delete-account. You may ask us '
          'for a copy of your data or to correct or delete it by emailing '
          '${AppInfo.supportEmail}. We answer within 30 days. Under India\'s '
          'Digital Personal Data Protection Act you may also raise a '
          'grievance with us at the same address.',
    ),
    LegalSection(
      'Security',
      'Data is encrypted in transit and at rest. Access rules on our '
          'servers keep private data readable only by you. No system is '
          'perfectly secure, so please use a strong password and never share '
          'it.',
    ),
    LegalSection(
      'Children',
      'SparkMate is only for adults. We do not knowingly collect data from '
          'anyone under 18. If we learn that a user is under 18 we remove '
          'the account. See our Child Safety Standards.',
    ),
    LegalSection(
      'Changes',
      'If we change this policy we will update the date above and, for '
          'important changes, tell you in the app.',
    ),
  ];

  static const List<LegalSection> terms = [
    LegalSection(
      'Agreement',
      'By creating a SparkMate account you agree to these Terms and to our '
          'Privacy Policy. If you do not agree, do not use SparkMate.',
    ),
    LegalSection(
      'Who can use SparkMate',
      'You must be at least 18 years old, legally able to agree to these '
          'Terms, and not previously banned from SparkMate. You may have '
          'only one account.',
    ),
    LegalSection(
      'Your behaviour',
      'You agree not to:\n'
          '• Impersonate anyone or use photos that are not of you.\n'
          '• Post or send nudity, sexual content, hate speech, threats, '
          'harassment or violent content.\n'
          '• Contact, sexualise or exploit anyone under 18 in any way.\n'
          '• Scam, ask for money, promote businesses or spam.\n'
          '• Share another person\'s private information.\n'
          '• Break the law or encourage others to.\n'
          'We may remove content and suspend or ban accounts that break these '
          'rules, and report illegal activity to the authorities.',
    ),
    LegalSection(
      'Your content',
      'You own what you post. You give SparkMate permission to store and '
          'show it to other members so the service can work. You are '
          'responsible for what you post and send.',
    ),
    LegalSection(
      'Safety',
      'SparkMate does not run criminal background checks. Be careful when '
          'talking to and meeting people: meet in public, tell a friend '
          'and never send money. Report anyone who makes you feel unsafe.',
    ),
    LegalSection(
      'Premium',
      'Premium is a subscription sold through Google Play. It renews '
          'automatically at the same price until you cancel in Google Play → '
          'Payments & subscriptions, at least 24 hours before the current '
          'period ends. Refunds follow Google Play\'s refund policy. Features '
          'may change over time.',
    ),
    LegalSection(
      'Ending your account',
      'You can delete your account at any time in Settings. We may suspend '
          'or end accounts that break these Terms.',
    ),
    LegalSection(
      'Disclaimers',
      'SparkMate is provided "as is". We are not responsible for how members '
          'behave on or off the app. To the extent the law allows, our '
          'liability is limited to the amount you paid us in the last 12 '
          'months.',
    ),
    LegalSection(
      'Law',
      'These Terms are governed by the laws of India.',
    ),
    LegalSection(
      'Contact',
      'Questions about these Terms: ${AppInfo.supportEmail}.',
    ),
  ];

  static const List<LegalSection> childSafety = [
    LegalSection(
      'Zero tolerance',
      'SparkMate is for adults aged 18 and over. We do not allow child '
          'sexual abuse and exploitation (CSAE) or child sexual abuse '
          'material (CSAM) in any form, including grooming, sexualising '
          'minors, or sharing, requesting or linking to such material.',
    ),
    LegalSection(
      'Keeping minors out',
      'Everyone must give a date of birth showing they are 18 or older to '
          'sign up, and our servers reject profiles with an age under 18. '
          'We remove any account we believe belongs to a minor.',
    ),
    LegalSection(
      'Reporting',
      'Any member can report a profile or a chat from the profile or chat '
          'menu (Report → Underage or child safety). You can also email '
          '${AppInfo.supportEmail} with "Child safety" in the subject. Child '
          'safety reports are reviewed first.',
    ),
    LegalSection(
      'What we do',
      'When we find or are told about CSAE or CSAM we remove the content, '
          'ban the accounts involved and their devices, keep the evidence '
          'needed by law enforcement, and report it to the relevant '
          'authorities, including India\'s National Cyber Crime Reporting '
          'Portal (cybercrime.gov.in) and NCMEC where applicable.',
    ),
    LegalSection(
      'Child safety contact',
      'Our designated child safety contact can be reached at '
          '${AppInfo.supportEmail}.',
    ),
  ];
}
