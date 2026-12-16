import 'package:audioplayers/audioplayers.dart';

/// Decoder boundary: presentation follows the audio device, never an animation.
abstract interface class AudioPlaybackService {
  Stream<Duration> get position;
  Stream<Duration> get duration;
  Stream<bool> get playing;
  Stream<void> get completed;
  Future<void> play(String source);
  Future<void> pause();

  /// Moves playback to [position]. Before the source is loaded (or once it
  /// has finished), the position is kept and the next [play] starts there.
  Future<void> seek(Duration position);
  Future<void> dispose();
}

abstract interface class VariableSpeedPlayback {
  Future<void> setSpeed(double value);
}

class DeviceAudioPlaybackService
    implements AudioPlaybackService, VariableSpeedPlayback {
  /// [player] is for tests; a real one is created otherwise.
  DeviceAudioPlaybackService({AudioPlayer? player})
    : _player = player ?? AudioPlayer();

  final AudioPlayer _player;
  String? _source;
  Duration _position = Duration.zero;
  int _interruption = 0;

  /// Start position chosen before the source was loaded.
  Duration? _startAt;

  @override
  Stream<Duration> get position => _player.onPositionChanged.map((value) {
    // A native stop resets its clock. Keep the note at the user's position.
    if (_player.state == PlayerState.stopped && _startAt != null) {
      return _startAt!;
    }
    return _position = value;
  });
  @override
  Stream<Duration> get duration => _player.onDurationChanged;
  @override
  Stream<bool> get playing =>
      _player.onPlayerStateChanged.map((state) => state == PlayerState.playing);
  @override
  Stream<void> get completed => _player.onPlayerComplete;

  @override
  Future<void> play(String source) async {
    final interruption = _interruption;
    final resume = _source == source && _player.state == PlayerState.paused;
    final startAt = _startAt;
    if (resume) {
      await _player.resume();
    } else {
      final uri = Uri.tryParse(source);
      final remote = uri?.scheme == 'https' || uri?.scheme == 'http';
      _position = startAt ?? Duration.zero;
      await _player.play(
        remote ? UrlSource(source) : DeviceFileSource(source),
        position: startAt != null && startAt > Duration.zero ? startAt : null,
      );
    }
    // Native preparation can complete after a call has already requested stop.
    if (interruption != _interruption) {
      if (_player.state == PlayerState.playing) await _player.stop();
      return;
    }
    if (resume) return;
    // A position picked while the note was loading lands now that it plays.
    final pickedWhileLoading = _startAt;
    _startAt = null;
    _source = source;
    if (pickedWhileLoading != null && pickedWhileLoading != startAt) {
      try {
        await _player.seek(pickedWhileLoading);
      } catch (_) {
        // Not blocking: playback goes on from where it started.
      }
    }
  }

  @override
  Future<void> seek(Duration position) async {
    final state = _player.state;
    if (_source != null &&
        (state == PlayerState.playing || state == PlayerState.paused)) {
      await _player.seek(position);
      return;
    }
    _startAt = position;
  }

  @override
  Future<void> setSpeed(double value) => _player.setPlaybackRate(value);
  @override
  Future<void> pause() => _player.pause();

  /// On Android pause keeps the player's audio focus. Stop relinquishes it.
  Future<void> _interruptForCall() async {
    ++_interruption;
    if (_player.state == PlayerState.completed) return;
    _startAt ??= _position;
    _source = null;
    await _player.stop();
  }

  @override
  Future<void> dispose() => _player.dispose();
}

/// A voice message takes the foreground from the previous one across threads.
class VoicePlaybackCoordinator {
  static final shared = VoicePlaybackCoordinator();
  AudioPlaybackService? _active;
  int _latest = 0;
  bool _callActive = false;
  bool get callActive => _callActive;

  Future<void> setCallActive(bool active) async {
    if (active == _callActive) return;
    _callActive = active;
    if (!active) return;
    // Invalidate pending downloads before the first asynchronous operation.
    ++_latest;
    final current = _active;
    _active = null;
    if (current is DeviceAudioPlaybackService) {
      await current._interruptForCall();
    } else {
      await current?.pause();
    }
  }

  // Resolve remote files concurrently, but honor the user's most recent tap.
  int requestPlayback() => ++_latest;
  bool isLatest(int ticket) => !_callActive && ticket == _latest;

  Future<void> activate(AudioPlaybackService player) async {
    final previous = _active;
    _active = player;
    if (previous != null && !identical(previous, player)) {
      await previous.pause();
    }
  }

  bool isActive(AudioPlaybackService player) => identical(_active, player);

  Future<void> pauseActive() async {
    ++_latest;
    final current = _active;
    _active = null;
    if (current != null) {
      await current.pause();
    }
  }

  void release(AudioPlaybackService player) {
    if (identical(_active, player)) _active = null;
  }
}
