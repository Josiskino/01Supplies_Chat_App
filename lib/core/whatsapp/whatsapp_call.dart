import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:uuid/uuid.dart';

import '../services/wattisend_session.dart';
import '../utils/api_types.dart';
import 'whatsapp_repository.dart';

enum WhatsAppCallPhase { preparing, ringing, connecting, active, ended }

/// An audio call to a customer, through their WhatsApp.
///
/// The phone talks to WhatsApp directly; Wattisend only carries the two
/// session descriptions and the state of the call, which is read every second
/// while the call lasts.
class WhatsAppCall extends ChangeNotifier {
  WhatsAppCall(this._repository, this._thread);

  final WhatsAppRepository _repository;
  final String _thread;
  final String id = const Uuid().v4();

  WhatsAppCallPhase phase = WhatsAppCallPhase.preparing;
  DateTime? connectedAt;
  bool muted = false;
  bool speaker = false;

  /// Why the call ended, when the agent did not hang up.
  String? ending;

  RTCPeerConnection? _peer;
  MediaStream? _microphone;
  Timer? _poll;
  Timer? _limit;
  bool _placed = false;
  bool _answered = false;
  bool _disposed = false;

  bool get isOver => phase == WhatsAppCallPhase.ended;

  void _set(WhatsAppCallPhase value) {
    if (_disposed || isOver || phase == value) return;
    phase = value;
    notifyListeners();
  }

  Future<void> start() async {
    try {
      if (defaultTargetPlatform == TargetPlatform.android) {
        await Helper.setAndroidAudioConfiguration(
          AndroidAudioConfiguration.communication,
        );
      }
      final microphone = await navigator.mediaDevices.getUserMedia({
        'audio': true,
        'video': false,
      });
      _microphone = microphone;
      final peer = await createPeerConnection({'sdpSemantics': 'unified-plan'});
      _peer = peer;
      if (isOver) return await _release();
      peer.onConnectionState = _connection;
      final track = microphone.getAudioTracks().first;
      await peer.addTrack(track, microphone);
      await _limitCodecs(peer);
      final sdp = await _offer(peer);
      if (isOver) return await _release();
      _placed = true;
      final result = await _repository.request(
        'conversations/$_thread/actions',
        data: {'operation': 'call_start', 'request_id': id, 'sdp': sdp},
      );
      if (result is ApiError<ConnectJson>) {
        // Without an answer the call may still have left: it is ended.
        final status = result.statusCode;
        _placed = status == null || status >= 500;
        return finish(switch (status) {
          409 => 'Le client doit d’abord autoriser vos appels.',
          403 => 'Les appels ne sont pas activés sur ce numéro WhatsApp.',
          _ => 'L’appel n’a pas pu partir. Réessayez.',
        });
      }
      if (isOver) return unawaited(_terminate());
      await _apply(result.data!);
      if (isOver) return;
      if (phase == WhatsAppCallPhase.preparing) _set(WhatsAppCallPhase.ringing);
      await Helper.setSpeakerphoneOn(speaker);
      _schedule();
    } catch (_) {
      finish('Impossible de préparer l’appel. Vérifiez le micro.');
    }
  }

  /// What Meta accepts: Opus, G.711 and the keypad tones.
  static Future<void> _limitCodecs(RTCPeerConnection peer) async {
    try {
      final codecs = (await getRtpReceiverCapabilities('audio')).codecs ?? [];
      final accepted = [
        for (final codec in codecs)
          if (codec.mimeType.toLowerCase() == 'audio/opus' ||
              (codec.clockRate == 8000 &&
                  const {
                    'audio/pcmu',
                    'audio/pcma',
                    'audio/telephone-event',
                  }.contains(codec.mimeType.toLowerCase())))
            codec,
      ];
      if (accepted.isEmpty) return;
      for (final transceiver in await peer.getTransceivers()) {
        await transceiver.setCodecPreferences(accepted);
      }
    } catch (_) {
      // The default order starts with Opus, which Meta takes.
    }
  }

  /// The offer is sent once, so it must already hold the network candidates.
  static Future<String> _offer(RTCPeerConnection peer) async {
    final gathered = Completer<void>();
    peer.onIceGatheringState = (state) {
      if (state == RTCIceGatheringState.RTCIceGatheringStateComplete &&
          !gathered.isCompleted) {
        gathered.complete();
      }
    };
    await peer.setLocalDescription(
      await peer.createOffer({
        'offerToReceiveAudio': true,
        'offerToReceiveVideo': false,
      }),
    );
    await gathered.future.timeout(
      const Duration(seconds: 8),
      // The candidates found so far are usually enough.
      onTimeout: () {},
    );
    return (await peer.getLocalDescription())!.sdp!;
  }

  void _schedule() {
    _poll?.cancel();
    if (isOver || _disposed) return;
    _poll = Timer(const Duration(seconds: 1), () async {
      final result = await _repository.request(
        'conversations/$_thread/calls/$id',
      );
      if (isOver || _disposed) return;
      if (result is ApiSuccess<ConnectJson>) await _apply(result.data);
      _schedule();
    });
  }

  Future<void> _apply(ConnectJson call) async {
    switch (call['state']) {
      case 'ended':
        _placed = false;
        return finish('Appel terminé.');
      case 'declined':
        _placed = false;
        return finish('Le client a refusé l’appel.');
      case 'missed':
        _placed = false;
        return finish('Le client n’a pas répondu.');
      case 'failed':
        _placed = false;
        return finish('L’appel WhatsApp a échoué.');
      case 'ringing':
        _set(WhatsAppCallPhase.ringing);
      case 'active':
        if (connectedAt == null) _set(WhatsAppCallPhase.connecting);
    }
    final answer = call['remote_sdp'];
    if (answer is! String || answer.isEmpty || _answered) return;
    _answered = true;
    try {
      await _peer?.setRemoteDescription(
        RTCSessionDescription(answer, 'answer'),
      );
    } catch (_) {
      finish('Impossible de joindre le client en audio.');
    }
  }

  void _connection(RTCPeerConnectionState state) {
    if (isOver) return;
    _limit?.cancel();
    switch (state) {
      case RTCPeerConnectionState.RTCPeerConnectionStateConnected:
        connectedAt ??= DateTime.now();
        _set(WhatsAppCallPhase.active);
      case RTCPeerConnectionState.RTCPeerConnectionStateFailed:
        finish('La connexion audio a été interrompue.');
      case RTCPeerConnectionState.RTCPeerConnectionStateDisconnected:
        // A change of network recovers by itself most of the time.
        _limit = Timer(
          const Duration(seconds: 8),
          () => finish('La connexion audio a été interrompue.'),
        );
      default:
        break;
    }
  }

  void toggleMuted() {
    muted = !muted;
    for (final track in _microphone?.getAudioTracks() ?? const []) {
      track.enabled = !muted;
    }
    notifyListeners();
  }

  Future<void> toggleSpeaker() async {
    speaker = !speaker;
    notifyListeners();
    await Helper.setSpeakerphoneOn(speaker);
  }

  void hangUp() => finish(null);

  void finish(String? reason) {
    if (isOver) return;
    _poll?.cancel();
    _limit?.cancel();
    ending = reason;
    phase = WhatsAppCallPhase.ended;
    if (_placed) unawaited(_terminate());
    unawaited(_release());
    if (!_disposed) notifyListeners();
  }

  Future<void> _terminate() async {
    _placed = false;
    for (var attempt = 0; attempt < 3; attempt++) {
      final result = await _repository.request(
        'conversations/$_thread/actions',
        data: {
          'operation': 'call_end',
          'call_id': id,
          'request_id': const Uuid().v4(),
        },
      );
      final status = result is ApiError<ConnectJson> ? result.statusCode : 200;
      if (status != null && status < 500) return;
      await Future<void>.delayed(const Duration(seconds: 1));
    }
  }

  Future<void> _release() async {
    final microphone = _microphone;
    final peer = _peer;
    _microphone = null;
    _peer = null;
    try {
      for (final track in microphone?.getTracks() ?? const []) {
        await track.stop();
      }
      await microphone?.dispose();
      await peer?.close();
      await peer?.dispose();
      if (defaultTargetPlatform == TargetPlatform.android) {
        await Helper.clearAndroidCommunicationDevice();
      }
    } catch (_) {
      // Already released by the system.
    }
  }

  @override
  void dispose() {
    finish(null);
    _disposed = true;
    super.dispose();
  }
}
