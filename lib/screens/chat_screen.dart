import 'package:flutter/material.dart';
import 'package:sparkmate/theme/app_colors.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:sparkmate/services/match_service.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:sparkmate/services/ai_service.dart';
import 'dart:io';
import 'package:image_picker/image_picker.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:sparkmate/screens/report_screen.dart';
import 'package:giphy_get/giphy_get.dart';

class ChatScreen extends StatefulWidget {
  final String otherUserId;
  final String otherUserName;
  final String? otherUserPhoto;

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
  final controller = TextEditingController();
  final currentUser = FirebaseAuth.instance.currentUser!;
  final ScrollController _scrollController = ScrollController();
  bool isTyping = false;
  bool _isGeneratingIcebreaker = false;
  bool _isGeneratingMeetup = false;
  bool _isUploadingImage = false;
  bool _isPremium = false;
  Map<String, dynamic>? _replyingTo; // { 'id': msgId, 'text': text, 'sender': uid }

  String get chatId {
    final ids = [currentUser.uid, widget.otherUserId]..sort();
    return ids.join("_");
  }

  @override
  void initState() {
    super.initState();
    markMessagesAsSeen();
    controller.addListener(_onTyping);
    
    FirebaseFirestore.instance.collection("users").doc(currentUser.uid).get().then((doc) {
      if (mounted) setState(() => _isPremium = doc.data()?['isPremium'] == true);
    });
    
    // Fix 9: Scroll to bottom after frame
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scrollToBottom();
    });
  }
  
  void _scrollToBottom() {
    if (_scrollController.hasClients) {
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    }
  }

  @override
  void dispose() {
    controller.removeListener(_onTyping);
    controller.dispose();
    _scrollController.dispose();
    _stopTyping();
    super.dispose();
  }

  void _onTyping() {
    FirebaseFirestore.instance.collection("chats").doc(chatId).update({
      "typing_${currentUser.uid}": controller.text.isNotEmpty,
    });
  }

  void _stopTyping() {
    FirebaseFirestore.instance
        .collection("chats")
        .doc(chatId)
        .set({
      "typing_${currentUser.uid}": false,
    }, SetOptions(merge: true));
  }

  Future<void> _pickAndSendImage() async {
    final picker = ImagePicker();
    final pickedFile = await picker.pickImage(source: ImageSource.gallery, imageQuality: 70);
    
    if (pickedFile != null) {
      setState(() => _isUploadingImage = true);
      try {
        final file = File(pickedFile.path);
        final storageRef = FirebaseStorage.instance
            .ref()
            .child('chats')
            .child(chatId)
            .child('${DateTime.now().millisecondsSinceEpoch}.jpg');

        await storageRef.putFile(
            file, SettableMetadata(contentType: 'image/jpeg'));
        final downloadUrl = await storageRef.getDownloadURL();
        
        await FirebaseFirestore.instance
            .collection("chats")
            .doc(chatId)
            .collection("messages")
            .add({
          "senderId": currentUser.uid,
          "text": "", 
          "imageUrl": downloadUrl,
          "type": "image",
          "timestamp": FieldValue.serverTimestamp(),
          "seen": false,
        });

        await FirebaseFirestore.instance
            .collection("chats")
            .doc(chatId)
            .update({
          "lastMessage": "📷 Image",
          "lastMessageTime": FieldValue.serverTimestamp(),
          "typing_${currentUser.uid}": false,
        });
      } catch (e) {
        debugPrint("Image upload error: $e");
      }
      if (mounted) setState(() => _isUploadingImage = false);
    }
  }

  Future<void> _pickAndSendGif() async {
    GiphyGif? gif = await GiphyGet.getGif(
      context: context,
      apiKey: "pLURtNl5B4lNWnQssR2kK3D1x9uA5sA7", // Placeholder or public key
      lang: GiphyLanguage.english,
      randomID: currentUser.uid, 
      tabColor: AppColors.themePrimary(context),
    );

    if (gif != null && gif.images?.original?.url != null) {
      final gifUrl = gif.images!.original!.url;
      await FirebaseFirestore.instance
          .collection("chats")
          .doc(chatId)
          .collection("messages")
          .add({
        "senderId": currentUser.uid,
        "text": "",
        "imageUrl": gifUrl,
        "type": "gif",
        "timestamp": FieldValue.serverTimestamp(),
        "seen": false,
      });

      await FirebaseFirestore.instance
          .collection("chats")
          .doc(chatId)
          .update({
        "lastMessage": "🎬 GIF",
        "lastMessageTime": FieldValue.serverTimestamp(),
        "typing_${currentUser.uid}": false,
      });
      _scrollToBottom();
    }
  }

  Future<void> markMessagesAsSeen() async {
    final messages = await FirebaseFirestore.instance
        .collection("chats")
        .doc(chatId)
        .collection("messages")
        .where("senderId", isEqualTo: widget.otherUserId)
        .where("seen", isEqualTo: false)
        .get();

    for (var doc in messages.docs) {
      doc.reference.update({"seen": true});
    }
  }

  void sendMessage() async {
    if (controller.text.trim().isEmpty) return;

    final text = controller.text.trim();
    controller.clear();
      // Fix 16: Dismiss keyboard on send
      FocusScope.of(context).unfocus();
    _stopTyping();

    await FirebaseFirestore.instance
        .collection("chats")
        .doc(chatId)
        .collection("messages")
        .add({
      "senderId": currentUser.uid,
      "text": text,
      "timestamp": FieldValue.serverTimestamp(),
      "seen": false,
      if (_replyingTo != null) "replyTo": _replyingTo,
    });
    
    setState(() {
      _replyingTo = null;
    });

    // Scroll to bottom
    Future.delayed(const Duration(milliseconds: 100), () {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });

    // The push notification is sent by the onNewMessage Cloud Function.
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background(context),
      appBar: AppBar(
        backgroundColor: AppColors.surface(context),
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: AppColors.textPrimary(context)),
          onPressed: () => Navigator.pop(context),
        ),
        title: Row(
          children: [
            CircleAvatar(
              radius: 20,
              backgroundColor: AppColors.themePrimaryLight(context),
              backgroundImage: widget.otherUserPhoto != null
                  ? NetworkImage(widget.otherUserPhoto!)
                  : null,
              child: widget.otherUserPhoto == null
                  ? Text(
                      widget.otherUserName[0].toUpperCase(),
                      style: TextStyle(
                          color: AppColors.themePrimary(context),
                          fontWeight: FontWeight.bold),
                    )
                  : null,
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      widget.otherUserName,
                      style: TextStyle(
                        color: AppColors.textPrimary(context),
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(width: 4),
                    FutureBuilder<DocumentSnapshot>(
                      future: FirebaseFirestore.instance.collection("users").doc(widget.otherUserId).get(),
                      builder: (context, snapshot) {
                        if (snapshot.hasData && snapshot.data?.data() != null) {
                          final data = snapshot.data!.data() as Map<String, dynamic>;
                          if (data['verificationStatus'] == 'verified') {
                            return const Icon(Icons.verified, color: AppColors.verified, size: 16);
                          }
                        }
                        return const SizedBox();
                      },
                    ),
                  ],
                ),
                // Typing indicator
                StreamBuilder<DocumentSnapshot>(
                  stream: FirebaseFirestore.instance
                      .collection("chats")
                      .doc(chatId)
                      .snapshots(),
                  builder: (context, snap) {
                    if (!snap.hasData) return const SizedBox();
                    final data = snap.data?.data()
                        as Map<String, dynamic>?;
                    final isOtherTyping = data?[
                            "typing_${widget.otherUserId}"] ==
                        true;
                    return isOtherTyping
                        ? Text(
                            "typing...",
                            style: TextStyle(
                                color: AppColors.themePrimary(context),
                                fontSize: 12),
                          )
                        : const Text(
                            "online",
                            style: TextStyle(
                                color: AppColors.success, fontSize: 12),
                          );
                  },
                ),
              ],
            ),
          ],
        ),
        actions: [
          PopupMenuButton<String>(
            icon: Icon(Icons.more_vert, color: AppColors.textPrimary(context)),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            onSelected: (value) async {
              if (value == 'unmatch') _confirmUnmatch();
              if (value == 'block') _confirmBlock();
              if (value == 'report') {
                final result = await Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => ReportScreen(
                      reportedUserId: widget.otherUserId,
                      reportedUserName: widget.otherUserName,
                    ),
                  ),
                );
                if (result == "blocked" && mounted) {
                  Navigator.pop(context);
                }
              }
            },
            itemBuilder: (_) => [
              const PopupMenuItem(
                value: 'unmatch',
                child: Row(
                  children: [
                    Icon(Icons.heart_broken, color: AppColors.warning, size: 20),
                    SizedBox(width: 10),
                    Text('Unmatch'),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: 'block',
                child: Row(
                  children: [
                    Icon(Icons.block, color: AppColors.error, size: 20),
                    SizedBox(width: 10),
                    Text('Block User', style: TextStyle(color: AppColors.error)),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: 'report',
                child: Row(
                  children: [
                    Icon(Icons.flag_outlined, color: AppColors.error, size: 20),
                    SizedBox(width: 10),
                    Text('Report User', style: TextStyle(color: AppColors.error)),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: StreamBuilder<QuerySnapshot>(
              stream: FirebaseFirestore.instance
                  .collection("chats")
                  .doc(chatId)
                  .collection("messages")
                  .orderBy("timestamp")
                  .snapshots(),
              builder: (context, snapshot) {
                if (!snapshot.hasData) {
                  return Center(
                      child: CircularProgressIndicator(
                          color: AppColors.themePrimary(context)));
                }

                final messages = snapshot.data!.docs;

                // Auto mark seen
                markMessagesAsSeen();

                return _buildMessageList(messages);
              },
            ),
          ),
          _buildInputBar(),
        ],
      ),
    );
  }


  Widget _buildMessageList(List<QueryDocumentSnapshot> messages) {
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());
    return ListView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.all(16),
      itemCount: messages.length,
      itemBuilder: (context, index) {
        final msg = messages[index];
        final msgData = msg.data() as Map<String, dynamic>;
        final isLast = index == messages.length - 1;
        
        return _buildMessage(msgData, msg.id, isLast);
      },
    );
  }

  Widget _buildMessage(Map<String, dynamic> data, String msgId, bool isLast) {
    final isMe = data["senderId"] == currentUser.uid;
    final text = data["text"] ?? "";
    final imageUrl = data["imageUrl"] as String?;
    final msgType = data["type"] ?? "text";
    final seen = data["seen"] ?? false;
    final replyTo = data["replyTo"] as Map<String, dynamic>?;
    
    final reactions = data["reactions"] as Map<String, dynamic>? ?? {};
    final hasHeart = reactions.containsValue('❤️');

    return Align(
      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: Column(
        crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          GestureDetector(
            onLongPress: () => _showMessageOptions(msgId, data, isMe),
            onDoubleTap: () async {
              // Add or remove reaction
              final myId = currentUser.uid;
              final currentReaction = reactions[myId];
              
              if (currentReaction == '❤️') {
                reactions.remove(myId);
              } else {
                reactions[myId] = '❤️';
              }
              
              await FirebaseFirestore.instance
                  .collection("chats")
                  .doc(chatId)
                  .collection("messages")
                  .doc(msgId)
                  .update({"reactions": reactions});
            },
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  margin: EdgeInsets.only(
                      top: 4, 
                      bottom: hasHeart ? 16 : 4, 
                      left: isMe ? 40 : 4, 
                      right: isMe ? 4 : 40),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  constraints: BoxConstraints(
                    maxWidth: MediaQuery.of(context).size.width * 0.72,
                  ),
                  decoration: BoxDecoration(
                    color: isMe ? AppColors.themePrimary(context) : AppColors.surface(context),
                    borderRadius: BorderRadius.only(
                      topLeft: const Radius.circular(18),
                      topRight: const Radius.circular(18),
                      bottomLeft: Radius.circular(isMe ? 18 : 4),
                      bottomRight: Radius.circular(isMe ? 4 : 18),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.06),
                        blurRadius: 4,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                    children: [
                      if (replyTo != null)
                        Container(
                          margin: const EdgeInsets.only(bottom: 6),
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                          decoration: BoxDecoration(
                            color: Colors.black.withOpacity(0.1),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            "Replying to: ${replyTo['text']}",
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: isMe ? Colors.white.withOpacity(0.9) : Colors.black87,
                              fontStyle: FontStyle.italic,
                            ),
                          ),
                        ),
                      (msgType == 'image' || msgType == 'gif') && imageUrl != null
                          ? ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: CachedNetworkImage(
                                imageUrl: imageUrl,
                                width: 200,
                                fit: BoxFit.cover,
                                placeholder: (context, url) => Container(
                                  width: 200,
                                  height: 200,
                                  color: AppColors.surfaceAlt(context),
                                  child: const Center(child: CircularProgressIndicator()),
                                ),
                              ),
                            )
                          : Text(
                              text,
                              style: TextStyle(
                                color: isMe ? AppColors.lightSurface : AppColors.textPrimary(context),
                                fontSize: 15,
                              ),
                            ),
                    ],
                  ),
                ),
                if (hasHeart)
                  Positioned(
                    bottom: 0,
                    right: isMe ? null : -10,
                    left: isMe ? -10 : null,
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: AppColors.surface(context),
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.1),
                            blurRadius: 2,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: const Text('❤️', style: TextStyle(fontSize: 16)),
                    ),
                  ),
              ],
            ),
          ),
          // Seen indicator (only on the last message if it's from me)
          if (isMe && isLast)
            Padding(
              padding: const EdgeInsets.only(right: 8, bottom: 4),
              child: Text(
                (_isPremium && seen) ? "✓✓ Read" : "✓ Sent",
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: (_isPremium && seen) ? FontWeight.bold : FontWeight.normal,
                  color: (_isPremium && seen) ? Colors.blue : AppColors.textTertiary(context),
                ),
              ),
            ),
        ],
      ),
    );
  }

  void _showMessageOptions(String msgId, Map<String, dynamic> data, bool isMe) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.reply),
              title: const Text('Reply'),
              onTap: () {
                Navigator.pop(context);
                setState(() {
                  _replyingTo = {
                    'id': msgId,
                    'text': data['type'] == 'text' ? data['text'] : (data['type'] == 'gif' ? 'GIF' : 'Image'),
                    'sender': data['senderId'],
                  };
                });
                FocusScope.of(context).requestFocus();
              },
            ),
            if (isMe)
              ListTile(
                leading: const Icon(Icons.delete, color: AppColors.error),
                title: const Text('Delete', style: TextStyle(color: AppColors.error)),
                onTap: () async {
                  Navigator.pop(context);
                  await FirebaseFirestore.instance
                      .collection("chats")
                      .doc(chatId)
                      .collection("messages")
                      .doc(msgId)
                      .delete();
                },
              ),
          ],
        ),
      ),
    );
  }

  // ── Unmatch confirmation ──────────────────────────────────────
  void _confirmUnmatch() {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Unmatch?'),
        content: Text(
          'This will remove your match with ${widget.otherUserName} and delete your conversation. This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.warning),
            onPressed: () async {
              Navigator.pop(context); // close dialog
              await MatchService().unmatchUser(
                  currentUser.uid, widget.otherUserId);
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Unmatched successfully'),
                    backgroundColor: AppColors.warning,
                  ),
                );
                Navigator.pop(context); // go back from chat
              }
            },
            child: const Text('Unmatch',
                style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  // ── Block confirmation ───────────────────────────────────────
  void _confirmBlock() {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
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
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () async {
              Navigator.pop(context); // close dialog
              await MatchService().blockUser(
                  currentUser.uid, widget.otherUserId);
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('${widget.otherUserName} has been blocked'),
                    backgroundColor: AppColors.error,
                  ),
                );
                Navigator.pop(context); // go back from chat
              }
            },
            child: const Text('Block',
                style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  Widget _buildInputBar() {
    return Column(
      children: [
        if (_replyingTo != null)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            color: AppColors.surfaceAlt(context),
            child: Row(
              children: [
                const Icon(Icons.reply, size: 16, color: Colors.grey),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    "Replying to: ${_replyingTo!['text']}",
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13, color: Colors.grey),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close, size: 16, color: Colors.grey),
                  onPressed: () => setState(() => _replyingTo = null),
                ),
              ],
            ),
          ),
        Container(
          padding: const EdgeInsets.symmetric(
          horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.surface(context),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.06),
            blurRadius: 8,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: Row(
        children: [
          IconButton(
            icon: _isGeneratingIcebreaker 
                ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2))
                : const Text("🪄", style: TextStyle(fontSize: 24)),
            tooltip: "Generate AI Icebreaker",
            onPressed: _isGeneratingIcebreaker ? null : () async {
              setState(() => _isGeneratingIcebreaker = true);
              final text = await AIService.generateIcebreaker(widget.otherUserId);
              if (text != null && mounted) {
                controller.text = text;
              } else if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text("Failed to generate icebreaker.")),
                );
              }
              if (mounted) setState(() => _isGeneratingIcebreaker = false);
            },
          ),
          IconButton(
            icon: _isGeneratingMeetup 
                ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2))
                : const Text("📍", style: TextStyle(fontSize: 22)),
            tooltip: "Suggest Meetup",
            onPressed: _isGeneratingMeetup ? null : () async {
              setState(() => _isGeneratingMeetup = true);
              final text = await AIService.generateMeetupSuggestion(widget.otherUserId);
              if (text != null && mounted) {
                controller.text = text;
              } else if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text("Failed to suggest meetup.")),
                );
              }
              if (mounted) setState(() => _isGeneratingMeetup = false);
            },
          ),
          IconButton(
            icon: _isUploadingImage
                ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2))
                : Icon(Icons.image_outlined, color: AppColors.textSecondary(context)),
            tooltip: "Send Image",
            onPressed: _isUploadingImage ? null : _pickAndSendImage,
          ),
          IconButton(
            icon: Icon(Icons.gif_box_outlined, color: AppColors.textSecondary(context)),
            tooltip: "Send GIF",
            onPressed: _pickAndSendGif,
          ),
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: AppColors.inputFill(context),
                borderRadius: BorderRadius.circular(24),
              ),
              child: TextField(
                controller: controller,
                decoration: const InputDecoration(
                  hintText: "Type a message...",
                  border: InputBorder.none,
                  contentPadding: EdgeInsets.symmetric(
                      horizontal: 16, vertical: 10),
                ),
                maxLines: null,
              ),
            ),
          ),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: sendMessage,
            child: Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: AppColors.themePrimary(context),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.send,
                  color: AppColors.darkBackground, size: 20),
            ),
          ),
        ],
      ),
    ),
      ],
    );
  }
}