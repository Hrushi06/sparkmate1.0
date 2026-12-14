import 'dart:async';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';

/// Everything a chat needs from Firestore / Storage.
///
/// Chat ids are "uidA_uidB" (sorted). The chat document itself is created by
/// the server when two people match; the app only updates the preview
/// fields (`lastMessage*`) and its own `typing_<uid>` flag.
///
/// Message document:
///   senderId, type ('text' | 'image' | 'voice' | 'music' | 'call'), text, timestamp, seen,
///   imageUrl?, audioUrl?, durationMs?, replyTo?, reactions? {uid: emoji}
class ChatService {
  ChatService(this.myUid, this.otherUid);

  final String myUid;
  final String otherUid;

  static final _db = FirebaseFirestore.instance;

  static const reactionEmojis = ['❤️', '😂', '😮', '😢', '🔥', '👍'];

  static String chatIdFor(String a, String b) {
    final ids = [a, b]..sort();
    return ids.join('_');
  }

  String get chatId => chatIdFor(myUid, otherUid);

  DocumentReference<Map<String, dynamic>> get chatRef =>
      _db.collection('chats').doc(chatId);

  CollectionReference<Map<String, dynamic>> get _messages =>
      chatRef.collection('messages');

  /// Newest first, so the list can be `reverse: true` and stays pinned to
  /// the bottom without manual scrolling.
  Stream<QuerySnapshot<Map<String, dynamic>>> messages({int limit = 300}) =>
      _messages
          .orderBy('timestamp', descending: true)
          .limit(limit)
          .snapshots(includeMetadataChanges: true);

  Stream<DocumentSnapshot<Map<String, dynamic>>> chatDoc() =>
      chatRef.snapshots();

  // ── Sending ─────────────────────────────────────────────────────────

  Future<void> sendText(String text, {Map<String, dynamic>? replyTo}) =>
      _send({'type': 'text', 'text': text}, preview: text, replyTo: replyTo);

  Future<void> sendImage(File file, {String caption = '', Map<String, dynamic>? replyTo}) async {
    final url = await _upload(file, 'jpg', 'image/jpeg');
    await _send({'type': 'image', 'text': caption, 'imageUrl': url},
        preview: caption.isEmpty ? '📷 Photo' : '📷 $caption', replyTo: replyTo);
  }

  Future<void> sendVoice(File file, Duration duration,
      {Map<String, dynamic>? replyTo}) async {
    final url = await _upload(file, 'm4a', 'audio/mp4');
    await _send({
      'type': 'voice',
      'text': '',
      'audioUrl': url,
      'durationMs': duration.inMilliseconds,
    }, preview: '🎤 Voice message', replyTo: replyTo);
  }

  Future<String> _upload(File file, String ext, String contentType) async {
    final ref = FirebaseStorage.instance
        .ref('chats/$chatId/${myUid}_${DateTime.now().millisecondsSinceEpoch}.$ext');
    await ref.putFile(file, SettableMetadata(contentType: contentType));
    return ref.getDownloadURL();
  }

  Future<void> _send(
    Map<String, dynamic> fields, {
    required String preview,
    Map<String, dynamic>? replyTo,
  }) async {
    final batch = _db.batch();
    batch.set(_messages.doc(), {
      ...fields,
      'senderId': myUid,
      'timestamp': FieldValue.serverTimestamp(),
      'seen': false,
      if (replyTo != null) 'replyTo': replyTo,
    });
    // Keep the chat preview current. merge: the server created the doc.
    batch.set(
      chatRef,
      {
        'lastMessage': preview.length > 120 ? '${preview.substring(0, 120)}…' : preview,
        'lastMessageTime': FieldValue.serverTimestamp(),
        'lastMessageSenderId': myUid,
        'typing_$myUid': false,
      },
      SetOptions(merge: true),
    );
    await batch.commit();
  }

  // ── Reactions ───────────────────────────────────────────────────────

  /// Sets my reaction, or removes it if [emoji] is already my reaction.
  Future<void> toggleReaction(
      String messageId, String emoji, String? currentEmoji) {
    return _messages.doc(messageId).update({
      'reactions.$myUid':
          currentEmoji == emoji ? FieldValue.delete() : emoji,
    });
  }

  Future<void> deleteMessage(String messageId) =>
      _messages.doc(messageId).delete();

  // ── Read receipts ───────────────────────────────────────────────────

  /// Marks the given messages from the other person as seen in one batch.
  Future<void> markSeen(Iterable<DocumentReference> refs) async {
    final list = refs.toList();
    if (list.isEmpty) return;
    final batch = _db.batch();
    for (final ref in list.take(450)) {
      batch.update(ref, {'seen': true});
    }
    await batch.commit();
  }

  // ── Typing ──────────────────────────────────────────────────────────

  bool _typingSent = false;
  Timer? _typingTimer;

  /// Call on every keystroke; writes at most when the state flips, and
  /// clears itself after a few idle seconds.
  void onTextChanged(String text) {
    final typing = text.trim().isNotEmpty;
    _typingTimer?.cancel();
    if (typing) {
      _typingTimer = Timer(const Duration(seconds: 4), () => setTyping(false));
    }
    if (typing != _typingSent) setTyping(typing);
  }

  void setTyping(bool typing) {
    _typingSent = typing;
    chatRef
        .set({'typing_$myUid': typing}, SetOptions(merge: true))
        .catchError((_) {});
  }

  void dispose() {
    _typingTimer?.cancel();
    if (_typingSent) setTyping(false);
  }

  /// Short preview for a message, used for replies and the chat list.
  static String previewOf(Map<String, dynamic> data) {
    switch (data['type']) {
      case 'image':
      case 'gif':
        return '📷 Photo';
      case 'voice':
        return '🎤 Voice message';
      case 'call':
        return (data['text'] as String?) ?? '📞 Voice call';
      case 'music':
        return '🎧 ${data['trackTitle'] ?? 'A song'}';
      default:
        return (data['text'] as String?) ?? '';
    }
  }
}
