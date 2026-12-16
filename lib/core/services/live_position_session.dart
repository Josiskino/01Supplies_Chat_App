import 'dart:async';
import 'dart:math' as math;

import '../utils/chat_location_message.dart';
import 'current_location_service.dart';

/// One confirmed location message, edited in place. Never enqueue a series of
/// new messages or post a pending GPS result after the user has stopped.
class LivePositionSession {
  LivePositionSession({
    required this.service,
    required this.canShare,
    required this.update,
    required this.onStop,
    required ChatLocation initial,
    this.interval = const Duration(seconds: 20),
    this.duration = const Duration(minutes: 15),
  }) : _last = initial;

  final CurrentLocationService service;
  final bool Function() canShare;
  final Future<bool> Function(ChatLocation) update;
  final void Function(bool failed) onStop;
  final Duration interval;
  final Duration duration;
  ChatLocation _last;
  Timer? _poll, _expiry;
  bool _busy = false;
  bool _closed = false;

  void start() {
    if (_closed || _poll != null) return;
    _expiry = Timer(duration, stop);
    _poll = Timer.periodic(interval, (_) => _tick());
  }

  Future<void> _tick() async {
    if (_closed || _busy) return;
    if (!canShare()) return stop();
    _busy = true;
    try {
      final result = await service.locate();
      if (_closed) return;
      if (!canShare()) return stop();
      if (result is! LocationFound) return stop(failed: true);
      final p = result.location;
      final dy = (p.latitude - _last.latitude) * 111320;
      final dx =
          (p.longitude - _last.longitude) *
          111320 *
          math.cos(p.latitude * math.pi / 180);
      if (math.sqrt(dx * dx + dy * dy) < math.max(15, result.accuracyMeters)) {
        return;
      }
      if (!await update(p)) return stop(failed: true);
      _last = p;
    } catch (_) {
      stop(failed: true);
    } finally {
      _busy = false;
    }
  }

  void stop({bool failed = false}) {
    if (_closed) return;
    _closed = true;
    _poll?.cancel();
    _expiry?.cancel();
    onStop(failed);
  }
}
