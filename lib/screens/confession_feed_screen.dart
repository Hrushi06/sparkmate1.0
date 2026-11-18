import 'dart:math';

import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:sparkmate/screens/confession_detail_screen.dart';
import 'package:sparkmate/theme/app_colors.dart';

class ConfessionFeedScreen extends StatefulWidget {
  const ConfessionFeedScreen({super.key});

  @override
  State<ConfessionFeedScreen> createState() => _ConfessionFeedScreenState();
}

class _ConfessionFeedScreenState extends State<ConfessionFeedScreen> {
  final _currentUser = FirebaseAuth.instance.currentUser!;

  // ── Mood tag definitions ──────────────────────────────────────────────────
  static const _moodTags = <String, _MoodMeta>{
    'funny': _MoodMeta('😂', 'Funny', Colors.orange),
    'heartbreak': _MoodMeta('💔', 'Heartbreak', Colors.red),
    'hot_take': _MoodMeta('🔥', 'Hot Take', Colors.deepOrange),
    'deep': _MoodMeta('🤔', 'Deep', Colors.indigo),
    'embarrassing': _MoodMeta('😳', 'Embarrassing', AppColors.primaryDark),
  };

  static const _avatarPool = [
    '👻', '🎭', '🦊', '🔥', '💀', '🐺', '🦉', '🐙',
  ];

  // ── Time‑ago helper ───────────────────────────────────────────────────────
  static String _timeAgo(Timestamp? timestamp) {
    if (timestamp == null) return 'Just now';
    final diff = DateTime.now().difference(timestamp.toDate());
    if (diff.inSeconds < 60) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    return '${(diff.inDays / 7).floor()}w ago';
  }

  // ── Build ─────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF121212) : const Color(0xFFF0F2F5),
      floatingActionButton: _buildFab(),
      body: CustomScrollView(
        physics: const BouncingScrollPhysics(),
        slivers: [
          _buildSliverAppBar(),
          _buildStreamContent(isDark),
        ],
      ),
    );
  }

  Widget _buildSliverAppBar() {
    return SliverAppBar(
      expandedHeight: 140,
      pinned: true,
      backgroundColor: Colors.transparent,
      elevation: 0,
      flexibleSpace: FlexibleSpaceBar(
        background: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [Color(0xFF2B2620), Color(0xFF1F1B17), Color(0xFF15120F)],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ),
          ),
          child: const SafeArea(
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Confessions',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 32,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 1.2,
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    'Share your thoughts anonymously 🤫',
                    style: TextStyle(
                      color: Colors.white70,
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStreamContent(bool isDark) {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('confessions')
          .orderBy('createdAt', descending: true)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return SliverFillRemaining(
            child: Center(
              child: Text(
                'Something went wrong 😕',
                style: TextStyle(color: Colors.grey.shade500, fontSize: 16),
              ),
            ),
          );
        }

        if (snapshot.connectionState == ConnectionState.waiting) {
          return const SliverFillRemaining(
            child: Center(
              child: CircularProgressIndicator(color: AppColors.primary),
            ),
          );
        }

        final docs = snapshot.data?.docs ?? [];

        if (docs.isEmpty) {
          return SliverFillRemaining(
            child: _buildEmptyState(),
          );
        }

        return SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 100),
          sliver: SliverList(
            delegate: SliverChildBuilderDelegate(
              (context, index) {
                final doc = docs[index];
                final data = doc.data() as Map<String, dynamic>;
                return _ConfessionCard(
                  docId: doc.id,
                  data: data,
                  currentUid: _currentUser.uid,
                  onTap: () => _openDetail(doc.id, data),
                ).animate()
                 .fadeIn(duration: 400.ms, delay: (index * 50).ms)
                 .slideY(begin: 0.1, end: 0, duration: 400.ms, curve: Curves.easeOutQuad);
              },
              childCount: docs.length,
            ),
          ),
        );
      },
    );
  }

  // ── Empty state ───────────────────────────────────────────────────────────
  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Text('🔮', style: TextStyle(fontSize: 64)),
          const SizedBox(height: 24),
          const Text(
            'No confessions yet',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Colors.grey),
          ),
          const SizedBox(height: 8),
          const Text(
            'Be the first to share your secret.',
            style: TextStyle(color: Colors.grey, fontSize: 16),
          ),
          const SizedBox(height: 32),
          Container(
            decoration: BoxDecoration(
              gradient: const LinearGradient(colors: [AppColors.primary, AppColors.primaryDark]),
              borderRadius: BorderRadius.circular(30),
            ),
            child: ElevatedButton(
              onPressed: _showComposeSheet,
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.transparent,
                shadowColor: Colors.transparent,
                padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
              ),
              child: const Text(
                'Write a Confession',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white),
              ),
            ),
          ),
        ],
      ).animate().fadeIn(duration: 600.ms).scale(begin: const Offset(0.9, 0.9)),
    );
  }

  // ── FAB ────────────────────────────────────────────────────────────────────
  Widget _buildFab() {
    return Container(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: const LinearGradient(
          colors: [AppColors.primary, AppColors.primaryDark],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withOpacity(0.5),
            blurRadius: 15,
            spreadRadius: 2,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: FloatingActionButton(
        backgroundColor: Colors.transparent,
        elevation: 0,
        onPressed: _showComposeSheet,
        child: const Icon(Icons.edit_note, color: Colors.white, size: 28),
      ),
    ).animate(onPlay: (c) => c.repeat(reverse: true))
     .scale(begin: const Offset(1, 1), end: const Offset(1.05, 1.05), duration: 2.seconds, curve: Curves.easeInOut);
  }

  // ── Navigate to detail ────────────────────────────────────────────────────
  void _openDetail(String docId, Map<String, dynamic> data) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => Container(
        height: MediaQuery.of(context).size.height * 0.85,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: Theme.of(context).scaffoldBackgroundColor,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
        ),
        child: ConfessionDetailScreen(
          confessionId: docId,
          confessionData: data,
        ),
      ),
    );
  }

  // ── Compose Bottom Sheet ──────────────────────────────────────────────────
  void _showComposeSheet() {
    final textController = TextEditingController();
    String selectedMood = 'funny';
    bool isPosting = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return Container(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(ctx).viewInsets.bottom,
              ),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [Color(0xFF15120F), Color(0xFF1F1B17)],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                ),
                borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Handle bar
                    Center(
                      child: Container(
                        width: 48,
                        height: 5,
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.3),
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),

                    // Title
                    const Row(
                      children: [
                        Text(
                          'Share a Confession',
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                        SizedBox(width: 8),
                        Text('🎭', style: TextStyle(fontSize: 22)),
                      ],
                    ),
                    const SizedBox(height: 20),

                    // Text field
                    Container(
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.05),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: Colors.white.withOpacity(0.1)),
                      ),
                      child: TextField(
                        controller: textController,
                        maxLines: 5,
                        maxLength: 500,
                        cursorColor: AppColors.primary,
                        decoration: InputDecoration(
                          hintText: "What's on your mind? Stay anonymous...",
                          hintStyle: TextStyle(color: Colors.white.withOpacity(0.4)),
                          border: InputBorder.none,
                          contentPadding: const EdgeInsets.all(20),
                          counterStyle: TextStyle(color: Colors.white.withOpacity(0.5)),
                        ),
                        style: const TextStyle(
                          fontSize: 16,
                          height: 1.5,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),

                    // Mood chips
                    const Text(
                      'Select a Mood',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: Colors.white70,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: _moodTags.entries.map((entry) {
                        final isSelected = selectedMood == entry.key;
                        return GestureDetector(
                          onTap: () {
                            setSheetState(() => selectedMood = entry.key);
                          },
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? entry.value.color.withOpacity(0.8)
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: isSelected
                                    ? entry.value.color
                                    : Colors.white.withOpacity(0.3),
                                width: 1.5,
                              ),
                            ),
                            child: Text(
                              '${entry.value.emoji} ${entry.value.label}',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: isSelected
                                    ? FontWeight.bold
                                    : FontWeight.w500,
                                color: isSelected
                                    ? Colors.white
                                    : Colors.white70,
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 32),

                    // Post button
                    SizedBox(
                      width: double.infinity,
                      height: 56,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [AppColors.primary, AppColors.primaryDark],
                          ),
                          borderRadius: BorderRadius.circular(28),
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.primary.withOpacity(0.4),
                              blurRadius: 12,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: ElevatedButton(
                          onPressed: isPosting
                              ? null
                              : () async {
                                  final text = textController.text.trim();
                                  if (text.isEmpty) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text('Write something first! ✍️'),
                                        behavior: SnackBarBehavior.floating,
                                      ),
                                    );
                                    return;
                                  }

                                  setSheetState(() => isPosting = true);

                                  try {
                                    final randomAvatar = _avatarPool[
                                        Random().nextInt(_avatarPool.length)];

                                    await FirebaseFirestore.instance
                                        .collection('confessions')
                                        .add({
                                      'text': text,
                                      'moodTag': selectedMood,
                                      'anonymousAvatar': randomAvatar,
                                      'authorUid': _currentUser.uid,
                                      'sparkCount': 0,
                                      'commentCount': 0,
                                      'sparkedBy': <String>[],
                                      'createdAt':
                                          FieldValue.serverTimestamp(),
                                    });

                                    if (ctx.mounted) Navigator.pop(ctx);

                                    if (mounted) {
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                        const SnackBar(
                                          content: Text('Confession posted! 🤫✨'),
                                          backgroundColor: AppColors.primary,
                                          behavior: SnackBarBehavior.floating,
                                        ),
                                      );
                                    }
                                  } catch (e) {
                                    setSheetState(() => isPosting = false);
                                    if (mounted) {
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                        SnackBar(
                                          content: Text('Failed to post: $e'),
                                          backgroundColor: Colors.red,
                                          behavior: SnackBarBehavior.floating,
                                        ),
                                      );
                                    }
                                  }
                                },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.transparent,
                            shadowColor: Colors.transparent,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(28),
                            ),
                          ),
                          child: isPosting
                              ? const SizedBox(
                                  width: 24,
                                  height: 24,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Text(
                                  'Post Anonymously',
                                  style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.white,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                        ),
                      ),
                    ),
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

// ═══════════════════════════════════════════════════════════════════════════════
// Confession Card Widget
// ═══════════════════════════════════════════════════════════════════════════════
class _ConfessionCard extends StatelessWidget {
  final String docId;
  final Map<String, dynamic> data;
  final String currentUid;
  final VoidCallback onTap;

  const _ConfessionCard({
    required this.docId,
    required this.data,
    required this.currentUid,
    required this.onTap,
  });

  static const _moodTags = _ConfessionFeedScreenState._moodTags;

  @override
  Widget build(BuildContext context) {
    final text = data['text'] as String? ?? '';
    final moodTag = data['moodTag'] as String? ?? 'funny';
    final avatar = data['anonymousAvatar'] as String? ?? '👻';
    final sparkCount = data['sparkCount'] as int? ?? 0;
    final commentCount = data['commentCount'] as int? ?? 0;
    final sparkedBy = List<String>.from(data['sparkedBy'] ?? []);
    final createdAt = data['createdAt'] as Timestamp?;
    final hasSparked = sparkedBy.contains(currentUid);
    final mood = _moodTags[moodTag];
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 24),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              (mood?.color ?? AppColors.primary).withValues(alpha: isDark ? 0.15 : 0.08),
              (mood?.color ?? AppColors.primary).withValues(alpha: isDark ? 0.05 : 0.02),
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          color: isDark ? Colors.black.withValues(alpha: 0.6) : Colors.white.withValues(alpha: 0.9),
          borderRadius: BorderRadius.circular(28),
          border: Border.all(
            color: (mood?.color ?? AppColors.primary).withValues(alpha: isDark ? 0.3 : 0.4),
            width: 1.5,
          ),
          boxShadow: [
            BoxShadow(
              color: (mood?.color ?? AppColors.primary).withValues(alpha: isDark ? 0.2 : 0.15),
              blurRadius: 24,
              offset: const Offset(0, 10),
              spreadRadius: -2,
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(26),
          child: Stack(
            children: [
              // Ambient top-left glow
              Positioned(
                top: -30,
                left: -30,
                child: Container(
                  width: 100,
                  height: 100,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: (mood?.color ?? AppColors.primary).withValues(alpha: 0.2),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // ── Header row ──────────────────────────────────────────────────
                    Row(
                      children: [
                        // Avatar circle
                        Container(
                          width: 52,
                          height: 52,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LinearGradient(
                              colors: [
                                (mood?.color ?? Colors.grey).withValues(alpha: 0.2),
                                (mood?.color ?? Colors.grey).withValues(alpha: 0.05),
                              ],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            border: Border.all(
                              color: (mood?.color ?? Colors.grey).withValues(alpha: 0.3),
                              width: 1.5,
                            ),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            avatar,
                            style: const TextStyle(fontSize: 26),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Anonymous',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16,
                                  color: isDark ? Colors.white : Colors.black87,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                _ConfessionFeedScreenState._timeAgo(createdAt),
                                style: TextStyle(
                                  fontSize: 13,
                                  fontStyle: FontStyle.italic,
                                  color: isDark ? Colors.grey.shade400 : Colors.grey.shade500,
                                ),
                              ),
                            ],
                          ),
                        ),
                        // Mood chip
                        if (mood != null)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  mood.color,
                                  mood.color.withValues(alpha: 0.8),
                                ],
                              ),
                              borderRadius: BorderRadius.circular(16),
                              boxShadow: [
                                BoxShadow(
                                  color: mood.color.withValues(alpha: 0.3),
                                  blurRadius: 6,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            child: Text(
                              '${mood.emoji} ${mood.label}',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 20),

                    // ── Confession text ─────────────────────────────────────────────
                    Text(
                      text,
                      style: TextStyle(
                        fontSize: 16,
                        height: 1.6,
                        letterSpacing: 0.2,
                        color: isDark ? Colors.white.withValues(alpha: 0.95) : Colors.black87,
                      ),
                    ),
                    const SizedBox(height: 24),

                    // ── Action row ──────────────────────────────────────────────────
                    Row(
                      children: [
                        // Spark button
                        InkWell(
                          borderRadius: BorderRadius.circular(20),
                          onTap: () => _toggleSpark(context, hasSparked),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                            decoration: BoxDecoration(
                              color: hasSparked ? AppColors.primary.withValues(alpha: 0.1) : Colors.transparent,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: hasSparked ? AppColors.primary.withValues(alpha: 0.5) : (isDark ? Colors.white24 : Colors.black12),
                              ),
                            ),
                            child: Row(
                              children: [
                                hasSparked
                                    ? const Text('❤️', style: TextStyle(fontSize: 18))
                                        .animate()
                                        .scale(begin: const Offset(0.5, 0.5), duration: 200.ms, curve: Curves.easeOutBack)
                                    : const Text('🤍', style: TextStyle(fontSize: 18)),
                                const SizedBox(width: 6),
                                Text(
                                  sparkCount > 0 ? '$sparkCount' : 'Like',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: hasSparked ? FontWeight.bold : FontWeight.w600,
                                    color: hasSparked 
                                        ? AppColors.primary 
                                        : (isDark ? Colors.grey.shade400 : Colors.grey.shade600),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),

                        // Comment button
                        InkWell(
                          borderRadius: BorderRadius.circular(20),
                          onTap: onTap,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                            decoration: BoxDecoration(
                              color: Colors.transparent,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: isDark ? Colors.white24 : Colors.black12,
                              ),
                            ),
                            child: Row(
                              children: [
                                const Text('💬', style: TextStyle(fontSize: 18)),
                                const SizedBox(width: 6),
                                Text(
                                  commentCount > 0 ? '$commentCount' : 'Comment',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: isDark ? Colors.grey.shade400 : Colors.grey.shade600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),

                        const Spacer(),

                        // Share
                        IconButton(
                          icon: Icon(Icons.ios_share, size: 20, color: isDark ? Colors.grey.shade400 : Colors.grey.shade600),
                          onPressed: () {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Sharing coming soon!')),
                            );
                          },
                        ),

                        // Menu
                        PopupMenuButton<String>(
                          icon: Icon(Icons.more_horiz, color: isDark ? Colors.grey.shade400 : Colors.grey.shade600),
                          onSelected: (value) {
                            if (value == 'report') {
                              _showReportDialog(context);
                            }
                          },
                          itemBuilder: (BuildContext context) => <PopupMenuEntry<String>>[
                            const PopupMenuItem<String>(
                              value: 'report',
                              child: Row(
                                children: [
                                  Icon(Icons.flag, color: Colors.red, size: 20),
                                  SizedBox(width: 8),
                                  Text('Report', style: TextStyle(color: Colors.red)),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Toggle spark ──────────────────────────────────────────────────────────
  void _toggleSpark(BuildContext context, bool hasSparked) {
    final ref =
        FirebaseFirestore.instance.collection('confessions').doc(docId);

    if (hasSparked) {
      ref.update({
        'sparkedBy': FieldValue.arrayRemove([currentUid]),
        'sparkCount': FieldValue.increment(-1),
      });
    } else {
      ref.update({
        'sparkedBy': FieldValue.arrayUnion([currentUid]),
        'sparkCount': FieldValue.increment(1),
      });
    }
  }

  // ── Report dialog ─────────────────────────────────────────────────────────
  void _showReportDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Report Confession?', style: TextStyle(fontWeight: FontWeight.bold)),
        content: const Text(
          'This confession will be reviewed by our moderation team. '
          'False reports may lead to action on your account.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel', style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            style:
                ElevatedButton.styleFrom(
                  backgroundColor: Colors.red,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
            onPressed: () {
              FirebaseFirestore.instance.collection('reports').add({
                'type': 'confession',
                'confessionId': docId,
                'reportedBy': currentUid,
                'createdAt': FieldValue.serverTimestamp(),
              });
              Navigator.pop(context);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Report submitted. Thank you. 🙏'),
                  backgroundColor: AppColors.primary,
                  behavior: SnackBarBehavior.floating,
                ),
              );
            },
            child: const Text(
              'Report',
              style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
// Mood metadata helper
// ═══════════════════════════════════════════════════════════════════════════════
class _MoodMeta {
  final String emoji;
  final String label;
  final Color color;
  const _MoodMeta(this.emoji, this.label, this.color);
}
