import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart' show Ticker;
import 'package:flutter/services.dart';

import '../../../../config/theme/apple_type.dart';
import '../../../../config/theme/design_tokens.dart';
import '../../../../core/l10n/generated/app_localizations_fr.dart';
import '../../../../core/services/audio_playback_service.dart';
import '../../../../core/services/audio_recording_service.dart';
import '../../../../core/services/chat_sounds.dart';
import '../../../../core/utils/localization_helper.dart';
import '../../../shared/models/conversation_view_data.dart';
import 'voice_capture_gesture.dart';
import 'voice_note_bubble.dart';

/// Holds an unfinished recording until explicitly sent or discarded.
class VoiceRecorderBar extends StatefulWidget {
  const VoiceRecorderBar({
    super.key,
    required this.onSend,
    required this.onCancel,
    this.gesture,
    this.sessionFactory,
    this.previewFactory,
  });

  final void Function(VoiceNoteData note, String filePath) onSend;
  final VoidCallback onCancel;
  final VoiceCaptureGesture? gesture;
  final VoiceRecordingSession Function()? sessionFactory;
  final AudioPlaybackService Function()? previewFactory;

  @override
  State<VoiceRecorderBar> createState() => _VoiceRecorderBarState();
}

class _VoiceRecorderBarState extends State<VoiceRecorderBar>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  static const _sampleInterval = Duration(milliseconds: 80);
  final _waveform = <double>[];
  late final VoiceRecordingSession _session;
  late final Ticker _ticker;
  Timer? _timer;
  Duration _elapsed = Duration.zero;
  DateTime _lastSample = DateTime.now();
  double _fraction = 0;
  bool _ready = false;
  bool _busy = false;
  bool _sampling = false;
  bool _ended = false;
  VoiceNoteData? _preview;

  AppLocalizations get _strings =>
      AppLocalizations.of(context) ?? AppLocalizationsFr();
  bool get _holding => widget.gesture?.value == VoiceHoldState.holding;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.gesture?.addListener(_gestureChanged);
    HapticFeedback.mediumImpact();
    _session = widget.sessionFactory?.call() ?? VoiceRecordingSession();
    _ticker = createTicker((_) {
      final since = DateTime.now().difference(_lastSample).inMicroseconds;
      final next = (since / _sampleInterval.inMicroseconds).clamp(0.0, 1.0);
      if (next != _fraction) setState(() => _fraction = next);
    });
    unawaited(_startRecording());
  }

  Future<void> _startRecording() async {
    try {
      await VoicePlaybackCoordinator.shared.pauseActive();
      if (!mounted || _ended) return;
      await ChatSounds.shared.announceRecording();
      if (!mounted || _ended) return;
      // Permission dialogs can outlive the pointer. Never send on a stale up.
      if (!await _session.start() || !mounted || _ended) return;
      setState(() => _ready = true);
      _setSampling(true);
      _gestureChanged();
    } catch (error) {
      if (!mounted || _ended) return;
      _notifyError(error);
      _cancel();
    }
  }

  void _gestureChanged() {
    if (!mounted || _ended) return;
    switch (widget.gesture?.value) {
      case VoiceHoldState.cancelled:
        _cancel();
      case VoiceHoldState.released:
        if (!_ready) {
          _cancel();
        } else {
          unawaited(_finish(review: false));
        }
      case VoiceHoldState.locked:
      case VoiceHoldState.holding:
        setState(() {});
      case null:
        break;
    }
  }

  void _setSampling(bool enabled) {
    _timer?.cancel();
    if (_ticker.isActive) _ticker.stop();
    if (!enabled) return;
    _lastSample = DateTime.now();
    _ticker.start();
    _timer = Timer.periodic(_sampleInterval, (_) => unawaited(_sample()));
  }

  Future<void> _sample() async {
    if (_sampling || !_ready || _busy || _ended || _session.isPaused) return;
    _sampling = true;
    try {
      final level = await _session.amplitude();
      if (!mounted || _busy || _ended || _session.isPaused) return;
      _lastSample = DateTime.now();
      setState(() {
        _elapsed = _session.elapsed;
        if (_waveform.length >= 1500) _waveform.removeRange(0, 750);
        _waveform.add(level);
      });
    } catch (_) {
      // An amplitude read must not interrupt capture.
    } finally {
      _sampling = false;
    }
  }

  void _notifyError(Object error) {
    final text = switch (error) {
      VoiceRecordingException(cause: VoiceRecordingFailure.permission) =>
        _strings.voiceToolsPermission,
      VoiceRecordingException(cause: VoiceRecordingFailure.tooShort) =>
        _strings.voiceToolsTooShort,
      VoiceRecordingException() => _strings.voiceToolsStopped,
      _ => _strings.voiceToolsFailed,
    };
    ScaffoldMessenger.maybeOf(
      context,
    )?.showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      _cancel();
    }
  }

  void _discard() {
    final path = _preview?.source;
    _preview = null;
    if (path != null) unawaited(deleteTemporaryVoiceRecording(path));
    unawaited(_session.close());
  }

  void _cancel() {
    if (_ended) return;
    _ended = true;
    _setSampling(false);
    _discard();
    ChatSounds.shared.play(ChatSound.recordCancel);
    widget.onCancel();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.gesture?.removeListener(_gestureChanged);
    widget.gesture?.reset();
    _ticker.dispose();
    _timer?.cancel();
    _discard();
    super.dispose();
  }

  Future<void> _togglePause() async {
    if (_busy || !_ready || _ended) return;
    setState(() => _busy = true);
    try {
      if (_session.isPaused) {
        await _session.resume();
      } else {
        await _session.pause();
      }
      if (!mounted || _ended) return;
      _elapsed = _session.elapsed;
      _setSampling(!_session.isPaused);
    } catch (error) {
      if (mounted && !_ended) _notifyError(error);
    } finally {
      if (mounted && !_ended) setState(() => _busy = false);
    }
  }

  Future<void> _finish({required bool review}) async {
    if (_busy || !_ready || _ended) return;
    setState(() => _busy = true);
    _setSampling(false);
    HapticFeedback.lightImpact();
    try {
      var note = _preview;
      if (note == null) {
        final recording = await _session.finish();
        if (!mounted || _ended) {
          await deleteTemporaryVoiceRecording(recording.path);
          return;
        }
        note = VoiceNoteData(
          duration: recording.duration,
          waveform: List.of(_waveform),
          source: recording.path,
        );
        // The encoder must finalize the M4A before the decoder can open it.
        unawaited(_session.close());
      }
      if (review) {
        setState(() {
          _preview = note;
          _busy = false;
        });
        return;
      }
      _ended = true;
      _preview = null;
      widget.onSend(note, note.source!);
    } catch (error) {
      if (!mounted || _ended) return;
      _notifyError(error);
      _cancel();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final strings = _strings;
    final paused = _session.isPaused;
    final preview = _preview;
    final enabled = _ready && !_busy && !_ended;
    return Material(
      color: Colors.transparent,
      child: SafeArea(
        top: false,
        child: Padding(
          // The send button sits where the composer has its own, at the edge.
          padding: const EdgeInsets.fromLTRB(
            DesignTokens.spaceS,
            DesignTokens.spaceXs,
            DesignTokens.spaceXs,
            DesignTokens.spaceXs,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_holding)
                Row(
                  children: [
                    const Icon(
                      CupertinoIcons.chevron_left,
                      size: DesignTokens.iconXs,
                    ),
                    Expanded(
                      child: Text(
                        strings.voiceToolsSlideCancel,
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                    const Icon(CupertinoIcons.lock, size: DesignTokens.iconXs),
                    const SizedBox(width: DesignTokens.spaceXs),
                    Flexible(
                      child: Text(
                        strings.voiceToolsLock,
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                    const Icon(
                      CupertinoIcons.arrow_up,
                      size: DesignTokens.iconXs,
                    ),
                  ],
                ),
              Row(
                children: [
                  IconButton(
                    key: const ValueKey('voice-cancel'),
                    tooltip: strings.voiceToolsDiscard,
                    onPressed: _cancel,
                    icon: Icon(
                      CupertinoIcons.trash,
                      color: colors.error,
                      size: DesignTokens.iconS,
                    ),
                  ),
                  if (preview != null)
                    Expanded(
                      child: VoiceNoteBubble(
                        voice: preview,
                        foreground: colors.onSurface,
                        accent: colors.primary,
                        autoPlay: true,
                        playerFactory: widget.previewFactory,
                      ),
                    )
                  else ...[
                    if (!paused) const _PulsingDot(),
                    const SizedBox(width: DesignTokens.spaceXs),
                    // Not a flexible child: the width it left unused went after
                    // the send button and pushed it away from the edge.
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 56),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          _format(_elapsed),
                          style: theme.textTheme.bodyMedium
                              ?.merge(AppleType.subheadline)
                              .copyWith(
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                        ),
                      ),
                    ),
                    const SizedBox(width: DesignTokens.spaceS),
                    Expanded(
                      child: ClipRect(
                        child: CustomPaint(
                          size: const Size(double.infinity, 24),
                          painter: _LiveWaveformPainter(
                            amplitudes: _waveform,
                            fraction: _fraction,
                            color: colors.primary.withValues(alpha: 0.75),
                          ),
                        ),
                      ),
                    ),
                    if (!_holding && _session.canPause)
                      IconButton(
                        key: ValueKey(paused ? 'voice-resume' : 'voice-pause'),
                        tooltip: paused
                            ? strings.voiceToolsResume
                            : strings.voiceToolsPause,
                        onPressed: enabled ? _togglePause : null,
                        icon: Icon(
                          paused
                              ? CupertinoIcons.mic
                              : CupertinoIcons.pause_fill,
                          color: paused ? colors.error : colors.onSurface,
                        ),
                      ),
                    if (!_holding)
                      IconButton(
                        key: const ValueKey('voice-review'),
                        tooltip: strings.voiceToolsReview,
                        onPressed: enabled ? () => _finish(review: true) : null,
                        icon: const Icon(CupertinoIcons.play_circle),
                      ),
                  ],
                  if (!_holding) ...[
                    // Apart from the play button: listening and sending must
                    // not be mistaken for each other.
                    const SizedBox(width: DesignTokens.spaceL),
                    IconButton(
                      key: const ValueKey('voice-send'),
                      tooltip: strings.voiceToolsSend,
                      onPressed: enabled ? () => _finish(review: false) : null,
                      style: IconButton.styleFrom(
                        backgroundColor: colors.primary,
                        disabledBackgroundColor: colors.primary.withValues(
                          alpha: 0.4,
                        ),
                      ),
                      icon: const Icon(
                        CupertinoIcons.arrow_up,
                        size: DesignTokens.iconS,
                        color: Colors.white,
                      ),
                    ),
                  ] else
                    const Padding(
                      padding: EdgeInsets.all(DesignTokens.spaceM),
                      child: Icon(
                        CupertinoIcons.mic_fill,
                        color: CupertinoColors.systemRed,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  static String _format(Duration d) =>
      '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';
}

/// Point rouge clignotant — le repère universel d'un enregistrement en cours.
class _PulsingDot extends StatefulWidget {
  const _PulsingDot();

  @override
  State<_PulsingDot> createState() => _PulsingDotState();
}

class _PulsingDotState extends State<_PulsingDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 800),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: Tween<double>(begin: 1, end: 0.25).animate(_controller),
      child: Container(
        width: 9,
        height: 9,
        decoration: const BoxDecoration(
          color: CupertinoColors.systemRed,
          shape: BoxShape.circle,
        ),
      ),
    );
  }
}

/// Forme d'onde qui défile pendant la capture : les barres récentes à droite.
class _LiveWaveformPainter extends CustomPainter {
  const _LiveWaveformPainter({
    required this.amplitudes,
    required this.fraction,
    required this.color,
  });

  final List<double> amplitudes;

  /// Avancement entre deux échantillons : décale le tracé d'une fraction de
  /// barre, ce qui rend le défilement continu au lieu de saccadé.
  final double fraction;

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const barWidth = 2.5;
    const gap = 2.0;
    const step = barWidth + gap;
    final capacity = (size.width / step).ceil();
    if (capacity <= 0 || amplitudes.isEmpty) return;

    // Seules les dernières barres tiennent : le tracé défile vers la gauche.
    final visible = amplitudes.length <= capacity
        ? amplitudes
        : amplitudes.sublist(amplitudes.length - capacity);
    final paint = Paint()..color = color;
    // Le décalage sub-pixel qui lisse le mouvement.
    final shift = step * fraction;

    for (var i = 0; i < visible.length; i++) {
      final height = (size.height * visible[i]).clamp(3.0, size.height);
      // Aligné à droite : la barre la plus récente reste au bord.
      final x = size.width - (visible.length - i) * step - shift;
      if (x + barWidth < 0) continue;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, (size.height - height) / 2, barWidth, height),
          const Radius.circular(1.25),
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_LiveWaveformPainter old) =>
      old.amplitudes.length != amplitudes.length ||
      old.fraction != fraction ||
      old.color != color;
}
