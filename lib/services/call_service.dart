import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:sparkmate/services/backend.dart';

/// Peer-to-peer voice calls over WebRTC, signalled through Firestore.
///
/// calls/{callId}
///   callerId, calleeId, callerName, callerPhoto,
///   status: 'ringing' | 'accepted' | 'declined' | 'ended' | 'missed'
///   offer {sdp, type}, answer {sdp, type}, createdAt, endedAt
/// calls/{callId}/callerCandidates/*, calls/{callId}/calleeCandidates/*
///
/// Uses Google's public STUN servers plus Metered TURN relays (fetched from
/// the `getTurnCredentials` Cloud Function) for strict mobile networks.
enum CallPhase { idle, calling, ringing, connecting, connected, ended }

class CallService extends ChangeNotifier {
  CallService({required this.myUid});

  final String myUid;

  static final _db = FirebaseFirestore.instance;
  static const ringTimeout = Duration(seconds: 45);

  static const _stun = {
    'urls': [
      'stun:stun.l.google.com:19302',
      'stun:stun1.l.google.com:19302',
      'stun:stun2.l.google.com:19302',
      'stun:stun3.l.google.com:19302',
    ]
  };

  /// TURN relays from Metered (via the `getTurnCredentials` function), for
  /// when the two phones can't reach each other directly. Most mobile data
  /// networks need this.
  static List<Map<String, dynamic>> _turn = const [];
  static DateTime? _turnFetchedAt;
  static Future<void>? _turnLoading;
  static const _turnTtl = Duration(hours: 6);

  /// Loads the relay list early so starting or answering a call is instant.
  static Future<void> prefetchIceServers() {
    final fresh = _turnFetchedAt != null &&
        DateTime.now().difference(_turnFetchedAt!) < _turnTtl &&
        _turn.isNotEmpty;
    if (fresh) return Future.value();
    return _turnLoading ??= _fetchTurn().whenComplete(() => _turnLoading = null);
  }

  static Future<void> _fetchTurn() async {
    try {
      final res = await Backend.call('getTurnCredentials')
          .timeout(const Duration(seconds: 6));
      final list = (res['iceServers'] as List?) ?? const [];
      _turn = [
        for (final e in list)
          if (e is Map && e['urls'] != null) Map<String, dynamic>.from(e),
      ];
      _turnFetchedAt = DateTime.now();
      debugPrint('CallService: ${_turn.length} TURN servers loaded');
    } catch (e) {
      // Calls still work on Wi-Fi and friendly networks with STUN alone.
      debugPrint('CallService: TURN unavailable, using STUN only ($e)');
    }
  }

  static Map<String, dynamic> get _iceServers => {
        'iceServers': [_stun, ..._turn],
        'sdpSemantics': 'unified-plan',
        'iceCandidatePoolSize': 4,
      };

  /// How long ICE may take to connect after the call is answered.
  static const connectTimeout = Duration(seconds: 30);

  RTCPeerConnection? _pc;
  MediaStream? _localStream;
  DocumentReference<Map<String, dynamic>>? _callRef;
  final List<StreamSubscription> _subs = [];
  Timer? _ringTimer;
  Timer? _clock;
  Timer? _connectTimer;
  Timer? _disconnectTimer;
  bool _isCaller = false;
  bool _remoteSet = false;
  bool _settingRemote = false;
  final List<RTCIceCandidate> _pendingRemote = [];

  /// Local ICE candidates found before the call document exists. The
  /// Firestore rules only accept candidates for an existing call, so these
  /// are held back and written once the call is created.
  final List<Map<String, dynamic>> _pendingLocal = [];
  bool _callDocReady = false;

  CallPhase phase = CallPhase.idle;
  String? endReason; // 'declined', 'missed', 'ended', 'failed', 'busy'

  /// Why a call failed, for the call screen ('mic', 'network', 'permission').
  String? failure;
  bool muted = false;
  bool speakerOn = false;
  DateTime? connectedAt;
  Duration elapsed = Duration.zero;

  String? get callId => _callRef?.id;

  static Stream<QuerySnapshot<Map<String, dynamic>>> incomingCalls(String uid) =>
      _db
          .collection('calls')
          .where('calleeId', isEqualTo: uid)
          .where('status', isEqualTo: 'ringing')
          .snapshots();

  // ── Outgoing ───────────────────────────────────────────────────────

  Future<void> startCall({
    required String calleeId,
    required String myName,
    String? myPhoto,
  }) async {
    _isCaller = true;
    _set(CallPhase.calling);
    try {
      _callRef = _db.collection('calls').doc();
      await _setupPeer();

      final offer = await _pc!.createOffer({'offerToReceiveAudio': true});
      await _pc!.setLocalDescription(offer);
      try {
        await _callRef!.set({
          'callerId': myUid,
          'calleeId': calleeId,
          'callerName': myName,
          'callerPhoto': myPhoto ?? '',
          'status': 'ringing',
          'offer': {'sdp': offer.sdp, 'type': offer.type},
          'createdAt': FieldValue.serverTimestamp(),
        });
      } on FirebaseException catch (e) {
        debugPrint('Could not create call: ${e.code} ${e.message}');
        failure = e.code == 'permission-denied' ? 'permission' : 'network';
        return await _finish('failed', write: false);
      }

      // The call exists now, so candidates can be written and read.
      _callDocReady = true;
      _flushLocalCandidates();
      _listenCandidates('calleeCandidates');

      _subs.add(_callRef!.snapshots().listen((snap) async {
        final data = snap.data();
        if (data == null) return _finish('ended', write: false);
        final answer = data['answer'];
        if (answer is Map && !_remoteSet && !_settingRemote) {
          _settingRemote = true;
          _set(CallPhase.connecting);
          _ringTimer?.cancel();
          _startConnectTimer();
          try {
            await _setRemote(RTCSessionDescription(answer['sdp'], answer['type']));
          } catch (e) {
            debugPrint('setRemote(answer) failed: $e');
            failure = 'network';
            return _finish('failed');
          }
        }
        _handleStatus(data['status'] as String?);
      }, onError: (e) => debugPrint('Call doc listener: $e')));

      _ringTimer = Timer(ringTimeout, () {
        if (phase == CallPhase.calling) _finish('missed');
      });
    } catch (e) {
      debugPrint('startCall failed: $e');
      failure ??= _looksLikeMicError(e) ? 'mic' : 'network';
      _finish('failed');
    }
  }

  // ── Incoming ───────────────────────────────────────────────────────

  /// Watches an incoming call before it is answered (so the screen closes
  /// if the caller hangs up).
  void watchIncoming(String callId) {
    _isCaller = false;
    _callRef = _db.collection('calls').doc(callId);
    _set(CallPhase.ringing);
    _subs.add(_callRef!.snapshots().listen((snap) {
      final data = snap.data();
      if (data == null) {
        _finish('ended', write: false);
        return;
      }
      _handleStatus(data['status'] as String?);
    }, onError: (e) => debugPrint('Incoming call listener: $e')));
  }

  Future<void> accept() async {
    if (_callRef == null || phase != CallPhase.ringing) return;
    _set(CallPhase.connecting);
    try {
      final snap = await _callRef!.get();
      final offer = snap.data()?['offer'];
      if (offer is! Map) {
        await _finish('failed');
        return;
      }
      _callDocReady = true;
      await _setupPeer();
      await _setRemote(RTCSessionDescription(offer['sdp'], offer['type']));
      _listenCandidates('callerCandidates');
      final answer = await _pc!.createAnswer({'offerToReceiveAudio': true});
      await _pc!.setLocalDescription(answer);
      await _callRef!.update({
        'answer': {'sdp': answer.sdp, 'type': answer.type},
        'status': 'accepted',
      });
      _startConnectTimer();
    } catch (e) {
      debugPrint('accept failed: $e');
      failure ??= _looksLikeMicError(e) ? 'mic' : 'network';
      _finish('failed');
    }
  }

  Future<void> decline() => _finish('declined');

  /// Hang up from either side.
  Future<void> hangUp() {
    if (phase == CallPhase.calling) return _finish('missed');
    return _finish('ended');
  }

  // ── Controls ───────────────────────────────────────────────────────

  void toggleMute() {
    muted = !muted;
    for (final t in _localStream?.getAudioTracks() ?? <MediaStreamTrack>[]) {
      t.enabled = !muted;
    }
    notifyListeners();
  }

  Future<void> toggleSpeaker() async {
    speakerOn = !speakerOn;
    try {
      await Helper.setSpeakerphoneOn(speakerOn);
    } catch (_) {}
    notifyListeners();
  }

  // ── Internals ──────────────────────────────────────────────────────

  Future<void> _setupPeer() async {
    await prefetchIceServers();
    _localStream = await navigator.mediaDevices
        .getUserMedia({'audio': true, 'video': false});
    _pc = await createPeerConnection(_iceServers);
    for (final track in _localStream!.getAudioTracks()) {
      await _pc!.addTrack(track, _localStream!);
    }
    _pc!.onIceCandidate = (c) {
      if (c.candidate == null || c.candidate!.isEmpty) return;
      final data = {
        'candidate': c.candidate,
        'sdpMid': c.sdpMid,
        'sdpMLineIndex': c.sdpMLineIndex,
      };
      if (_callDocReady) {
        _writeCandidate(data);
      } else {
        _pendingLocal.add(data);
      }
    };
    _pc!.onConnectionState = (state) {
      switch (state) {
        case RTCPeerConnectionState.RTCPeerConnectionStateConnected:
          _disconnectTimer?.cancel();
          if (phase != CallPhase.connected) {
            _connectTimer?.cancel();
            connectedAt = DateTime.now();
            _clock = Timer.periodic(const Duration(seconds: 1), (_) {
              elapsed = DateTime.now().difference(connectedAt!);
              notifyListeners();
            });
            Helper.setSpeakerphoneOn(speakerOn).catchError((_) {});
            _set(CallPhase.connected);
          }
          break;
        case RTCPeerConnectionState.RTCPeerConnectionStateDisconnected:
          // Often recovers by itself (switching Wi-Fi ↔ mobile data).
          _disconnectTimer?.cancel();
          _disconnectTimer = Timer(const Duration(seconds: 12), () {
            if (phase == CallPhase.connected) _finish('ended');
          });
          break;
        case RTCPeerConnectionState.RTCPeerConnectionStateFailed:
          failure ??= 'network';
          _finish('failed');
          break;
        default:
          break;
      }
    };
  }

  String get _myCandidates => _isCaller ? 'callerCandidates' : 'calleeCandidates';

  void _writeCandidate(Map<String, dynamic> data) {
    _callRef?.collection(_myCandidates).add(data).then((_) {},
        onError: (e) => debugPrint('Could not send ICE candidate: $e'));
  }

  void _flushLocalCandidates() {
    for (final c in _pendingLocal) {
      _writeCandidate(c);
    }
    _pendingLocal.clear();
  }

  void _startConnectTimer() {
    _connectTimer?.cancel();
    _connectTimer = Timer(connectTimeout, () {
      if (phase == CallPhase.connecting) {
        failure = 'network';
        _finish('failed');
      }
    });
  }

  static bool _looksLikeMicError(Object e) {
    final s = e.toString().toLowerCase();
    return (s.contains('permission') && !s.contains('permission-denied')) ||
        s.contains('notallowed') ||
        s.contains('getusermedia');
  }

  void _listenCandidates(String collection) {
    _subs.add(_callRef!.collection(collection).snapshots().listen((snap) {
      for (final change in snap.docChanges) {
        if (change.type != DocumentChangeType.added) continue;
        final d = change.doc.data();
        if (d == null) continue;
        final c = RTCIceCandidate(
            d['candidate'], d['sdpMid'], (d['sdpMLineIndex'] as num?)?.toInt());
        if (_remoteSet) {
          _pc?.addCandidate(c).catchError((e) => debugPrint('addCandidate: $e'));
        } else {
          _pendingRemote.add(c);
        }
      }
    }, onError: (e) => debugPrint('Candidate listener ($collection): $e')));
  }

  Future<void> _setRemote(RTCSessionDescription desc) async {
    await _pc!.setRemoteDescription(desc);
    _remoteSet = true;
    for (final c in _pendingRemote) {
      try {
        await _pc!.addCandidate(c);
      } catch (e) {
        debugPrint('addCandidate: $e');
      }
    }
    _pendingRemote.clear();
  }

  void _handleStatus(String? status) {
    if (status == null || phase == CallPhase.ended) return;
    if (status == 'declined' || status == 'ended' || status == 'missed') {
      _finish(status, write: false);
    }
  }

  Future<void> _finish(String reason, {bool write = true}) async {
    if (phase == CallPhase.ended) return;
    endReason = reason;
    _set(CallPhase.ended);
    _ringTimer?.cancel();
    _clock?.cancel();
    _connectTimer?.cancel();
    _disconnectTimer?.cancel();
    for (final s in _subs) {
      await s.cancel();
    }
    _subs.clear();
    if (write && _callRef != null) {
      await _callRef!.update({
        'status': reason == 'failed' ? 'ended' : reason,
        'endedAt': FieldValue.serverTimestamp(),
      }).catchError((_) {});
    }
    await _release();
  }

  Future<void> _release() async {
    try {
      for (final t in _localStream?.getTracks() ?? <MediaStreamTrack>[]) {
        await t.stop();
      }
      await _localStream?.dispose();
      await _pc?.close();
    } catch (_) {}
    _localStream = null;
    _pc = null;
  }

  void _set(CallPhase p) {
    phase = p;
    notifyListeners();
  }

  bool _disposed = false;

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    if (phase != CallPhase.ended && phase != CallPhase.idle) {
      _finish(phase == CallPhase.ringing ? 'declined' : 'ended');
    }
    _ringTimer?.cancel();
    _clock?.cancel();
    _connectTimer?.cancel();
    _disconnectTimer?.cancel();
    super.dispose();
  }
}
