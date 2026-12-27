import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../../core/utils/localization_helper.dart';

enum VoiceHoldState { locked, holding, cancelled, released }

/// Bound to one thread. The composer is removed when the recording starts,
/// so the ongoing pointer belongs to this controller until it is released.
class VoiceCaptureGesture extends ValueNotifier<VoiceHoldState> {
  VoiceCaptureGesture() : super(VoiceHoldState.locked);

  int? _pointer;
  Offset _origin = Offset.zero;

  void _start(int pointer, Offset origin) {
    reset();
    _pointer = pointer;
    _origin = origin;
    GestureBinding.instance.pointerRouter.addRoute(pointer, _route);
    value = VoiceHoldState.holding;
  }

  void _route(PointerEvent event) {
    if (event is PointerCancelEvent) {
      _end(VoiceHoldState.cancelled);
    } else if (event is PointerUpEvent) {
      _end(VoiceHoldState.released);
    } else if (event is PointerMoveEvent) {
      final delta = event.position - _origin;
      if (delta.dx <= -80 && delta.dx <= delta.dy) {
        _end(VoiceHoldState.cancelled);
      } else if (delta.dy <= -64) {
        HapticFeedback.selectionClick();
        _end(VoiceHoldState.locked);
      }
    }
  }

  void _end(VoiceHoldState next) {
    final pointer = _pointer;
    if (pointer != null) {
      GestureBinding.instance.pointerRouter.removeRoute(pointer, _route);
      _pointer = null;
    }
    value = next;
  }

  void reset() => _end(VoiceHoldState.locked);

  @override
  void dispose() {
    reset();
    super.dispose();
  }
}

class VoiceMicGesture extends StatefulWidget {
  const VoiceMicGesture({
    super.key,
    required this.gesture,
    required this.onRecordVoice,
    required this.child,
  });

  final VoiceCaptureGesture? gesture;
  final VoidCallback? onRecordVoice;
  final Widget child;

  @override
  State<VoiceMicGesture> createState() => _VoiceMicGestureState();
}

class _VoiceMicGestureState extends State<VoiceMicGesture> {
  int? _pointer;

  @override
  Widget build(BuildContext context) {
    final start = widget.onRecordVoice;
    final gesture = widget.gesture;
    return Semantics(
      button: true,
      label: AppLocalizations.of(context)?.voiceToolsRecord,
      child: Listener(
        onPointerDown: (event) => _pointer ??= event.pointer,
        onPointerCancel: (event) {
          if (_pointer == event.pointer) _pointer = null;
        },
        onPointerUp: (event) {
          if (_pointer == event.pointer) _pointer = null;
        },
        child: GestureDetector(
          onTap: start == null
              ? null
              : () {
                  gesture?.reset();
                  start();
                },
          onLongPressStart: start == null || gesture == null
              ? null
              : (details) {
                  if (_pointer case final pointer?) {
                    gesture._start(pointer, details.globalPosition);
                    start();
                  }
                },
          behavior: HitTestBehavior.opaque,
          child: widget.child,
        ),
      ),
    );
  }
}
