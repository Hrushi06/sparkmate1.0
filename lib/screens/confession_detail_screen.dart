import 'dart:math';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:sparkmate/theme/app_colors.dart';

class ConfessionDetailScreen extends StatefulWidget {
  final String confessionId;
  final Map<String, dynamic> confessionData;

  const ConfessionDetailScreen({
    super.key,
    required this.confessionId,
    required this.confessionData,
  });

  @override
  State<ConfessionDetailScreen> createState() => _ConfessionDetailScreenState();
}

class _ConfessionDetailScreenState extends State<ConfessionDetailScreen> {
  final _currentUser = FirebaseAuth.instance.currentUser!;
  final _commentController = TextEditingController();
  bool _isSendingComment = false;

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

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  // ── Build ─────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Theme.of(context).appBarTheme.backgroundColor ?? (isDark ? const Color(0xFF1E1E1E) : Colors.white),
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: isDark ? Colors.white : Colors.black87),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'Confession',
          style: TextStyle(
            color: isDark ? Colors.white : Colors.black87,
            fontWeight: FontWeight.bold,
            fontSize: 20,
          ),
        ),
      ),
      body: Column(
        children: [
          // ── Scrollable content ────────────────────────────────────────────
          Expanded(
            child: ListView(
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              children: [
                _buildConfessionCard(),
                const SizedBox(height: 20),
                _buildCommentsSection(),
              ],
            ),
          ),

          // ── Comment input bar (pinned) ────────────────────────────────────
          _buildCommentInputBar(),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // Full confession card (detail view – larger text, no onTap)
  // ═══════════════════════════════════════════════════════════════════════════
  Widget _buildConfessionCard() {
    final data = widget.confessionData;
    final text = data['text'] as String? ?? '';
    final moodTag = data['moodTag'] as String? ?? 'funny';
    final avatar = data['anonymousAvatar'] as String? ?? '👻';
    final sparkCount = data['sparkCount'] as int? ?? 0;
    final commentCount = data['commentCount'] as int? ?? 0;
    final createdAt = data['createdAt'] as Timestamp?;
    final mood = _moodTags[moodTag];

    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.all(24),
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Header ────────────────────────────────────────────────────────
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: (mood?.color ?? Colors.grey).withOpacity(0.12),
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Text(avatar, style: const TextStyle(fontSize: 24)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Anonymous',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 16,
                        color: isDark ? Colors.white : Colors.black87,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _timeAgo(createdAt),
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark ? Colors.grey.shade400 : Colors.grey.shade500,
                      ),
                    ),
                  ],
                ),
              ),
              if (mood != null)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: mood.color.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    '${mood.emoji} ${mood.label}',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: mood.color,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 18),

          // ── Text (larger in detail view) ──────────────────────────────────
          Text(
            text,
            style: TextStyle(
              fontSize: 17,
              height: 1.6,
              color: isDark ? Colors.white.withOpacity(0.9) : Colors.black87,
            ),
          ),
          const SizedBox(height: 16),

          Divider(color: isDark ? const Color(0xFF3A3A3A) : Colors.grey.shade200, height: 1),
          const SizedBox(height: 12),

          // ── Stats row ─────────────────────────────────────────────────────
          Row(
            children: [
              Text(
                '🔥 $sparkCount Sparks',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: isDark ? Colors.grey.shade400 : Colors.grey.shade600,
                ),
              ),
              const SizedBox(width: 20),
              Text(
                '💬 $commentCount Comments',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: isDark ? Colors.grey.shade400 : Colors.grey.shade600,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // Comments section with StreamBuilder
  // ═══════════════════════════════════════════════════════════════════════════
  Widget _buildCommentsSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        StreamBuilder<QuerySnapshot>(
          stream: FirebaseFirestore.instance
              .collection('confessions')
              .doc(widget.confessionId)
              .collection('comments')
              .orderBy('createdAt', descending: false)
              .snapshots(),
          builder: (context, snapshot) {
            final docs = snapshot.data?.docs ?? [];
            final count = docs.length;

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    'Comments 💬 ($count)',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                      color: Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87,
                    ),
                  ),
                ),

                if (snapshot.connectionState == ConnectionState.waiting &&
                    docs.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: Center(
                      child: CircularProgressIndicator(
                        color: AppColors.primary,
                      ),
                    ),
                  )
                else if (docs.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Center(
                      child: Text(
                        'No comments yet. Be the first! 💬',
                        style: TextStyle(
                          color: Colors.grey.shade500,
                          fontSize: 14,
                        ),
                      ),
                    ),
                  )
                else
                  ...docs.map((doc) {
                    final commentData = doc.data() as Map<String, dynamic>;
                    return _buildCommentTile(commentData);
                  }),
              ],
            );
          },
        ),
      ],
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // Individual comment tile
  // ═══════════════════════════════════════════════════════════════════════════
  Widget _buildCommentTile(Map<String, dynamic> commentData) {
    final text = commentData['text'] as String? ?? '';
    final avatar = commentData['anonymousAvatar'] as String? ?? '👻';
    final authorUid = commentData['authorUid'] as String? ?? '';
    final createdAt = commentData['createdAt'] as Timestamp?;
    final confessionAuthorUid =
        widget.confessionData['authorUid'] as String? ?? '';

    // Show reveal button only if:
    // 1) The comment is NOT by the current user
    // 2) The current user is NOT the confession author viewing their own post's comment
    //    (actually: we show reveal when the viewer wants to connect with the commenter)
    //    The spec says: show if comment author != currentUser AND confession author != currentUser
    final bool showReveal = authorUid != _currentUser.uid &&
        confessionAuthorUid != _currentUser.uid;

    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? Colors.white.withValues(alpha: 0.05) : Colors.white.withValues(alpha: 0.8),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark ? Colors.white.withValues(alpha: 0.05) : Colors.black.withValues(alpha: 0.05),
          width: 1,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Avatar
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: AppColors.primary.withOpacity(0.1),
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: Text(avatar, style: const TextStyle(fontSize: 18)),
          ),
          const SizedBox(width: 12),

          // Content
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      'Anonymous',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                        color: isDark ? Colors.white : Colors.black87,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      _timeAgo(createdAt),
                      style: TextStyle(
                        fontSize: 11,
                        color: isDark ? Colors.grey.shade400 : Colors.grey.shade500,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  text,
                  style: TextStyle(
                    fontSize: 14,
                    height: 1.4,
                    color: isDark ? Colors.white.withOpacity(0.9) : Colors.black87,
                  ),
                ),
              ],
            ),
          ),

          // Reveal button
          if (showReveal)
            GestureDetector(
              onTap: () => _handleReveal(authorUid),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [AppColors.primarySoft, AppColors.primaryDark],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.primary.withValues(alpha: 0.3),
                      blurRadius: 8,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: const Text(
                  '👀 Reveal Identity',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // Reveal system
  // ═══════════════════════════════════════════════════════════════════════════
  Future<void> _handleReveal(String commentAuthorUid) async {
    final myUid = _currentUser.uid;
    final confessionId = widget.confessionId;
    final revealRef = FirebaseFirestore.instance.collection('reveal_requests');

    try {
      // 1. Check if the OTHER person already sent a reveal request TO me
      final reverseQuery = await revealRef
          .where('fromUid', isEqualTo: commentAuthorUid)
          .where('toUid', isEqualTo: myUid)
          .where('confessionId', isEqualTo: confessionId)
          .where('status', isEqualTo: 'pending')
          .limit(1)
          .get();

      if (reverseQuery.docs.isNotEmpty) {
        // ── MUTUAL REVEAL → MATCH! ──────────────────────────────────────
        final existingDoc = reverseQuery.docs.first;
        // Accepting their request is enough: the onRevealAccepted Cloud
        // Function creates the match and the chat for both of you.
        await existingDoc.reference.update({'status': 'matched'});

        // Show celebration dialog
        if (mounted) {
          _showMatchDialog();
        }
        return;
      }

      // 2. Check if I already sent a request to this person for this confession
      final existingMyRequest = await revealRef
          .where('fromUid', isEqualTo: myUid)
          .where('toUid', isEqualTo: commentAuthorUid)
          .where('confessionId', isEqualTo: confessionId)
          .limit(1)
          .get();

      if (existingMyRequest.docs.isNotEmpty) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('You already sent a reveal request! ⏳'),
              behavior: SnackBarBehavior.floating,
              backgroundColor: Colors.orange,
            ),
          );
        }
        return;
      }

      // 3. Create a new reveal request
      await revealRef.add({
        'fromUid': myUid,
        'toUid': commentAuthorUid,
        'confessionId': confessionId,
        'status': 'pending',
        'createdAt': FieldValue.serverTimestamp(),
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content:
                Text('Reveal request sent! If they reveal back, you\'ll match! ✨'),
            backgroundColor: AppColors.primary,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Something went wrong: $e'),
            backgroundColor: Colors.red,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  // ── Match celebration dialog ──────────────────────────────────────────────
  void _showMatchDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        contentPadding: const EdgeInsets.all(28),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              '🎉',
              style: TextStyle(fontSize: 56),
            ),
            const SizedBox(height: 16),
            const Text(
              "It's a Reveal Match!",
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.bold,
                color: Colors.black87,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'You both wanted to connect.\nStart chatting now!',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 15,
                height: 1.5,
                color: Colors.grey.shade600,
              ),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [AppColors.primary, AppColors.primarySoft],
                  ),
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.primary.withOpacity(0.3),
                      blurRadius: 8,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.pop(context); // close dialog
                    Navigator.pop(context); // go back to feed
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.transparent,
                    shadowColor: Colors.transparent,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(24),
                    ),
                  ),
                  child: const Text(
                    'Awesome! 🥳',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // Comment input bar (pinned at bottom)
  // ═══════════════════════════════════════════════════════════════════════════
  Widget _buildCommentInputBar() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.06),
            blurRadius: 8,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF2A2A2A) : Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(24),
                ),
                child: TextField(
                  controller: _commentController,
                  style: TextStyle(color: isDark ? Colors.white : Colors.black),
                  decoration: const InputDecoration(
                    hintText: 'Add a comment anonymously...',
                    hintStyle: TextStyle(color: Colors.grey),
                    border: InputBorder.none,
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                  ),
                  maxLines: null,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _sendComment(),
                ),
              ),
            ),
            const SizedBox(width: 8),
            GestureDetector(
              onTap: _isSendingComment ? null : _sendComment,
              child: Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [AppColors.primary, AppColors.primarySoft],
                  ),
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.primary.withOpacity(0.3),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: _isSendingComment
                    ? const Padding(
                        padding: EdgeInsets.all(12),
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.send, color: Colors.white, size: 20),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Send comment ──────────────────────────────────────────────────────────
  Future<void> _sendComment() async {
    final text = _commentController.text.trim();
    if (text.isEmpty) return;

    setState(() => _isSendingComment = true);
    FocusScope.of(context).unfocus();

    try {
      final randomAvatar = _avatarPool[Random().nextInt(_avatarPool.length)];

      await FirebaseFirestore.instance
          .collection('confessions')
          .doc(widget.confessionId)
          .collection('comments')
          .add({
        'text': text,
        'authorUid': _currentUser.uid,
        'anonymousAvatar': randomAvatar,
        'createdAt': FieldValue.serverTimestamp(),
      });

      // Increment commentCount on parent confession
      await FirebaseFirestore.instance
          .collection('confessions')
          .doc(widget.confessionId)
          .update({
        'commentCount': FieldValue.increment(1),
      });

      _commentController.clear();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to post comment: $e'),
            backgroundColor: Colors.red,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSendingComment = false);
    }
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
