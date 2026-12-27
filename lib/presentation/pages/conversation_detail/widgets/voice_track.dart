import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../../core/services/audio_playback_service.dart';
import '../../../shared/models/conversation_view_data.dart';

/// Transport state belongs to the recording, not its current list cell.
class VoiceTrack extends ChangeNotifier {
  VoiceTrack(VoiceNoteData note, this._factory)
    : duration = note.duration,
      _source = note.source;
  final AudioPlaybackService Function()? _factory;
  AudioPlaybackService? _player;
  final _subscriptions = <StreamSubscription<dynamic>>[];
  Future<String?> Function()? refresh;
  Future<String?> Function(String)? resolve;
  VoidCallback? onStarted;
  VoidCallback? onCompleted;
  String? _source;
  String? _resolved;
  bool _disposed = false;
  bool _resolving = false;
  int _generation = 0;
  Duration position = Duration.zero;
  Duration duration;
  bool playing = false;
  bool loading = false;
  bool failed = false;
  double speed = 1;
  bool get canChangeSpeed => _player is VariableSpeedPlayback;
  bool get unavailable => _source == null || _source!.isEmpty;

  AudioPlaybackService _ensurePlayer() {
    if (_player case final player?) return player;
    final player = _player = _factory?.call() ?? DeviceAudioPlaybackService();
    void listen<T>(Stream<T> values, ValueChanged<T> update) {
      _subscriptions.add(
        values.listen(
          (value) {
            if (_disposed || player != _player) return;
            update(value);
            if (!_disposed) notifyListeners();
          },
          onError: (Object _, StackTrace stack) {
            if (!_disposed && player == _player) _onError();
          },
        ),
      );
    }

    listen(player.position, (value) => position = value);
    listen(player.duration, (value) => duration = value);
    listen(player.playing, (value) => playing = value);
    listen(player.completed, (_) {
      playing = false;
      position = Duration.zero;
      onCompleted?.call();
    });
    return player;
  }

  void _onError() {
    failed = true;
    playing = false;
    loading = false;
    _resolved = null;
    notifyListeners();
  }

  /// A renewed signed URL for the same recording can arrive while a retry is
  /// resolving it. Only a real identity change should interrupt playback.
  void update(VoiceNoteData note, {required bool sameMessage}) {
    if (_source == note.source) return;
    _source = note.source;
    if (_resolving || (sameMessage && !unavailable && _resolved != null)) {
      return;
    }
    _generation++;
    _resolved = null;
    _release();
    position = Duration.zero;
    duration = note.duration;
    playing = loading = failed = false;
  }

  Future<void> toggle() async {
    if (_disposed || loading || unavailable) return;
    final coordinator = VoicePlaybackCoordinator.shared;
    if (coordinator.callActive) return;
    final retry = failed;
    final generation = _generation;
    loading = true;
    failed = false;
    notifyListeners();
    try {
      if (playing) {
        await _player?.pause();
        return;
      }
      final ticket = coordinator.requestPlayback();
      onStarted?.call();
      if (_disposed) return;
      if (retry && refresh != null) {
        _resolving = true;
        final fresh = await refresh!();
        if (_disposed || generation != _generation) return;
        if (fresh != null && fresh.isNotEmpty) _source = fresh;
      }
      var source = _resolved ?? _source;
      if (source == null) return;
      if (_resolved == null && resolve != null) {
        _resolving = true;
        source = await resolve!(source);
        if (_disposed || generation != _generation) return;
        if (source == null || source.isEmpty) {
          _onError();
          return;
        }
      }
      if (!coordinator.isLatest(ticket)) return;
      _resolved = source;
      final player = _ensurePlayer();
      await coordinator.activate(player);
      if (_disposed ||
          generation != _generation ||
          !coordinator.isLatest(ticket) ||
          !coordinator.isActive(player)) {
        return;
      }
      await player.play(source);
      if (_disposed || generation != _generation) return;
      if (!coordinator.isLatest(ticket) || !coordinator.isActive(player)) {
        await player.pause();
        return;
      }
      if (speed != 1) await _applySpeed(speed);
    } catch (_) {
      if (!_disposed && generation == _generation) _onError();
    } finally {
      if (!_disposed && generation == _generation) {
        loading = false;
        _resolving = false;
        notifyListeners();
      }
    }
  }

  Future<void> cycleSpeed() => _applySpeed(
    speed == 1
        ? 1.5
        : speed == 1.5
        ? 2
        : 1,
  );

  Future<void> _applySpeed(double value) async {
    final player = _player;
    if (player is! VariableSpeedPlayback || _disposed) return;
    try {
      await (player as VariableSpeedPlayback).setSpeed(value);
      if (!_disposed && _player == player) {
        speed = value;
        notifyListeners();
      }
    } catch (_) {
      // Some desktop decoders cannot accelerate. Keep the actual rate.
    }
  }

  Future<void> seek(Duration value) async {
    if (_disposed || VoicePlaybackCoordinator.shared.callActive) return;
    position = value;
    notifyListeners();
    try {
      await _ensurePlayer().seek(value);
    } catch (_) {
      // Seeking is best effort. Preserve the retry for an expired source.
    }
  }

  void _release() {
    final player = _player;
    _player = null;
    if (player != null) VoicePlaybackCoordinator.shared.release(player);
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    _subscriptions.clear();
    if (player != null) unawaited(player.dispose().catchError((Object _) {}));
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _generation++;
    _release();
    super.dispose();
  }
}
