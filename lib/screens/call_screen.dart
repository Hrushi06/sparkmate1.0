import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sparkmate/services/call_service.dart';
import 'package:sparkmate/services/incoming_call_service.dart';
import 'package:sparkmate/services/sound_service.dart';
import 'package:sparkmate/theme/app_colors.dart';
import 'package:sparkmate/theme/app_type.dart';

/// Full-screen voice call. Use [CallScreen.outgoing] from the chat header
/// and [CallScreen.incoming] when a ringing call arrives.
class CallScreen extends StatefulWidget {
  const CallScreen.outgoing({
    super.key,
    required this.otherUserId,
    required this.otherName,
    this.otherPhoto,
  })  : incomingCallId = null,
        autoAccept = false;

  const CallScreen.incoming({
    super.key,
    required String callId,
    required this.otherUserId,
    required this.otherName,
    this.otherPhoto,
    this.autoAccept = false,
  }) : incomingCallId = callId;

  final String otherUserId;
  final String otherName;
  final String? otherPhoto;
  final String? incomingCallId;

  /// Answer straight away (accepted from the native incoming-call screen).
  final bool autoAccept;

  /// Calls currently on screen, so an incoming call isn't shown twice.
  static final Set<String> activeCallIds = {};
  static bool inCall = false;

  @override
  State<CallScreen> createState() => _CallScreenState();
}

class _CallScreenState extends State<CallScreen> with WidgetsBindingObserver {
  late final CallService _call;
  bool get _incoming => widget.incomingCallId != null;
  bool _closing = false;
  Timer? _buzz;

  @override
  void initState() {
    super.initState();
    CallScreen.inCall = true;
    final uid = FirebaseAuth.instance.currentUser!.uid;
    _call = CallService(myUid: uid)..addListener(_onChange);
    WidgetsBinding.instance.addObserver(this);
    if (_incoming) {
      final id = widget.incomingCallId!;
      CallScreen.activeCallIds.add(id);
      _call.watchIncoming(id);
      IncomingCallService.acceptRequest.addListener(_onAcceptRequest);
      IncomingCallService.declineRequest.addListener(_onDeclineRequest);
      if (widget.autoAccept) {
        _accept();
      } else {
        _updateSound();
      }
    } else {
      _startOutgoing(uid);
    }
  }

  // ── Ringing sounds ──────────────────────────────────────────────────

  /// Caller hears a ringback tone while it rings; the callee hears the
  /// ringtone and feels a buzz (only while the app is on screen: in the
  /// background the native call screen rings instead).
  void _updateSound() {
    final phase = _call.phase;
    final foreground =
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed ||
            WidgetsBinding.instance.lifecycleState == null;
    if (!_incoming && (phase == CallPhase.calling || phase == CallPhase.idle)) {
      SoundService.startRingback();
    } else if (_incoming && phase == CallPhase.ringing && foreground) {
      SoundService.startRingtone();
      _buzz ??= Timer.periodic(const Duration(milliseconds: 1200), (_) {
        HapticFeedback.heavyImpact();
      });
    } else {
      _stopSound();
    }
  }

  void _stopSound() {
    _buzz?.cancel();
    _buzz = null;
    SoundService.stopLoop();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_incoming && _call.phase == CallPhase.ringing) {
      if (state == AppLifecycleState.resumed) {
        _updateSound();
      } else {
        _stopSound();
      }
    }
  }

  void _onAcceptRequest() {
    if (IncomingCallService.acceptRequest.value != widget.incomingCallId) return;
    IncomingCallService.acceptRequest.value = null;
    _accept();
  }

  void _onDeclineRequest() {
    if (IncomingCallService.declineRequest.value != widget.incomingCallId) return;
    IncomingCallService.declineRequest.value = null;
    _decline();
  }

  Future<void> _accept() async {
    _stopSound();
    IncomingCallService.dismiss(widget.incomingCallId!);
    await _call.accept();
  }

  Future<void> _decline() async {
    _stopSound();
    IncomingCallService.dismiss(widget.incomingCallId!);
    await _call.decline();
  }

  Future<void> _startOutgoing(String uid) async {
    _updateSound();
    final me = await FirebaseFirestore.instance.collection('users').doc(uid).get();
    final data = me.data() ?? {};
    await _call.startCall(
      calleeId: widget.otherUserId,
      myName: (data['name'] as String?) ?? 'Someone',
      myPhoto: data['photoUrl'] as String?,
    );
  }

  void _onChange() {
    if (!mounted) return;
    _updateSound();
    setState(() {});
    if (_call.phase == CallPhase.ended && !_closing) {
      _closing = true;
      final wait = _call.endReason == 'failed' ? 2600 : 1400;
      Timer(Duration(milliseconds: wait), () {
        if (mounted) Navigator.of(context).maybePop();
      });
    }
  }

  @override
  void dispose() {
    CallScreen.inCall = false;
    WidgetsBinding.instance.removeObserver(this);
    _stopSound();
    if (_incoming) {
      CallScreen.activeCallIds.remove(widget.incomingCallId);
      IncomingCallService.acceptRequest.removeListener(_onAcceptRequest);
      IncomingCallService.declineRequest.removeListener(_onDeclineRequest);
      IncomingCallService.dismiss(widget.incomingCallId!);
    }
    _call.removeListener(_onChange);
    _call.dispose();
    super.dispose();
  }

  String get _status {
    switch (_call.phase) {
      case CallPhase.idle:
      case CallPhase.calling:
        return 'Calling…';
      case CallPhase.ringing:
        return 'Incoming voice call';
      case CallPhase.connecting:
        return 'Connecting…';
      case CallPhase.connected:
        final e = _call.elapsed;
        final m = e.inMinutes.toString().padLeft(2, '0');
        final s = (e.inSeconds % 60).toString().padLeft(2, '0');
        return '$m:$s';
      case CallPhase.ended:
        switch (_call.endReason) {
          case 'declined':
            return _incoming ? 'Call declined' : '${widget.otherName} is busy';
          case 'missed':
            return _incoming ? 'Missed call' : 'No answer';
          case 'failed':
            switch (_call.failure) {
              case 'mic':
                return 'Allow microphone access to call';
              case 'permission':
                return 'You can only call your matches';
              default:
                return "Couldn't connect · check your internet";
            }
          default:
            return 'Call ended';
        }
    }
  }

  @override
  Widget build(BuildContext context) {
    const cream = AppColors.darkTextPrimary;
    final ringing = _call.phase == CallPhase.ringing;

    return PopScope(
      canPop: _call.phase == CallPhase.ended,
      child: Scaffold(
        body: Container(
          decoration: const BoxDecoration(gradient: AppColors.premiumDarkGradient),
          child: SafeArea(
            child: Column(
              children: [
                const SizedBox(height: 56),
                Text('VOICE CALL', style: AppType.eyebrow(context, color: AppColors.darkTextTertiary)),
                const SizedBox(height: 28),
                _avatar(),
                const SizedBox(height: 24),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Text(
                    widget.otherName,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.serif(context, size: 38, color: cream),
                  ),
                ),
                const SizedBox(height: 8),
                Text(_status,
                    style: AppType.sans(context, size: 16, color: AppColors.darkTextSecondary)),
                const Spacer(),
                if (ringing) _incomingControls() else _inCallControls(),
                const SizedBox(height: 48),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _avatar() {
    final photo = widget.otherPhoto;
    return Container(
      width: 148,
      height: 148,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: AppColors.darkPrimary.withValues(alpha: 0.6), width: 2),
      ),
      child: CircleAvatar(
        backgroundColor: AppColors.darkSurfaceAlt,
        backgroundImage:
            (photo != null && photo.isNotEmpty) ? CachedNetworkImageProvider(photo) : null,
        child: (photo == null || photo.isEmpty)
            ? Text(
                widget.otherName.isNotEmpty ? widget.otherName[0].toUpperCase() : '?',
                style: AppType.serif(context, size: 52, color: AppColors.darkTextPrimary),
              )
            : null,
      ),
    );
  }

  Widget _incomingControls() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        _roundButton(
          icon: Icons.call_end_rounded,
          label: 'Decline',
          color: AppColors.error,
          onTap: _decline,
        ),
        _roundButton(
          icon: Icons.call_rounded,
          label: 'Accept',
          color: AppColors.success,
          onTap: _accept,
        ),
      ],
    );
  }

  Widget _inCallControls() {
    final ended = _call.phase == CallPhase.ended;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        _roundButton(
          icon: _call.muted ? Icons.mic_off_rounded : Icons.mic_rounded,
          label: _call.muted ? 'Unmute' : 'Mute',
          color: _call.muted ? AppColors.darkTextPrimary : AppColors.darkSurfaceAlt,
          iconColor: _call.muted ? AppColors.ink : AppColors.darkTextPrimary,
          onTap: ended ? null : _call.toggleMute,
        ),
        _roundButton(
          icon: Icons.call_end_rounded,
          label: 'End',
          color: AppColors.error,
          onTap: ended ? null : _call.hangUp,
        ),
        _roundButton(
          icon: _call.speakerOn ? Icons.volume_up_rounded : Icons.volume_down_rounded,
          label: 'Speaker',
          color: _call.speakerOn ? AppColors.darkTextPrimary : AppColors.darkSurfaceAlt,
          iconColor: _call.speakerOn ? AppColors.ink : AppColors.darkTextPrimary,
          onTap: ended ? null : _call.toggleSpeaker,
        ),
      ],
    );
  }

  Widget _roundButton({
    required IconData icon,
    required String label,
    required Color color,
    Color iconColor = Colors.white,
    VoidCallback? onTap,
  }) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Material(
          color: onTap == null ? color.withValues(alpha: 0.4) : color,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: SizedBox(
              width: 68,
              height: 68,
              child: Icon(icon, color: iconColor, size: 30),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(label, style: AppType.sans(context, size: 13, color: AppColors.darkTextSecondary)),
      ],
    );
  }
}
