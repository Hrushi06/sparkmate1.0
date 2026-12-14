import 'package:flutter/material.dart';
import 'package:sparkmate/screens/feedback_screen.dart';
import 'package:sparkmate/services/rewind_service.dart';
import 'package:sparkmate/services/swipe_limit_service.dart';
import 'package:sparkmate/theme/app_colors.dart';
import 'package:sparkmate/theme/app_type.dart';

/// Settings → Contact us → Help & support: a new-user guide, FAQs by topic,
/// billing, troubleshooting and SparkMate's community guidelines.
class HelpSupportScreen extends StatelessWidget {
  const HelpSupportScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background(context),
      appBar: AppBar(
        title: Text("Help & support", style: AppType.serif(context, size: 24, italic: true)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
        children: [
          _Intro(),
          const SizedBox(height: 20),
          for (final section in _sections) ...[
            _SectionCard(section: section),
            const SizedBox(height: 12),
          ],
          const SizedBox(height: 8),
          _StillNeedHelp(),
        ],
      ),
    );
  }
}

class _Intro extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: AppColors.premiumDarkGradient,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text("HOW CAN WE HELP?", style: AppType.eyebrow(context, color: const Color(0xFFCFCFCF))),
          const SizedBox(height: 8),
          Text("New here? Start with the guide.",
              style: AppType.serif(context, size: 24, color: const Color(0xFFF2F2F2), height: 1.15)),
          const SizedBox(height: 8),
          Text(
            "Everything you need to know about using SparkMate, from your first swipe to your first call.",
            style: AppType.sans(context, size: 13, height: 1.4, color: const Color(0xFFA8A8A8)),
          ),
        ],
      ),
    );
  }
}

class _StillNeedHelp extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.surface(context),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.divider(context)),
      ),
      child: Column(
        children: [
          Text("Still need help?", style: AppType.serif(context, size: 22)),
          const SizedBox(height: 6),
          Text("Send us a message and we'll get back to you.",
              textAlign: TextAlign.center,
              style: AppType.sans(context, size: 13.5, color: AppColors.textSecondary(context))),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            height: 50,
            child: ElevatedButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const FeedbackScreen(initialCategory: "other")),
              ),
              style: ElevatedButton.styleFrom(
                elevation: 0,
                backgroundColor: AppColors.cta(context),
                foregroundColor: AppColors.onCta(context),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
              ),
              child: Text("Contact us",
                  style: AppType.sans(context, size: 15, weight: FontWeight.w700, color: AppColors.onCta(context))),
            ),
          ),
        ],
      ),
    );
  }
}

class _Section {
  const _Section(this.icon, this.title, this.subtitle, this.items);
  final IconData icon;
  final String title;
  final String subtitle;
  final List<(String q, String a)> items;
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({required this.section});
  final _Section section;

  @override
  Widget build(BuildContext context) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: AppColors.surface(context),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.divider(context)),
      ),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          childrenPadding: const EdgeInsets.fromLTRB(8, 0, 8, 10),
          leading: Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(color: AppColors.surfaceAlt(context), shape: BoxShape.circle),
            child: Icon(section.icon, size: 20, color: AppColors.textPrimary(context)),
          ),
          title: Text(section.title, style: AppType.sans(context, size: 15.5, weight: FontWeight.w600)),
          subtitle: Text(section.subtitle,
              style: AppType.sans(context, size: 12.5, color: AppColors.textSecondary(context))),
          children: [
            for (final item in section.items)
              Theme(
                data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  dense: true,
                  tilePadding: const EdgeInsets.symmetric(horizontal: 10),
                  childrenPadding: const EdgeInsets.fromLTRB(10, 0, 10, 12),
                  expandedCrossAxisAlignment: CrossAxisAlignment.start,
                  title: Text(item.$1, style: AppType.sans(context, size: 14, weight: FontWeight.w500)),
                  children: [
                    Text(item.$2,
                        style: AppType.sans(context, size: 13.5, height: 1.5, color: AppColors.textSecondary(context))),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

const _free = SwipeLimitService.freeSwipeLimit;
const _premium = SwipeLimitService.premiumSwipeLimit;
const _freeSuper = SwipeLimitService.freeSuperLikeLimit;
const _premiumSuper = SwipeLimitService.premiumSuperLikeLimit;
const _rewinds = RewindService.dailyLimit;

const _sections = <_Section>[
  _Section(Icons.rocket_launch_outlined, "Getting started", "A step-by-step guide for new users", [
    ("1. Set up your profile",
        "Add your name, a few photos and the basics about you. Your first two photos need to clearly show your face, so people know who they're talking to. You can change everything later from the Profile tab → Edit profile."),
    ("2. Turn on location",
        "SparkMate uses your approximate location to show people near you. We never show your exact position, only a rough distance like \"3 km away\"."),
    ("3. Set who you'd like to meet",
        "Open Settings to choose who you're interested in, an age range and a maximum distance in km. For finer control (goals, lifestyle, languages and more), tap the filter icon on the Discover tab."),
    ("4. Start discovering",
        "On the Discover tab, swipe right (or tap the heart) to like someone, swipe left to pass, and swipe up for a Super Like. Tap a card to see their full profile."),
    ("5. Match and say hi",
        "When two people like each other, it's a match. You'll find all your matches in the Chats tab, where you can message and make voice calls."),
    ("6. Join the Daily Pulse",
        "Every evening a new either/or question goes live on the Pulse tab. Answer it to see how others answered and connect over your takes."),
    ("7. Get verified",
        "Take a quick selfie with a peace sign ✌️ from Profile → Verification. It is checked automatically, and verified profiles get a badge, which helps others trust you."),
  ]),
  _Section(Icons.explore_outlined, "Using SparkMate", "Discover, Pulse, Likes, Chats and your profile", [
    ("How many swipes do I get?",
        "Free members get $_free swipes and $_freeSuper Super Like a day. Premium members get $_premium swipes and $_premiumSuper Super Likes a day. Your allowance refreshes once a day."),
    ("What is a Super Like?",
        "A Super Like tells someone you're especially interested. They'll see it was a Super Like, so you stand out."),
    ("I swiped by mistake. Can I undo it?",
        "Premium members can tap Rewind at the top of Discover to bring back the profiles they just swiped, up to $_rewinds times a day. If you already matched with that person, unmatch from the chat instead."),
    ("What is the Daily Pulse?",
        "A fresh question every evening that stays live for 24 hours. Pick your answer, add a short take if you like, and react to other people's answers. You can pin your favourite answers to your profile."),
    ("Who appears in the Likes tab?",
        "People who have liked you. Premium members can see everyone who liked them and match straight away."),
    ("How do voice calls work?",
        "Once you've matched, open the chat and tap the phone icon. The other person gets a call they can accept or decline. Calls are only possible between matches."),
    ("How do I change my distance, age or who I see?",
        "Go to Settings → Discovery Settings, or use the filter icon on the Discover tab. Distances are in kilometres."),
    ("Why does SparkMate ask me to complete my profile?",
        "Complete profiles get noticed far more. Until your profile is 100%, we'll remind you now and then while you swipe. Tap Skip if you'd rather do it later."),
  ]),
  _Section(Icons.workspace_premium_outlined, "Premium & billing", "Plans, payments and your membership", [
    ("What do I get with Premium?",
        "More swipes and Super Likes every day, see who liked you, Rewind, and more Pulse likes. Tap Perks on the Premium card in your profile to see the full list."),
    ("What plans are there?",
        "Premium comes in 1-month, 3-month and 12-month plans. Current prices are shown on the Premium screen before you pay, and longer plans cost less per month."),
    ("How do I pay?",
        "Payments are handled securely by our payment partner. SparkMate never sees or stores your card or bank details."),
    ("Does Premium renew automatically?",
        "No. Each plan is a one-time payment for the period you choose. When it ends, your account goes back to the free plan, and you can buy a new plan any time."),
    ("I paid but Premium isn't showing",
        "Close and reopen the app, then check your profile. If it still isn't active after a few minutes, send us a message under Feedback → Billing & Premium with roughly when you paid, and we'll sort it out."),
    ("Can I get a refund?",
        "If something went wrong with a payment, contact us through Feedback → Billing & Premium and we'll look into it. Refunds are handled case by case and according to the Terms & Conditions."),
  ]),
  _Section(Icons.shield_outlined, "Safety & privacy", "Staying safe and in control", [
    ("How do I report or block someone?",
        "Open their profile or your chat with them, tap the menu, and choose Report or Block. Blocking removes them from your matches and they won't see you again. Reports are confidential."),
    ("What does verification mean?",
        "A verified badge means the person took a live selfie with a peace sign that passed our automatic check. It's a good sign, but still take the usual care when meeting someone new."),
    ("Tips for meeting in person",
        "Meet in a busy public place, tell a friend where you're going, arrange your own transport and keep your phone charged. Never send money or share financial details with someone you met online."),
    ("Who can see my information?",
        "Other members see what's on your profile and a rough distance. Your exact location, email and phone number are never shown. Read the Privacy Policy in Settings for the details."),
    ("How do I delete my account?",
        "Go to Settings → Account → Delete account. This permanently removes your profile, matches and messages."),
  ]),
  _Section(Icons.build_outlined, "Troubleshooting", "Fixes for common problems", [
    ("I don't see anyone on Discover",
        "Try increasing your maximum distance or widening your age range in Settings, and make sure location is on. If you've swiped through everyone nearby, check back later as new people join."),
    ("I've run out of swipes",
        "Your daily swipes refresh once a day. Premium gives you $_premium swipes a day if you'd like more."),
    ("I'm not getting notifications",
        "Check that notifications are allowed for SparkMate in your phone's settings, and that the ones you want are switched on in Settings → Notifications."),
    ("My photo won't upload",
        "Check your connection and that SparkMate has access to your photos. Your first two photos must clearly show your face; group shots, sunglasses or heavy filters can be rejected."),
    ("A voice call won't connect",
        "Make sure SparkMate can use your microphone and that you both have a stable connection. Switching between Wi-Fi and mobile data can also help."),
    ("The app is slow or something looks wrong",
        "Pull down to refresh, or close and reopen the app. Make sure you're on the latest version from the store. If it keeps happening, send us a bug report from Feedback."),
    ("I can't sign in",
        "Log in with the mobile number you signed up with. Forgot your password? Tap \"Log in with OTP instead\" or \"Forgot password\" on the sign-in screen, and we'll text you a code."),
  ]),
  _Section(Icons.diversity_3_outlined, "Community guidelines", "How we look after each other on SparkMate", [
    ("Be yourself",
        "Use your real name, age and recent photos of you. Profiles that pretend to be someone else, or use other people's photos, will be removed."),
    ("Be kind and respectful",
        "Treat everyone the way you'd want to be treated. Harassment, hate speech, bullying, threats or discrimination of any kind have no place here."),
    ("Consent comes first",
        "Never send explicit or sexual content that hasn't been clearly welcomed. If someone says no, stops replying or unmatches, respect it and move on."),
    ("Keep it adults only",
        "SparkMate is only for people aged 18 and over. Anyone underage will be removed immediately."),
    ("No scams, spam or selling",
        "Don't ask for money, promote products or services, or try to move people to other platforms for commercial reasons. Never share someone else's personal details."),
    ("Keep it legal and safe",
        "Nothing illegal, violent or dangerous, and no content that promotes self-harm. If you're worried about someone's safety, let us know straight away."),
    ("Help us keep SparkMate safe",
        "If you see something that breaks these guidelines, report it. Accounts that break the rules may be warned, restricted or permanently banned."),
  ]),
];
