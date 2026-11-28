import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:sparkmate/widgets/pulse_widgets.dart';
import 'package:sparkmate/screens/call_screen.dart';
import 'package:sparkmate/screens/profile_detail_screen.dart';
import 'package:sparkmate/screens/report_screen.dart';
import 'package:sparkmate/services/chat_service.dart';
import 'package:sparkmate/services/match_service.dart';
import 'package:sparkmate/theme/app_colors.dart';
import 'package:sparkmate/theme/app_type.dart';
import 'package:sparkmate/widgets/chat/chat_input_bar.dart';
import 'package:sparkmate/widgets/chat/voice_message_player.dart';

class ChatScreen extends StatefulWidget {
  final String otherUserId;
  final String otherUserName;
  final String? otherUserPhoto;

  /// Who the open chat is with, so notifications for it are skipped.
  static String? activeChatUserId;

  const ChatScreen({
    super.key,
    required this.otherUserId,
    required this.otherUserName,
    this.otherUserPhoto,
  });

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _controller = TextEditingController();
  final _focus = FocusNode();
  final _myUid = FirebaseAuth.instance.currentUser!.uid;
  late final ChatService _chat = ChatService(_myUid, widget.otherUserId);

  late final Stream<QuerySnapshot<Map<String, dynamic>>> _messages = _chat.messages();
  late final Stream<DocumentSnapshot<Map<String, dynamic>>> _chatDoc = _chat.chatDoc();
  // Separate listener for the pinned Daily Pulse card.
  late final Stream<DocumentSnapshot<Map<String, dynamic>>> _pulseDoc = _chat.chatDoc();
  late final Stream<DocumentSnapshot<Map<String, dynamic>>> _otherUser = FirebaseFirestore
      .instance
      .collection('users')
      .doc(widget.otherUserId)
      .snapshots();

  bool _isPremium = false;
  int _uploads = 0;
  Map<String, dynamic>? _replyingTo; // {id, text, sender}
  final Set<String> _seenRequested = {};

  @override
  void initState() {
    super.initState();
    ChatScreen.activeChatUserId = widget.otherUserId;
    FirebaseFirestore.instance.collection('users').doc(_myUid).get().then((doc) {
      if (mounted) setState(() => _isPremium = doc.data()?['isPremium'] == true);
    });
  }

  @override
  void dispose() {
    if (ChatScreen.activeChatUserId == widget.otherUserId) {
      ChatScreen.activeChatUserId = null;
    }
    _chat.dispose();
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  // ── Sending ──────────────────────────────────────────────────────────

  Future<void> _sendText(String text) async {
    final reply = _replyingTo;
    _controller.clear();
    setState(() => _replyingTo = null);
    _chat.onTextChanged('');
    try {
      await _chat.sendText(text, replyTo: reply);
    } catch (e) {
      _toast("Message not sent. Check your connection.");
      // Give the text back so it isn't lost.
      if (_controller.text.isEmpty) _controller.text = text;
    }
  }

  Future<void> _pickImage(ImageSource source) async {
    final picked = await ImagePicker().pickImage(
      source: source,
      imageQuality: 75,
      maxWidth: 1600,
      maxHeight: 1600,
    );
    if (picked == null) return;
    await _upload(() => _chat.sendImage(File(picked.path), replyTo: _takeReply()),
        "Photo couldn't be sent.");
  }

  Future<void> _sendVoice(File file, Duration duration) => _upload(
        () => _chat.sendVoice(file, duration, replyTo: _takeReply()),
        "Voice message couldn't be sent.",
      );

  Map<String, dynamic>? _takeReply() {
    final r = _replyingTo;
    if (r != null) setState(() => _replyingTo = null);
    return r;
  }

  Future<void> _upload(Future<void> Function() job, String error) async {
    setState(() => _uploads++);
    try {
      await job();
    } catch (e) {
      debugPrint('Chat upload failed: $e');
      _toast(error);
    } finally {
      if (mounted) setState(() => _uploads--);
    }
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  // ── Read receipts ────────────────────────────────────────────────────

  void _markSeen(List<QueryDocumentSnapshot<Map<String, dynamic>>> docs) {
    final refs = <DocumentReference>[];
    for (final d in docs) {
      final data = d.data();
      if (data['senderId'] == widget.otherUserId &&
          data['seen'] != true &&
          _seenRequested.add(d.id)) {
        refs.add(d.reference);
      }
    }
    if (refs.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _chat.markSeen(refs));
    }
  }

  // ── Navigation ───────────────────────────────────────────────────────

  Future<void> _openProfile() async {
    try {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(widget.otherUserId)
          .get();
      final data = doc.data();
      if (data == null || !mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ProfileDetailScreen(
            user: {...data, 'uid': doc.id},
            showActions: false,
          ),
        ),
      );
    } catch (_) {
      _toast("Couldn't open profile.");
    }
  }

  void _startCall(String name, String? photo) {
    if (CallScreen.inCall) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CallScreen.outgoing(
          otherUserId: widget.otherUserId,
          otherName: name,
          otherPhoto: photo,
        ),
      ),
    );
  }

  // ── Build ────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _otherUser,
      builder: (context, userSnap) {
        final other = userSnap.data?.data() ?? const {};
        final name = (other['name'] as String?)?.trim().isNotEmpty == true
            ? other['name'] as String
            : widget.otherUserName;
        final photo = (other['photoUrl'] as String?)?.isNotEmpty == true
            ? other['photoUrl'] as String
            : widget.otherUserPhoto;

        return Scaffold(
          backgroundColor: AppColors.background(context),
          appBar: _appBar(name, photo, other),
          body: Column(
            children: [
              _pulseBanner(name),
              Expanded(child: _messageList()),
              if (_replyingTo != null) _replyBanner(),
              ChatInputBar(
                controller: _controller,
                focusNode: _focus,
                busy: _uploads > 0,
                onChanged: _chat.onTextChanged,
                onSendText: _sendText,
                onPickImage: _pickImage,
                onSendVoice: _sendVoice,
              ),
            ],
          ),
        );
      },
    );
  }

  PreferredSizeWidget _appBar(String name, String? photo, Map<String, dynamic> other) {
    final verified = other['verificationStatus'] == 'verified';
    return AppBar(
      backgroundColor: AppColors.surface(context),
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      titleSpacing: 0,
      leading: IconButton(
        icon: Icon(Icons.arrow_back, color: AppColors.textPrimary(context)),
        onPressed: () => Navigator.pop(context),
      ),
      title: InkWell(
        onTap: _openProfile,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: AppColors.themePrimaryLight(context),
                backgroundImage: (photo != null && photo.isNotEmpty)
                    ? CachedNetworkImageProvider(photo)
                    : null,
                child: (photo == null || photo.isEmpty)
                    ? Text(
                        name.isNotEmpty ? name[0].toUpperCase() : '?',
                        style: TextStyle(
                            color: AppColors.themePrimary(context),
                            fontWeight: FontWeight.bold),
                      )
                    : null,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppType.serif(context, size: 19, weight: FontWeight.w500),
                          ),
                        ),
                        if (verified) ...[
                          const SizedBox(width: 4),
                          const Icon(Icons.verified, color: AppColors.verified, size: 16),
                        ],
                      ],
                    ),
                    _presenceLine(other),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        IconButton(
          tooltip: 'Voice call',
          icon: Icon(Icons.call_outlined, color: AppColors.textPrimary(context)),
          onPressed: () => _startCall(name, photo),
        ),
        PopupMenuButton<String>(
          icon: Icon(Icons.more_vert, color: AppColors.textPrimary(context)),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          onSelected: (value) async {
            if (value == 'profile') _openProfile();
            if (value == 'unmatch') _confirmUnmatch();
            if (value == 'block') _confirmBlock();
            if (value == 'report') {
              final result = await Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => ReportScreen(
                    reportedUserId: widget.otherUserId,
                    reportedUserName: name,
                  ),
                ),
              );
              if (result == "blocked" && mounted) Navigator.pop(context);
            }
          },
          itemBuilder: (_) => const [
            PopupMenuItem(
              value: 'profile',
              child: Row(children: [
                Icon(Icons.person_outline, size: 20),
                SizedBox(width: 10),
                Text('View profile'),
              ]),
            ),
            PopupMenuItem(
              value: 'unmatch',
              child: Row(children: [
                Icon(Icons.heart_broken, color: AppColors.warning, size: 20),
                SizedBox(width: 10),
                Text('Unmatch'),
              ]),
            ),
            PopupMenuItem(
              value: 'block',
              child: Row(children: [
                Icon(Icons.block, color: AppColors.error, size: 20),
                SizedBox(width: 10),
                Text('Block User', style: TextStyle(color: AppColors.error)),
              ]),
            ),
            PopupMenuItem(
              value: 'report',
              child: Row(children: [
                Icon(Icons.flag_outlined, color: AppColors.error, size: 20),
                SizedBox(width: 10),
                Text('Report User', style: TextStyle(color: AppColors.error)),
              ]),
            ),
          ],
        ),
      ],
    );
  }

  /// "typing…", "online", "active 5m ago" or nothing.
  Widget _presenceLine(Map<String, dynamic> other) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _chatDoc,
      builder: (context, snap) {
        final typing = snap.data?.data()?['typing_${widget.otherUserId}'] == true;
        String? label;
        Color color = AppColors.textTertiary(context);
        if (typing) {
          label = 'typing…';
          color = AppColors.themePrimary(context);
        } else {
          final last = (other['lastActive'] as Timestamp?)?.toDate();
          final ago = last == null ? null : DateTime.now().difference(last);
          if (other['isOnline'] == true && ago != null && ago < const Duration(minutes: 10)) {
            label = 'online';
            color = AppColors.success;
          } else if (ago != null) {
            label = 'active ${_ago(ago)}';
          }
        }
        if (label == null) return const SizedBox.shrink();
        return Text(label, style: AppType.sans(context, size: 12, color: color));
      },
    );
  }

  static String _ago(Duration d) {
    if (d.inMinutes < 1) return 'just now';
    if (d.inMinutes < 60) return '${d.inMinutes}m ago';
    if (d.inHours < 24) return '${d.inHours}h ago';
    if (d.inDays < 7) return '${d.inDays}d ago';
    return 'a while ago';
  }

  // ── Messages ─────────────────────────────────────────────────────────

  /// Chats that started from a Pulse Like keep both answers pinned on top.
  Widget _pulseBanner(String otherName) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _pulseDoc,
      builder: (context, snap) {
        final pulse = snap.data?.data()?['pulse'];
        if (pulse is! Map) return const SizedBox.shrink();
        return PulseChatBanner(
          pulse: Map<String, dynamic>.from(pulse),
          myUid: _myUid,
          otherUid: widget.otherUserId,
          otherName: otherName,
        );
      },
    );
  }

  Widget _messageList() {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _messages,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text("Couldn't load messages.",
                  style: AppType.sans(context, color: AppColors.textSecondary(context))),
            ),
          );
        }
        if (!snapshot.hasData) {
          return Center(
              child: CircularProgressIndicator(color: AppColors.themePrimary(context)));
        }
        final docs = snapshot.data!.docs; // newest first
        _markSeen(docs);

        if (docs.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Text(
                "You matched! Say hello 👋",
                textAlign: TextAlign.center,
                style: AppType.serif(context, size: 22, color: AppColors.textSecondary(context)),
              ),
            ),
          );
        }

        // My newest message carries the Sent / Read label.
        final myLatestIndex = docs.indexWhere((d) => d.data()['senderId'] == _myUid);

        return GestureDetector(
          onTap: () => FocusScope.of(context).unfocus(),
          child: ListView.builder(
            reverse: true,
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
            itemCount: docs.length,
            itemBuilder: (context, index) {
              final doc = docs[index];
              final data = doc.data();
              final time = (data['timestamp'] as Timestamp?)?.toDate();
              final olderTime = index + 1 < docs.length
                  ? (docs[index + 1].data()['timestamp'] as Timestamp?)?.toDate()
                  : null;
              final showDay = time != null &&
                  (index == docs.length - 1 || olderTime == null || !_sameDay(time, olderTime));
              return Column(
                key: ValueKey(doc.id),
                children: [
                  if (showDay) _dayChip(time),
                  _MessageBubble(
                    data: data,
                    isMe: data['senderId'] == _myUid,
                    pending: doc.metadata.hasPendingWrites,
                    myUid: _myUid,
                    showStatus: index == myLatestIndex,
                    showReadReceipt: _isPremium,
                    onLongPress: () => _showMessageOptions(doc.id, data),
                    onDoubleTap: () => _react(doc.id, data, '❤️'),
                    onReactionTap: (emoji) => _react(doc.id, data, emoji),
                    onImageTap: (url) => _openImage(url),
                  ),
                ],
              );
            },
          ),
        );
      },
    );
  }

  static bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  Widget _dayChip(DateTime t) {
    final now = DateTime.now();
    String label;
    if (_sameDay(t, now)) {
      label = 'Today';
    } else if (_sameDay(t, now.subtract(const Duration(days: 1)))) {
      label = 'Yesterday';
    } else {
      const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
      label = '${t.day} ${months[t.month - 1]}${t.year != now.year ? ' ${t.year}' : ''}';
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        decoration: BoxDecoration(
          color: AppColors.surfaceAlt(context),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(label,
            style: AppType.sans(context, size: 12, color: AppColors.textSecondary(context))),
      ),
    );
  }

  Future<void> _react(String msgId, Map<String, dynamic> data, String emoji) async {
    final reactions = Map<String, dynamic>.from(data['reactions'] as Map? ?? {});
    HapticFeedback.selectionClick();
    try {
      await _chat.toggleReaction(msgId, emoji, reactions[_myUid] as String?);
    } catch (e) {
      _toast("Couldn't add reaction.");
    }
  }

  void _openImage(String url) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(
            backgroundColor: Colors.black,
            foregroundColor: Colors.white,
            elevation: 0,
          ),
          body: Center(
            child: InteractiveViewer(
              maxScale: 5,
              child: CachedNetworkImage(imageUrl: url, fit: BoxFit.contain),
            ),
          ),
        ),
      ),
    );
  }

  void _showMessageOptions(String msgId, Map<String, dynamic> data) {
    final isMe = data['senderId'] == _myUid;
    final mine = (data['reactions'] as Map?)?[_myUid];
    final text = (data['text'] as String?) ?? '';
    HapticFeedback.mediumImpact();

    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 18, 12, 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: ChatService.reactionEmojis.map((e) {
                  final selected = mine == e;
                  return InkWell(
                    borderRadius: BorderRadius.circular(999),
                    onTap: () {
                      Navigator.pop(sheetContext);
                      _react(msgId, data, e);
                    },
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: selected ? AppColors.themePrimaryLight(context) : null,
                      ),
                      child: Text(e, style: const TextStyle(fontSize: 28)),
                    ),
                  );
                }).toList(),
              ),
            ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.reply_rounded),
              title: const Text('Reply'),
              onTap: () {
                Navigator.pop(sheetContext);
                setState(() {
                  _replyingTo = {
                    'id': msgId,
                    'text': ChatService.previewOf(data),
                    'sender': data['senderId'],
                  };
                });
                _focus.requestFocus();
              },
            ),
            if (text.isNotEmpty)
              ListTile(
                leading: const Icon(Icons.copy_rounded),
                title: const Text('Copy'),
                onTap: () {
                  Navigator.pop(sheetContext);
                  Clipboard.setData(ClipboardData(text: text));
                  _toast('Copied');
                },
              ),
            if (isMe)
              ListTile(
                leading: const Icon(Icons.delete_outline, color: AppColors.error),
                title: const Text('Delete', style: TextStyle(color: AppColors.error)),
                onTap: () async {
                  Navigator.pop(sheetContext);
                  try {
                    await _chat.deleteMessage(msgId);
                  } catch (_) {
                    _toast("Couldn't delete message.");
                  }
                },
              ),
          ],
        ),
      ),
    );
  }

  Widget _replyBanner() {
    final r = _replyingTo!;
    final fromMe = r['sender'] == _myUid;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 8, 4, 8),
      decoration: BoxDecoration(
        color: AppColors.surface(context),
        border: Border(top: BorderSide(color: AppColors.divider(context))),
      ),
      child: Row(
        children: [
          Container(width: 3, height: 34, color: AppColors.themePrimary(context)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(fromMe ? 'Replying to yourself' : 'Replying to ${widget.otherUserName}',
                    style: AppType.sans(context,
                        size: 12, weight: FontWeight.w600, color: AppColors.themePrimary(context))),
                Text(
                  '${r['text'] ?? ''}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.sans(context, size: 13, color: AppColors.textSecondary(context)),
                ),
              ],
            ),
          ),
          IconButton(
            icon: Icon(Icons.close, size: 18, color: AppColors.textSecondary(context)),
            onPressed: () => setState(() => _replyingTo = null),
          ),
        ],
      ),
    );
  }

  // ── Unmatch / block ──────────────────────────────────────────────────

  void _confirmUnmatch() {
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Unmatch?'),
        content: Text(
          'This will remove your match with ${widget.otherUserName} and delete your conversation. This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.warning),
            onPressed: () async {
              Navigator.pop(dialogContext);
              try {
                await MatchService().unmatchUser(_myUid, widget.otherUserId);
                if (!mounted) return;
                _toast('Unmatched');
                Navigator.pop(context);
              } catch (_) {
                _toast("Couldn't unmatch. Try again.");
              }
            },
            child: const Text('Unmatch', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  void _confirmBlock() {
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(Icons.block, color: AppColors.error),
            SizedBox(width: 8),
            Text('Block User?'),
          ],
        ),
        content: Text(
          'This will block ${widget.otherUserName}. They won\'t be able to see your profile or contact you. Your match and conversation will be deleted.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () async {
              Navigator.pop(dialogContext);
              try {
                await MatchService().blockUser(_myUid, widget.otherUserId);
                if (!mounted) return;
                _toast('${widget.otherUserName} has been blocked');
                Navigator.pop(context);
              } catch (_) {
                _toast("Couldn't block. Try again.");
              }
            },
            child: const Text('Block', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({
    required this.data,
    required this.isMe,
    required this.pending,
    required this.myUid,
    required this.showStatus,
    required this.showReadReceipt,
    required this.onLongPress,
    required this.onDoubleTap,
    required this.onReactionTap,
    required this.onImageTap,
  });

  final Map<String, dynamic> data;
  final bool isMe;
  final bool pending;
  final String myUid;
  final bool showStatus;
  final bool showReadReceipt;
  final VoidCallback onLongPress;
  final VoidCallback onDoubleTap;
  final ValueChanged<String> onReactionTap;
  final ValueChanged<String> onImageTap;

  @override
  Widget build(BuildContext context) {
    final type = (data['type'] as String?) ?? 'text';
    final text = (data['text'] as String?) ?? '';
    final imageUrl = data['imageUrl'] as String?;
    final audioUrl = data['audioUrl'] as String?;
    final replyTo = data['replyTo'] as Map?;
    final reactions = Map<String, dynamic>.from(data['reactions'] as Map? ?? {});
    final time = (data['timestamp'] as Timestamp?)?.toDate();
    final seen = data['seen'] == true;

    final bg = isMe ? AppColors.themePrimary(context) : AppColors.surface(context);
    final fg = isMe ? Colors.white : AppColors.textPrimary(context);
    final fgMuted = isMe ? Colors.white.withValues(alpha: 0.75) : AppColors.textTertiary(context);
    final isImage = (type == 'image' || type == 'gif') && imageUrl != null;

    Widget content;
    if (isImage) {
      content = GestureDetector(
        onTap: () => onImageTap(imageUrl),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: CachedNetworkImage(
            imageUrl: imageUrl,
            width: 220,
            fit: BoxFit.cover,
            placeholder: (_, __) => Container(
              width: 220,
              height: 220,
              color: AppColors.surfaceAlt(context),
              child: const Center(child: CircularProgressIndicator(strokeWidth: 2)),
            ),
            errorWidget: (_, __, ___) => Container(
              width: 220,
              height: 120,
              color: AppColors.surfaceAlt(context),
              child: Icon(Icons.broken_image_outlined, color: AppColors.textTertiary(context)),
            ),
          ),
        ),
      );
    } else if (type == 'voice' && audioUrl != null) {
      content = VoiceMessagePlayer(
        url: audioUrl,
        duration: Duration(milliseconds: (data['durationMs'] as num? ?? 0).toInt()),
        color: fg,
        trackColor: isMe ? Colors.white.withValues(alpha: 0.3) : AppColors.divider(context),
      );
    } else {
      content = Text(text, style: AppType.sans(context, size: 15.5, color: fg, height: 1.35));
    }

    final timeLabel = time == null
        ? ''
        : '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';

    final bubble = Container(
      constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.75),
      padding: isImage
          ? const EdgeInsets.all(4)
          : const EdgeInsets.fromLTRB(14, 9, 14, 7),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.only(
          topLeft: const Radius.circular(18),
          topRight: const Radius.circular(18),
          bottomLeft: Radius.circular(isMe ? 18 : 4),
          bottomRight: Radius.circular(isMe ? 4 : 18),
        ),
        border: isMe ? null : Border.all(color: AppColors.divider(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (replyTo != null)
            Container(
              margin: EdgeInsets.only(bottom: 6, left: isImage ? 6 : 0, right: isImage ? 6 : 0, top: isImage ? 6 : 0),
              padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
              decoration: BoxDecoration(
                color: isMe
                    ? Colors.black.withValues(alpha: 0.12)
                    : AppColors.surfaceAlt(context),
                borderRadius: BorderRadius.circular(8),
                border: Border(left: BorderSide(color: isMe ? Colors.white : AppColors.themePrimary(context), width: 3)),
              ),
              child: Text(
                '${replyTo['text'] ?? ''}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppType.sans(context, size: 12.5, color: fgMuted),
              ),
            ),
          content,
          Padding(
            padding: EdgeInsets.only(top: 3, right: isImage ? 6 : 0, bottom: isImage ? 2 : 0),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(timeLabel, style: AppType.sans(context, size: 10.5, color: fgMuted)),
                if (isMe && pending) ...[
                  const SizedBox(width: 4),
                  Icon(Icons.schedule_rounded, size: 12, color: fgMuted),
                ],
              ],
            ),
          ),
        ],
      ),
    );

    return Align(
      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: Padding(
        padding: EdgeInsets.only(top: 3, bottom: 3, left: isMe ? 48 : 0, right: isMe ? 0 : 48),
        child: Column(
          crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          children: [
            GestureDetector(
              onLongPress: onLongPress,
              onDoubleTap: onDoubleTap,
              child: bubble,
            ),
            if (reactions.isNotEmpty) _reactionRow(context, reactions),
            if (isMe && showStatus && !pending)
              Padding(
                padding: const EdgeInsets.only(top: 2, right: 4),
                child: Text(
                  (showReadReceipt && seen) ? 'Read' : 'Sent',
                  style: AppType.sans(
                    context,
                    size: 11,
                    weight: (showReadReceipt && seen) ? FontWeight.w600 : FontWeight.w400,
                    color: (showReadReceipt && seen)
                        ? AppColors.themePrimary(context)
                        : AppColors.textTertiary(context),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _reactionRow(BuildContext context, Map<String, dynamic> reactions) {
    final counts = <String, int>{};
    for (final e in reactions.values) {
      if (e is String) counts[e] = (counts[e] ?? 0) + 1;
    }
    final mine = reactions[myUid];
    return Transform.translate(
      offset: const Offset(0, -4),
      child: Wrap(
        spacing: 4,
        children: counts.entries.map((entry) {
          final selected = mine == entry.key;
          return GestureDetector(
            onTap: () => onReactionTap(entry.key),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: selected ? AppColors.themePrimaryLight(context) : AppColors.surface(context),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: selected ? AppColors.themePrimary(context) : AppColors.divider(context),
                ),
              ),
              child: Text(
                entry.value > 1 ? '${entry.key} ${entry.value}' : entry.key,
                style: const TextStyle(fontSize: 14),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}
