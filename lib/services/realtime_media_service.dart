import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:socket_io_client/socket_io_client.dart' as IO;
import 'auth_service.dart';

/// Peer-to-peer mesh media transport. A TURN server should be supplied in
/// production through [iceServers] to support restrictive mobile networks.
class RealtimeMediaService {
  IO.Socket? _socket;
  MediaStream? _localStream;
  final Map<String, RTCPeerConnection> _peers = {};
  final Map<String, MediaStream> _remoteStreams = {};
  final Map<String, List<RTCIceCandidate>> _pendingCandidates = {};
  final Set<String> _remoteDescriptionReady = {};
  String? _conversationId;
  String? _mode;
  String? _userId;
  bool _joined = false;
  bool _disposed = false;

  List<Map<String, dynamic>> iceServers = const [
    {'urls': ['stun:stun.l.google.com:19302']},
  ];

  MediaStream? get localStream => _localStream;
  Map<String, MediaStream> get remoteStreams => Map.unmodifiable(_remoteStreams);
  bool get isJoined => _joined;

  Future<void> join({
    required String token,
    required String conversationId,
    required String userId,
    required String mode,
    required bool speaking,
    required void Function(String peerId, MediaStream stream) onRemoteStream,
    required void Function(String peerId) onPeerLeft,
    required void Function(String message) onError,
  }) async {
    await leave();
    _disposed = false;
    _conversationId = conversationId;
    _mode = mode;
    _userId = userId;
    try {
      final config = await AuthService().rtcIceServers(token);
      final values = config['iceServers'] as List<dynamic>? ?? [];
      if (values.isNotEmpty) {
        iceServers = values.whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList();
      }
    } catch (_) {
      // STUN fallback remains available; TURN is recommended for production.
    }

    final wantsVideo = mode == 'CALL_VIDEO';
    final receiveOnly = !speaking && (mode == 'PTT' || mode == 'BROADCAST' || mode == 'SCREEN');
    if (!receiveOnly) {
      if (mode == 'SCREEN') {
        _localStream = await navigator.mediaDevices.getDisplayMedia({
          'audio': false,
          'video': true,
        });
      } else {
        _localStream = await navigator.mediaDevices.getUserMedia({
          'audio': true,
          'video': wantsVideo,
        });
        for (final track in _localStream!.getAudioTracks()) {
          track.enabled = speaking;
        }
      }
    }

    final socket = IO.io(
      AuthService.baseUrl,
      IO.OptionBuilder()
          .setTransports(['websocket'])
          .setAuth({'token': token})
          .disableAutoConnect()
          .build(),
    );
    _socket = socket;

    socket.onConnect((_) {
      socket.emitWithAck('rtc:join', {
        'conversationId': conversationId,
        'mode': mode,
        'speaking': speaking,
      }, ack: (dynamic response) async {
        if (_disposed) return;
        if (response is! Map || response['success'] != true) {
          onError(response is Map ? (response['error']?.toString() ?? 'RTC_JOIN_FAILED') : 'RTC_JOIN_FAILED');
          return;
        }
        _joined = true;
        final peers = response['peers'] as List<dynamic>? ?? [];
        for (final raw in peers) {
          if (raw is! Map) continue;
          final peerId = raw['userId']?.toString();
          if (peerId != null && _shouldInitiate(peerId)) {
            await _createOffer(peerId, onRemoteStream, onError);
          }
        }
      });
    });
    socket.on('rtc:peer-joined', (dynamic raw) async {
      if (raw is! Map || _disposed) return;
      final peerId = raw['userId']?.toString();
      if (peerId != null && _shouldInitiate(peerId)) {
        await _createOffer(peerId, onRemoteStream, onError);
      }
    });
    socket.on('rtc:peer-left', (dynamic raw) async {
      if (raw is! Map || _disposed) return;
      final peerId = raw['userId']?.toString();
      if (peerId == null) return;
      await _closePeer(peerId);
      onPeerLeft(peerId);
    });
    socket.on('rtc:force-stop', (dynamic raw) async {
      if (raw is! Map || raw['userId']?.toString() != _userId) return;
      await setMicrophoneEnabled(false);
      onError('PTT_FORCE_STOP');
    });
    socket.on('broadcast:force-stop', (dynamic raw) async {
      if (raw is! Map || raw['userId']?.toString() != _userId) return;
      await setMicrophoneEnabled(false);
      onError('BROADCAST_FORCE_STOP');
    });
    socket.on('screen:force-stop', (dynamic raw) async {
      if (raw is! Map || raw['userId']?.toString() != _userId) return;
      await leave();
      onError('SCREEN_FORCE_STOP');
    });
    socket.on('broadcast:ended', (_) async {
      if (_disposed) return;
      await leave();
      onError('BROADCAST_ENDED');
    });
    socket.on('rtc:access-revoked', (dynamic raw) async {
      if (_disposed) return;
      final reason = raw is Map ? raw['reason']?.toString() : null;
      await leave();
      onError(reason == 'USER_BLOCKED' ? 'RTC_ACCESS_REVOKED_USER_BLOCKED' : 'RTC_ACCESS_REVOKED');
    });
    socket.on('rtc:signal', (dynamic raw) async {
      if (raw is! Map || _disposed) return;
      final from = raw['fromUserId']?.toString();
      final type = raw['signalType']?.toString();
      final data = raw['data'];
      if (from == null || data is! Map) return;
      try {
        final peer = await _peer(from, onRemoteStream);
        if (type == 'OFFER') {
          await peer.setRemoteDescription(RTCSessionDescription(
            data['sdp']?.toString(), data['type']?.toString()));
          _remoteDescriptionReady.add(from);
          await _flushCandidates(from, peer);
          final answer = await peer.createAnswer();
          await peer.setLocalDescription(answer);
          _sendSignal(from, 'ANSWER', answer.toMap());
        } else if (type == 'ANSWER') {
          await peer.setRemoteDescription(RTCSessionDescription(
            data['sdp']?.toString(), data['type']?.toString()));
          _remoteDescriptionReady.add(from);
          await _flushCandidates(from, peer);
        } else if (type == 'ICE') {
          final candidate = RTCIceCandidate(
            data['candidate']?.toString(),
            data['sdpMid']?.toString(),
            (data['sdpMLineIndex'] as num?)?.toInt());
          if (_remoteDescriptionReady.contains(from)) {
            await peer.addCandidate(candidate);
          } else {
            (_pendingCandidates[from] ??= []).add(candidate);
          }
        }
      } catch (error) {
        onError('RTC_SIGNAL_ERROR: $error');
      }
    });
    socket.onConnectError((error) => onError('RTC_CONNECTION_ERROR: $error'));
    socket.connect();
  }

  bool _shouldInitiate(String peerId) => (_userId ?? '').compareTo(peerId) < 0;

  Future<RTCPeerConnection> _peer(
    String peerId,
    void Function(String peerId, MediaStream stream) onRemoteStream,
  ) async {
    final existing = _peers[peerId];
    if (existing != null) return existing;
    final peer = await createPeerConnection({
      'sdpSemantics': 'unified-plan',
      'iceServers': iceServers,
    });
    _peers[peerId] = peer;
    final local = _localStream;
    if (local != null) {
      for (final track in local.getTracks()) {
        await peer.addTrack(track, local);
      }
    } else if (_mode == 'PTT' || _mode == 'BROADCAST') {
      await peer.addTransceiver(
        kind: RTCRtpMediaType.RTCRtpMediaTypeAudio,
        init: RTCRtpTransceiverInit(direction: TransceiverDirection.RecvOnly),
      );
    } else if (_mode == 'SCREEN') {
      await peer.addTransceiver(
        kind: RTCRtpMediaType.RTCRtpMediaTypeVideo,
        init: RTCRtpTransceiverInit(direction: TransceiverDirection.RecvOnly),
      );
    }
    peer.onIceCandidate = (candidate) {
      if (candidate.candidate != null) {
        _sendSignal(peerId, 'ICE', candidate.toMap());
      }
    };
    peer.onTrack = (event) {
      if (event.streams.isEmpty) return;
      _remoteStreams[peerId] = event.streams.first;
      onRemoteStream(peerId, event.streams.first);
    };
    return peer;
  }

  Future<void> _flushCandidates(String peerId, RTCPeerConnection peer) async {
    final queued = _pendingCandidates.remove(peerId) ?? const <RTCIceCandidate>[];
    for (final candidate in queued) {
      await peer.addCandidate(candidate);
    }
  }

  Future<void> _createOffer(
    String peerId,
    void Function(String peerId, MediaStream stream) onRemoteStream,
    void Function(String message) onError,
  ) async {
    try {
      final peer = await _peer(peerId, onRemoteStream);
      final offer = await peer.createOffer();
      await peer.setLocalDescription(offer);
      _sendSignal(peerId, 'OFFER', offer.toMap());
    } catch (error) {
      onError('RTC_OFFER_ERROR: $error');
    }
  }

  void _sendSignal(String peerId, String type, Map<String, dynamic> data) {
    final socket = _socket;
    if (socket == null || !socket.connected) return;
    socket.emit('rtc:signal', {
      'toUserId': peerId,
      'signalType': type,
      'data': data,
    });
  }

  Future<void> setMicrophoneEnabled(bool enabled) async {
    for (final track in _localStream?.getAudioTracks() ?? <MediaStreamTrack>[]) {
      track.enabled = enabled;
    }
  }

  Future<void> leave() async {
    final socket = _socket;
    if (socket != null && socket.connected) socket.emit('rtc:leave');
    _joined = false;
    for (final id in _peers.keys.toList()) {
      await _closePeer(id);
    }
    final stream = _localStream;
    _localStream = null;
    if (stream != null) {
      for (final track in stream.getTracks()) {
        await track.stop();
      }
      await stream.dispose();
    }
    socket?.disconnect();
    socket?.dispose();
    _socket = null;
    _conversationId = null;
    _mode = null;
    _userId = null;
  }

  Future<void> _closePeer(String peerId) async {
    final peer = _peers.remove(peerId);
    _pendingCandidates.remove(peerId);
    _remoteDescriptionReady.remove(peerId);
    if (peer != null) await peer.close();
    final stream = _remoteStreams.remove(peerId);
    if (stream != null) await stream.dispose();
  }

  Future<void> dispose() async {
    _disposed = true;
    await leave();
  }
}
