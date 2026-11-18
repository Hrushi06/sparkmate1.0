import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:sparkmate/theme/app_colors.dart';
import 'package:sparkmate/theme/app_type.dart';
import 'chat_screen.dart';

class MatchListScreen extends StatelessWidget {
  const MatchListScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser!.uid;

    return Scaffold(
      backgroundColor: AppColors.background(context),
      body: SafeArea(
        bottom: false,
        child: StreamBuilder<QuerySnapshot>(
          stream: FirebaseFirestore.instance
              .collection('matches')
              .doc(uid)
              .collection('users')
              .orderBy('matchedAt', descending: true)
              .snapshots(),
          builder: (context, snapshot) {
            final waiting = snapshot.connectionState == ConnectionState.waiting;
            final docs = snapshot.data?.docs ?? [];

            return CustomScrollView(
              slivers: [
                SliverToBoxAdapter(child: _Header(matchCount: docs.length)),
                if (waiting)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(
                      child: CircularProgressIndicator(color: AppColors.themePrimary(context)),
                    ),
                  )
                else if (docs.isEmpty)
                  const SliverFillRemaining(hasScrollBody: false, child: _EmptyState())
                else
                  SliverPadding(
                    padding: const EdgeInsets.only(bottom: 24),
                    sliver: SliverList.builder(
                      itemCount: docs.length,
                      itemBuilder: (context, index) =>
                          _MatchTile(matchUserId: docs[index].id, currentUid: uid),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  final int matchCount;
  const _Header({required this.matchCount});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text.rich(
            TextSpan(children: [
              TextSpan(text: "Your ", style: AppType.serif(context, size: 38, height: 1.05)),
              TextSpan(
                text: "conversations",
                style: AppType.serif(context,
                    size: 38, italic: true, color: AppColors.themePrimary(context), height: 1.05),
              ),
            ]),
          ),
          const SizedBox(height: 6),
          Text(
            matchCount == 0
                ? "Your matches will appear here"
                : "$matchCount ${matchCount == 1 ? 'match' : 'matches'} · a coral dot means it's your turn",
            style: AppType.sans(context, size: 13, color: AppColors.textSecondary(context)),
          ),
        ],
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 88,
            height: 88,
            decoration: BoxDecoration(
              color: AppColors.themePrimaryLight(context),
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.chat_bubble_outline_rounded,
                size: 38, color: AppColors.themePrimary(context)),
          ),
          const SizedBox(height: 20),
          Text("No matches yet",
              textAlign: TextAlign.center, style: AppType.serif(context, size: 30)),
          const SizedBox(height: 8),
          Text(
            "When you and someone like each other, you can start talking here.",
            textAlign: TextAlign.center,
            style: AppType.sans(context,
                size: 14, color: AppColors.textSecondary(context), height: 1.5),
          ),
        ],
      ),
    );
  }
}

class _MatchTile extends StatelessWidget {
  final String matchUserId;
  final String currentUid;

  const _MatchTile({required this.matchUserId, required this.currentUid});

  static String _timeLabel(Timestamp? ts) {
    if (ts == null) return "";
    final t = ts.toDate();
    final diff = DateTime.now().difference(t);
    if (diff.inMinutes < 1) return "now";
    if (diff.inMinutes < 60) return "${diff.inMinutes}m";
    if (diff.inHours < 24) return "${diff.inHours}h";
    if (diff.inDays < 7) {
      const days = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"];
      return days[t.weekday - 1];
    }
    const months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
    return "${t.day} ${months[t.month - 1]}";
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<DocumentSnapshot>(
      future: FirebaseFirestore.instance.collection('users').doc(matchUserId).get(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) return const _TileSkeleton();

        final data = snapshot.data!.data() as Map<String, dynamic>?;
        if (data == null) return const SizedBox();

        final name = data['name'] as String? ?? 'User';
        final photoUrl = data['photoUrl'] as String? ?? '';
        final verified = data['verificationStatus'] == 'verified';

        // Same chat id scheme as ChatScreen / ChatService.
        final ids = [currentUid, matchUserId]..sort();
        final chatId = ids.join("_");

        return StreamBuilder<QuerySnapshot>(
          stream: FirebaseFirestore.instance
              .collection("chats")
              .doc(chatId)
              .collection("messages")
              .orderBy("timestamp", descending: true)
              .limit(1)
              .snapshots(),
          builder: (context, msgSnapshot) {
            String preview = "It's a match. Say hello!";
            String time = "";
            bool yourTurn = false;
            bool isNew = true;

            if (msgSnapshot.hasData && msgSnapshot.data!.docs.isNotEmpty) {
              final msg = msgSnapshot.data!.docs.first.data() as Map<String, dynamic>;
              final fromMe = msg['senderId'] == currentUid;
              final text = (msg['text'] as String?)?.trim() ?? '';
              preview = text.isEmpty ? 'Sent an attachment' : text;
              if (fromMe) preview = "You: $preview";
              time = _timeLabel(msg['timestamp'] as Timestamp?);
              yourTurn = !fromMe;
              isNew = false;
            }

            final highlight = yourTurn || isNew;

            return InkWell(
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => ChatScreen(
                      otherUserId: matchUserId,
                      otherUserName: name,
                      otherUserPhoto: photoUrl,
                    ),
                  ),
                );
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: AppColors.divider(context))),
                ),
                child: Row(
                  children: [
                    _Avatar(url: photoUrl, name: name),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.baseline,
                            textBaseline: TextBaseline.alphabetic,
                            children: [
                              Flexible(
                                child: Text(
                                  name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppType.serif(context, size: 20, weight: FontWeight.w500),
                                ),
                              ),
                              if (verified) ...[
                                const SizedBox(width: 4),
                                const Icon(Icons.verified_rounded,
                                    color: AppColors.verified, size: 15),
                              ],
                              const Spacer(),
                              if (isNew)
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: AppColors.themePrimary(context),
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text("NEW",
                                      style: AppType.sans(context,
                                          size: 10, weight: FontWeight.w700, color: Colors.white)),
                                )
                              else
                                Text(time,
                                    style: AppType.sans(context,
                                        size: 11.5, color: AppColors.textTertiary(context))),
                            ],
                          ),
                          const SizedBox(height: 3),
                          Text(
                            preview,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppType.sans(
                              context,
                              size: 13.5,
                              weight: highlight ? FontWeight.w500 : FontWeight.w400,
                              color: highlight
                                  ? AppColors.textPrimary(context)
                                  : AppColors.textSecondary(context),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (yourTurn) ...[
                      const SizedBox(width: 10),
                      Semantics(
                        label: "Your turn to reply",
                        child: Container(
                          width: 9,
                          height: 9,
                          decoration: BoxDecoration(
                            color: AppColors.themePrimary(context),
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _Avatar extends StatelessWidget {
  final String url;
  final String name;
  const _Avatar({required this.url, required this.name});

  @override
  Widget build(BuildContext context) {
    final fallback = Container(
      color: AppColors.surfaceAlt(context),
      alignment: Alignment.center,
      child: Text(
        name.isNotEmpty ? name.characters.first.toUpperCase() : "?",
        style: AppType.serif(context, size: 22, italic: true, color: AppColors.textSecondary(context)),
      ),
    );
    return ClipOval(
      child: SizedBox(
        width: 54,
        height: 54,
        child: url.isEmpty
            ? fallback
            : CachedNetworkImage(
                imageUrl: url,
                fit: BoxFit.cover,
                placeholder: (context, _) => Container(color: AppColors.surfaceAlt(context)),
                errorWidget: (context, _, __) => fallback,
              ),
      ),
    );
  }
}

class _TileSkeleton extends StatelessWidget {
  const _TileSkeleton();

  @override
  Widget build(BuildContext context) {
    final c = AppColors.surfaceAlt(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      child: Row(
        children: [
          CircleAvatar(radius: 27, backgroundColor: c),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(width: 110, height: 14, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(6))),
                const SizedBox(height: 8),
                Container(width: 180, height: 11, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(6))),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
