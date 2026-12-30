import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:uuid/uuid.dart';

import '../services/wattisend_session.dart';
import '../utils/api_types.dart';
import 'whatsapp_repository.dart';

enum WhatsAppCallPhase { preparing, ringing, connecting, active, ended }

/// An audio call with a customer, through their WhatsApp: placed by the agent,
/// or received and answered here.
///
/// The phone talks to WhatsApp directly; Wattisend only carries the two
/// session descriptions and the state of the call, which is read every second
/// while the call lasts.
class WhatsAppCall extends ChangeNotifier {
  WhatsAppCall(this._repository, String thread)
    : id = const Uuid().v4(),
      incoming = false,
      _actions = 'conversations/$thread/actions',
      _read = 'conversations/$thread/calls';

  /// A call the customer placed, which [start] answers.
  WhatsAppCall.incoming(this._repository, this.id)
    : incoming = true,
      _actions = 'calls/$id/actions',
      _read = 'calls';

  final WhatsAppRepository _repository;
  final String id;
  final bool incoming;
  final String _actions;
  final String _read;

  /// The WhatsApp call of this device, placed or answered: one at a time.
  static WhatsAppCall? get ongoing => _ongoing;
  static WhatsAppCall? _ongoing;

  static const _taken = 'Un collègue a déjà répondu.';
  static const _gaveUp = 'Le client a raccroché.';

  /// Changes the speaker where the system carries the call (Android). Answers
  /// false when it does not.
  Future<bool> Function(bool on)? systemSpeaker;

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
  bool _accepting = false;
  bool _disposed = false;

  bool get isOver => phase == WhatsAppCallPhase.ended;

  void _set(WhatsAppCallPhase value) {
    if (_disposed || isOver || phase == value) return;
    phase = value;
    notifyListeners();
  }

  Future<void> start() {
    _ongoing = this;
    return incoming ? _answer() : _place();
  }

  /// The microphone and the connection of a call. Null when it ended meanwhile.
  Future<(RTCPeerConnection, MediaStream)?> _prepare() async {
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
    for (final track in microphone.getAudioTracks()) {
      track.enabled = !muted;
    }
    final peer = await createPeerConnection({'sdpSemantics': 'unified-plan'});
    _peer = peer;
    if (isOver) {
      await _release();
      return null;
    }
    peer.onConnectionState = _connection;
    return (peer, microphone);
  }

  /// Answers the customer: the call is reserved with the audio answer, then
  /// accepted once the audio is connected, so that nobody talks in the void.
  Future<void> _answer() async {
    _set(WhatsAppCallPhase.connecting);
    // The answer goes with the first message: nothing to read afterwards.
    _answered = true;
    try {
      final prepared = _prepare();
      final result = await _repository.request('$_read/$id');
      final ready = await prepared;
      if (ready == null || isOver) return;
      final call = result.data;
      final offer = call?['remote_sdp'];
      if (call == null || call['state'] != 'ringing' || offer is! String) {
        return finish(switch ((result, call?['state'])) {
          (ApiError(statusCode: 404), _) || (_, 'missed' || 'ended') => _gaveUp,
          (_, null || 'ringing') => 'L’appel n’a pas pu être pris. Réessayez.',
          _ => _taken,
        });
      }
      final (peer, microphone) = ready;
      await peer.setRemoteDescription(RTCSessionDescription(offer, 'offer'));
      await peer.addTrack(microphone.getAudioTracks().first, microphone);
      await _limitCodecs(peer);
      final sdp = await _gather(
        peer,
        await peer.createAnswer(),
        // The customer is waiting.
        const Duration(seconds: 2),
      );
      if (isOver) return;
      _placed = true;
      final answer = await _act('call_answer', {'sdp': sdp});
      if (answer is ApiError<ConnectJson>) {
        final status = answer.statusCode;
        _placed = status == null || status >= 500;
        return finish(switch (status) {
          409 => _taken,
          404 => _gaveUp,
          _ => 'L’appel n’a pas pu être pris.',
        });
      }
      if (isOver) return unawaited(_terminate());
      await _apply(answer.data!);
      if (isOver) return;
      await _setSpeaker();
      _schedule();
    } catch (_) {
      finish('Impossible de prendre l’appel. Vérifiez le micro.');
    }
  }

  /// The audio is connected: WhatsApp may let the customer talk.
  Future<void> _accept() async {
    if (_accepting) return;
    _accepting = true;
    for (var attempt = 0; attempt < 3 && !isOver; attempt++) {
      final result = await _act('call_accept');
      if (isOver) return;
      if (result is ApiSuccess<ConnectJson>) {
        connectedAt ??= DateTime.now();
        return _set(WhatsAppCallPhase.active);
      }
      final status = result is ApiError<ConnectJson> ? result.statusCode : null;
      if (status != null && status < 500) break;
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
    finish('L’appel n’a pas pu être pris.');
  }

  Future<ApiResult<ConnectJson>> _act(String operation, [ConnectJson? data]) =>
      _repository.request(
        _actions,
        data: {
          'operation': operation,
          'request_id': const Uuid().v4(),
          ...?data,
        },
      );

  Future<void> _place() async {
    try {
      final ready = await _prepare();
      if (ready == null) return;
      final (peer, microphone) = ready;
      await peer.addTrack(microphone.getAudioTracks().first, microphone);
      await _limitCodecs(peer);
      final sdp = await _gather(
        peer,
        await peer.createOffer({
          'offerToReceiveAudio': true,
          'offerToReceiveVideo': false,
        }),
        const Duration(seconds: 8),
      );
      if (isOver) return await _release();
      _placed = true;
      final result = await _repository.request(
        _actions,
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
      await _setSpeaker();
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

  /// The description is sent once, so it must already hold the network
  /// candidates. Those found after [limit] are usually enough.
  static Future<String> _gather(
    RTCPeerConnection peer,
    RTCSessionDescription description,
    Duration limit,
  ) async {
    final gathered = Completer<void>();
    peer.onIceGatheringState = (state) {
      if (state == RTCIceGatheringState.RTCIceGatheringStateComplete &&
          !gathered.isCompleted) {
        gathered.complete();
      }
    };
    await peer.setLocalDescription(description);
    await gathered.future.timeout(limit, onTimeout: () {});
    return (await peer.getLocalDescription())!.sdp!;
  }

  void _schedule() {
    _poll?.cancel();
    if (isOver || _disposed) return;
    _poll = Timer(const Duration(seconds: 1), () async {
      final result = await _repository.request('$_read/$id');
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
        return finish(incoming ? _gaveUp : 'Le client n’a pas répondu.');
      case 'failed':
        _placed = false;
        return finish('L’appel WhatsApp a échoué.');
      case 'ringing' when !incoming:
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
        if (incoming && connectedAt == null) return unawaited(_accept());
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
    await _setSpeaker();
  }

  Future<void> _setSpeaker() async {
    if (await systemSpeaker?.call(speaker) == true) return;
    await Helper.setSpeakerphoneOn(speaker);
  }

  void hangUp() => finish(null);

  void finish(String? reason) {
    if (isOver) return;
    if (identical(_ongoing, this)) _ongoing = null;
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
      final result = await _act('call_end', {if (!incoming) 'call_id': id});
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
