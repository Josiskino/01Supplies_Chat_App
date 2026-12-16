import 'dart:async';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform;

import '../../../../config/theme/apple_type.dart';
import '../../../../config/theme/design_tokens.dart';
import '../../../../core/l10n/generated/app_localizations_fr.dart';
import '../../../../core/services/audio_playback_service.dart';
import '../../../../core/utils/localization_helper.dart';
import '../../../shared/models/conversation_view_data.dart';
import 'seekable_voice_waveform.dart';
import 'voice_playback_host.dart';
import 'voice_track.dart';
import 'voice_transcript.dart';

class VoiceNoteBubble extends StatefulWidget {
  const VoiceNoteBubble({
    super.key,
    required this.voice,
    required this.foreground,
    required this.accent,
    this.playerFactory,
    this.autoPlay = false,
    this.messageId,
    this.refreshSource,
    this.resolveSource,
  });
  final VoiceNoteData voice;
  final bool autoPlay;
  final String? messageId;
  final Color foreground;
  final Color accent;
  final AudioPlaybackService Function()? playerFactory;

  /// Re-signs a remote attachment after an explicit retry, when available.
  final Future<String?> Function()? refreshSource;
  final Future<String?> Function(String source)? resolveSource;
  @override
  State<VoiceNoteBubble> createState() => _VoiceNoteBubbleState();
}

class _VoiceNoteBubbleState extends State<VoiceNoteBubble> {
  VoiceTrack? _track;
  VoicePlaybackPool? _pool;
  String? _thread;
  String? _message;
  Duration? _scrubPosition;

  @override
  void initState() {
    super.initState();
    if (widget.autoPlay) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_track!.toggle());
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _bind(
      VoiceThreadPlaylist.poolOf(context),
      VoiceThreadPlaylist.idOf(context),
    );
  }

  @override
  void didUpdateWidget(VoiceNoteBubble oldWidget) {
    super.didUpdateWidget(oldWidget);
    _bind(_pool, _thread);
  }

  void _bind(VoicePlaybackPool? pool, String? thread) {
    final message = widget.messageId;
    if (_track == null ||
        _pool != pool ||
        _thread != thread ||
        _message != message) {
      _detach();
      _pool = pool;
      _thread = thread;
      _message = message;
      _track = pool != null && thread != null && message != null
          ? pool.attach(thread, message, widget.voice, widget.playerFactory)
          : VoiceTrack(widget.voice, widget.playerFactory);
      _scrubPosition = null;
    }
    final track = _track!;
    track.update(widget.voice, sameMessage: message != null);
    track.refresh = widget.refreshSource;
    track.resolve = widget.resolveSource;
  }

  void _detach() {
    if (_pool != null && _thread != null && _message != null) {
      _pool!.detach(_thread!, _message!);
    } else {
      _track?.dispose();
    }
  }

  @override
  void dispose() {
    _detach();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final track = _track!;
    final strings = AppLocalizations.of(context) ?? AppLocalizationsFr();
    final controls = ListenableBuilder(
      listenable: track,
      builder: (_, _) {
        final label = track.unavailable
            ? strings.voiceToolsUnavailable
            : track.failed
            ? strings.voiceToolsRetry
            : track.playing
            ? strings.voiceToolsPauseAudio
            : strings.voiceToolsPlayAudio;
        final scrub = _scrubPosition;
        return Row(
          mainAxisSize: MainAxisSize.max,
          children: [
            Tooltip(
              message: label,
              child: IconButton(
                constraints: const BoxConstraints.tightFor(
                  width: 40,
                  height: 40,
                ),
                padding: EdgeInsets.zero,
                visualDensity: VisualDensity.compact,
                onPressed: track.unavailable || track.loading
                    ? null
                    : track.toggle,
                icon: track.loading
                    ? SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: widget.foreground,
                        ),
                      )
                    : Icon(
                        track.failed
                            ? CupertinoIcons.arrow_clockwise
                            : track.playing
                            ? CupertinoIcons.pause_fill
                            : CupertinoIcons.play_fill,
                        size: 26,
                        color: widget.foreground,
                      ),
              ),
            ),
            const SizedBox(width: DesignTokens.spaceS),
            Expanded(
              child: SeekableVoiceWaveform(
                key: const ValueKey('voice-waveform'),
                amplitudes: widget.voice.waveform,
                position: track.position,
                duration: track.duration,
                played: widget.accent,
                pending: widget.foreground.withValues(alpha: 0.35),
                enabled: !track.unavailable,
                hitHeight: 40,
                semanticsLabel: strings.voiceNotePosition,
                onScrub: (position) =>
                    setState(() => _scrubPosition = position),
                onSeek: track.seek,
              ),
            ),
            const SizedBox(width: DesignTokens.spaceS),
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: scrub != null ? 96 : 50),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  scrub != null
                      ? '${voiceTime(scrub)} / ${voiceTime(track.duration)}'
                      : voiceTime(
                          track.playing || track.position > Duration.zero
                              ? track.position
                              : track.duration,
                        ),
                  style: Theme.of(context).textTheme.labelSmall
                      ?.merge(AppleType.caption1)
                      .copyWith(
                        color: widget.foreground.withValues(alpha: 0.75),
                      ),
                ),
              ),
            ),
            if (scrub == null &&
                track.canChangeSpeed &&
                !track.failed &&
                !widget.autoPlay &&
                (track.playing ||
                    track.position > Duration.zero ||
                    track.speed != 1))
              VoiceRateButton(track: track, foreground: widget.foreground),
          ],
        );
      },
    );
    final id = widget.messageId;
    if ((defaultTargetPlatform != TargetPlatform.iOS &&
            defaultTargetPlatform != TargetPlatform.android) ||
        id == null ||
        widget.resolveSource == null ||
        track.unavailable) {
      return controls;
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        controls,
        VoiceTranscript(
          key: ObjectKey(track),
          resolve: () => widget.resolveSource!(widget.voice.source!),
          foreground: widget.foreground,
        ),
      ],
    );
  }
}
