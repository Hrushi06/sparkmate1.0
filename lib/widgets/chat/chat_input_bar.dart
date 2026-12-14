import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:sparkmate/theme/app_colors.dart';
import 'package:sparkmate/theme/app_type.dart';
import 'package:sparkmate/widgets/chat/emoji_panel.dart';

/// WhatsApp-style composer: a wide rounded field (grows to 5 lines, then
/// scrolls) with an emoji button, gallery and camera buttons inside it
/// (the emoji button swaps the keyboard for an [EmojiPanel]), and a round button
/// that is a hold-to-record mic while empty and a send button once there is
/// text. Slide left while holding to cancel a recording.
class ChatInputBar extends StatefulWidget {
  const ChatInputBar({
    super.key,
    required this.controller,
    required this.onSendText,
    required this.onPickImage,
    required this.onSendVoice,
    this.onChanged,
    this.focusNode,
    this.busy = false,
  });

  final TextEditingController controller;
  final FocusNode? focusNode;
  final void Function(String text) onSendText;
  final void Function(ImageSource source) onPickImage;
  final void Function(File file, Duration duration) onSendVoice;
  final ValueChanged<String>? onChanged;

  /// Shows a small spinner on the attach button while an upload runs.
  final bool busy;

  @override
  State<ChatInputBar> createState() => _ChatInputBarState();
}

class _ChatInputBarState extends State<ChatInputBar> {
  static const _cancelDistance = 110.0;
  static const _minVoice = Duration(milliseconds: 800);
  static const _maxVoice = Duration(minutes: 5);

  final _recorder = AudioRecorder();
  bool _hasText = false;
  bool _recording = false;
  bool _pressing = false;
  bool _willCancel = false;
  DateTime? _recordStart;
  Duration _elapsed = Duration.zero;
  Timer? _ticker;
  bool _emojiOpen = false;
  FocusNode? _ownFocus;
  FocusNode get _focus => widget.focusNode ?? (_ownFocus ??= FocusNode());

  @override
  void initState() {
    super.initState();
    _hasText = widget.controller.text.trim().isNotEmpty;
    widget.controller.addListener(_onText);
    _focus.addListener(_onFocus);
  }

  /// Keyboard opened (tapped the field): the emoji panel makes way.
  void _onFocus() {
    if (_focus.hasFocus && _emojiOpen) setState(() => _emojiOpen = false);
  }

  void _toggleEmoji() {
    if (_emojiOpen) {
      setState(() => _emojiOpen = false);
      _focus.requestFocus();
    } else {
      _focus.unfocus();
      setState(() => _emojiOpen = true);
    }
  }

  /// Puts [emoji] where the cursor is (or at the end).
  void _insertEmoji(String emoji) {
    final c = widget.controller;
    final text = c.text;
    final sel = c.selection;
    final start = sel.isValid ? sel.start : text.length;
    final end = sel.isValid ? sel.end : text.length;
    final next = text.replaceRange(start, end, emoji);
    c.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: start + emoji.length),
    );
    widget.onChanged?.call(next);
  }

  /// Deletes one character (a whole emoji counts as one) before the cursor.
  void _backspace() {
    final c = widget.controller;
    final text = c.text;
    if (text.isEmpty) return;
    final sel = c.selection;
    final cursor = sel.isValid ? sel.start : text.length;
    if (sel.isValid && !sel.isCollapsed) {
      final next = text.replaceRange(sel.start, sel.end, '');
      c.value = TextEditingValue(text: next, selection: TextSelection.collapsed(offset: sel.start));
      widget.onChanged?.call(next);
      return;
    }
    if (cursor == 0) return;
    final before = text.substring(0, cursor).characters;
    final kept = before.skipLast(1).toString();
    final next = kept + text.substring(cursor);
    c.value = TextEditingValue(text: next, selection: TextSelection.collapsed(offset: kept.length));
    widget.onChanged?.call(next);
  }

  void _onText() {
    final has = widget.controller.text.trim().isNotEmpty;
    if (has != _hasText) setState(() => _hasText = has);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onText);
    _focus.removeListener(_onFocus);
    _ownFocus?.dispose();
    _ticker?.cancel();
    _recorder.dispose();
    super.dispose();
  }

  void _send() {
    final text = widget.controller.text.trim();
    if (text.isEmpty) return;
    widget.onSendText(text);
  }

  // ── Voice recording ────────────────────────────────────────────────

  Future<void> _startRecording() async {
    // On first use the permission dialog interrupts the press; the user
    // just holds again afterwards.
    if (!await _recorder.hasPermission()) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Allow microphone access to send voice messages.'),
        ));
      }
      return;
    }
    final dir = await getTemporaryDirectory();
    final path =
        '${dir.path}/voice_${DateTime.now().millisecondsSinceEpoch}.m4a';
    await _recorder.start(
      const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 64000, numChannels: 1),
      path: path,
    );
    if (!_pressing) {
      // Finger lifted before the recorder was ready.
      final p = await _recorder.stop();
      if (p != null) File(p).delete().ignore();
      return;
    }
    HapticFeedback.mediumImpact();
    _recordStart = DateTime.now();
    _ticker = Timer.periodic(const Duration(milliseconds: 200), (_) {
      final e = DateTime.now().difference(_recordStart!);
      if (e >= _maxVoice) {
        _stopRecording(send: true);
      } else if (mounted) {
        setState(() => _elapsed = e);
      }
    });
    if (mounted) {
      setState(() {
        _recording = true;
        _willCancel = false;
        _elapsed = Duration.zero;
      });
    }
  }

  Future<void> _stopRecording({required bool send}) async {
    if (!_recording) return;
    _ticker?.cancel();
    final duration = DateTime.now().difference(_recordStart!);
    setState(() => _recording = false);
    final path = await _recorder.stop();
    if (path == null) return;
    final file = File(path);
    if (!send || duration < _minVoice) {
      if (send && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Hold the mic to record, release to send.'),
          duration: Duration(seconds: 2),
        ));
      }
      if (await file.exists()) await file.delete();
      return;
    }
    HapticFeedback.lightImpact();
    widget.onSendVoice(file, duration);
  }

  static String _fmt(Duration d) =>
      '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

  // ── UI ─────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final accent = AppColors.themePrimary(context);
    final muted = AppColors.textSecondary(context);

    return PopScope(
      // Back closes the emoji panel first, like a keyboard.
      canPop: !_emojiOpen,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _emojiOpen) setState(() => _emojiOpen = false);
      },
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.surface(context),
          border: Border(top: BorderSide(color: AppColors.divider(context))),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.all(8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 48),
                        decoration: BoxDecoration(
                          color: AppColors.background(context),
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(color: AppColors.divider(context)),
                        ),
                        child: _recording ? _recordingRow(accent, muted) : _fieldRow(muted),
                      ),
                    ),
                    const SizedBox(width: 6),
                    _actionButton(accent),
                  ],
                ),
              ),
              AnimatedSize(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOut,
                child: _emojiOpen && !_recording
                    ? EmojiPanel(onEmoji: _insertEmoji, onBackspace: _backspace)
                    : const SizedBox(width: double.infinity),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _fieldRow(Color muted) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        IconButton(
          tooltip: _emojiOpen ? 'Keyboard' : 'Emoji',
          icon: Icon(
            _emojiOpen ? Icons.keyboard_alt_outlined : Icons.emoji_emotions_outlined,
            color: _emojiOpen ? AppColors.textPrimary(context) : muted,
          ),
          onPressed: _toggleEmoji,
        ),
        Expanded(
          child: TextField(
            controller: widget.controller,
            focusNode: _focus,
            onChanged: widget.onChanged,
            minLines: 1,
            maxLines: 5,
            keyboardType: TextInputType.multiline,
            textCapitalization: TextCapitalization.sentences,
            style: AppType.sans(context, size: 16),
            decoration: InputDecoration(
              hintText: 'Message',
              hintStyle: AppType.sans(context, size: 16, color: AppColors.textTertiary(context)),
              fillColor: Colors.transparent,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              filled: false,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(vertical: 13),
            ),
          ),
        ),
        widget.busy
            ? Padding(
                padding: const EdgeInsets.all(14),
                child: SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: AppColors.textSecondary(context))),
              )
            : IconButton(
                tooltip: 'Send a photo',
                icon: Transform.rotate(
                  angle: -0.6,
                  child: Icon(Icons.attach_file_rounded, color: muted),
                ),
                onPressed: () => widget.onPickImage(ImageSource.gallery),
              ),
        if (!_hasText)
          IconButton(
            tooltip: 'Take a photo',
            icon: Icon(Icons.camera_alt_outlined, color: muted),
            onPressed: widget.busy ? null : () => widget.onPickImage(ImageSource.camera),
          ),
        const SizedBox(width: 4),
      ],
    );
  }

  Widget _recordingRow(Color accent, Color muted) {
    return SizedBox(
      height: 48,
      child: Row(
        children: [
          const SizedBox(width: 16),
          Icon(Icons.mic_rounded, color: _willCancel ? muted : AppColors.error, size: 22),
          const SizedBox(width: 8),
          Text(_fmt(_elapsed),
              style: AppType.sans(context, size: 16, weight: FontWeight.w500)),
          const Spacer(),
          Icon(_willCancel ? Icons.delete_outline_rounded : Icons.chevron_left_rounded,
              color: _willCancel ? AppColors.error : muted, size: 20),
          Text(
            _willCancel ? 'Release to cancel' : 'Slide to cancel',
            style: AppType.sans(context, size: 14, color: _willCancel ? AppColors.error : muted),
          ),
          const SizedBox(width: 16),
        ],
      ),
    );
  }

  Widget _actionButton(Color accent) {
    final circle = AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      width: _recording ? 56 : 48,
      height: _recording ? 56 : 48,
      decoration: BoxDecoration(color: accent, shape: BoxShape.circle),
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 150),
        transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
        child: Icon(
          _hasText ? Icons.send_rounded : Icons.mic_rounded,
          key: ValueKey(_hasText),
          // Readable on the accent in both themes (white on black,
          // black on light grey).
          color: AppColors.onThemePrimary(context),
          size: 24,
        ),
      ),
    );

    if (_hasText) {
      return Semantics(
        button: true,
        label: 'Send',
        child: GestureDetector(onTap: _send, child: circle),
      );
    }
    return Semantics(
      button: true,
      label: 'Hold to record a voice message',
      child: GestureDetector(
        onTap: () => ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Hold the mic to record, release to send.'),
          duration: Duration(seconds: 2),
        )),
        onLongPressStart: (_) {
          _pressing = true;
          _startRecording();
        },
        onLongPressMoveUpdate: (d) {
          if (!_recording) return;
          final cancel = d.offsetFromOrigin.dx < -_cancelDistance;
          if (cancel != _willCancel) setState(() => _willCancel = cancel);
        },
        onLongPressEnd: (_) {
          _pressing = false;
          _stopRecording(send: !_willCancel);
        },
        onLongPressCancel: () {
          _pressing = false;
          _stopRecording(send: false);
        },
        child: circle,
      ),
    );
  }
}
