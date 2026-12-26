import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../../../config/theme/design_tokens.dart';
import '../../../../core/l10n/generated/app_localizations_fr.dart';
import '../../../../core/services/audio_playback_service.dart';
import '../../../../core/services/chat_sounds.dart';
import '../../../../core/utils/localization_helper.dart';
import '../../../shared/models/conversation_view_data.dart';
import 'voice_track.dart';

/// An account-scoped transport. Its lifetime exceeds that of a conversation
/// route so navigating back to the inbox does not interrupt the current note.
class VoicePlaybackHost extends StatefulWidget {
  const VoicePlaybackHost({
    super.key,
    required this.accountId,
    required this.child,
  });
  final String? accountId;
  final Widget child;

  @override
  State<VoicePlaybackHost> createState() => _VoicePlaybackHostState();
}

class _VoicePlaybackHostState extends State<VoicePlaybackHost> {
  VoicePlaybackPool _pool = VoicePlaybackPool();

  @override
  void didUpdateWidget(VoicePlaybackHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.accountId != widget.accountId) {
      _pool.dispose();
      _pool = VoicePlaybackPool();
    }
  }

  @override
  void dispose() {
    _pool.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _VoiceHostScope(
    pool: _pool,
    child: ValueListenableBuilder<VoiceTrack?>(
      valueListenable: _pool.floating,
      child: widget.child,
      builder: (context, track, child) => Column(
        children: [
          if (track != null)
            _VoiceMiniPlayer(
              key: const ValueKey('voice-mini-player'),
              track: track,
              close: _pool.dismiss,
            ),
          Expanded(
            child: MediaQuery.removePadding(
              context: context,
              removeTop: track != null,
              child: child!,
            ),
          ),
        ],
      ),
    ),
  );
}

class _VoiceHostScope extends InheritedWidget {
  const _VoiceHostScope({required this.pool, required super.child});
  final VoicePlaybackPool pool;
  @override
  bool updateShouldNotify(_VoiceHostScope oldWidget) => pool != oldWidget.pool;
}

/// Registers only the current ordered thread. Playback stops at text, a deleted
/// note, an unavailable file or the end of the thread.
class VoiceThreadPlaylist extends StatefulWidget {
  const VoiceThreadPlaylist({
    super.key,
    required this.conversationId,
    required this.messages,
    required this.resolveSource,
    required this.child,
  });

  final String conversationId;
  final List<ChatMessageData> messages;
  final Future<String?> Function(String id, String source) resolveSource;
  final Widget child;

  static VoicePlaybackPool? poolOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_VoiceHostScope>()?.pool;

  static String? idOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_ThreadScope>()?.id;

  @override
  State<VoiceThreadPlaylist> createState() => _VoiceThreadPlaylistState();
}

class _VoiceThreadPlaylistState extends State<VoiceThreadPlaylist> {
  VoicePlaybackPool? _pool;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _unregister();
    _pool = VoiceThreadPlaylist.poolOf(context);
    _pool?._threads[widget.conversationId] = this;
  }

  @override
  void didUpdateWidget(VoiceThreadPlaylist oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.conversationId != oldWidget.conversationId) {
      _unregister();
      _pool?._threads[widget.conversationId] = this;
    }
  }

  void _unregister() =>
      _pool?._threads.removeWhere((_, owner) => identical(owner, this));

  @override
  void dispose() {
    _unregister();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      _ThreadScope(id: widget.conversationId, child: widget.child);
}

class _ThreadScope extends InheritedWidget {
  const _ThreadScope({required this.id, required super.child});
  final String id;
  @override
  bool updateShouldNotify(_ThreadScope oldWidget) => oldWidget.id != id;
}

typedef _TrackId = (String, String);

/// One decoder per interacted note. Empty cells never allocate a decoder.
/// Only the active transport can outlive its cell.
class VoicePlaybackPool {
  final _threads = <String, _VoiceThreadPlaylistState>{};
  final _tracks = <_TrackId, VoiceTrack>{};
  final _users = <_TrackId, int>{};
  final floating = ValueNotifier<VoiceTrack?>(null);
  _TrackId? _active;
  bool _disposed = false;
  bool _scheduled = false;

  VoiceTrack attach(
    String thread,
    String id,
    VoiceNoteData note,
    AudioPlaybackService Function()? factory,
  ) {
    final key = (thread, id);
    _users[key] = (_users[key] ?? 0) + 1;
    if (_active == key) _scheduleFloating();
    return _get(key, note, factory);
  }

  VoiceTrack _get(
    _TrackId key,
    VoiceNoteData note,
    AudioPlaybackService Function()? factory,
  ) {
    return _tracks.putIfAbsent(
      key,
      () => VoiceTrack(note, factory)
        ..onStarted = (() => _activate(key))
        ..onCompleted = () => _complete(key),
    );
  }

  void detach(String thread, String id) {
    if (_disposed) return;
    final key = (thread, id);
    final remaining = (_users[key] ?? 1) - 1;
    if (remaining > 0) {
      _users[key] = remaining;
      return;
    }
    _users.remove(key);
    final track = _tracks[key];
    if (_active == key && track != null && !track.failed && !track.loading) {
      // Never retain a route's BuildContext or call its disposed provider.
      track.resolve = null;
      track.refresh = null;
      _scheduleFloating();
    } else {
      if (_active == key) _active = null;
      _tracks.remove(key)?.dispose();
    }
  }

  void _activate(_TrackId key) {
    final previous = _active;
    _active = key;
    if (previous != null && previous != key && !_users.containsKey(previous)) {
      _tracks.remove(previous)?.dispose();
    }
    _scheduleFloating();
  }

  void _complete(_TrackId key) {
    if (_disposed || _active != key) return;
    final previousSpeed = _tracks[key]?.speed ?? 1;
    _active = null;
    if (!_users.containsKey(key)) _tracks.remove(key)?.dispose();
    _scheduleFloating();
    if (!_playNext(key, previousSpeed)) {
      ChatSounds.shared.play(ChatSound.voiceEnd);
    }
  }

  /// Goes on with the voice note that directly follows, if any.
  bool _playNext(_TrackId key, double previousSpeed) {
    final thread = _threads[key.$1];
    if (thread == null || !thread.mounted) return false;
    final messages = thread.widget.messages;
    final index = messages.indexWhere((m) => m.id == key.$2);
    if (index < 0 || index + 1 >= messages.length) return false;
    final next = messages[index + 1];
    final note = next.voice;
    if (note == null ||
        note.source?.isNotEmpty != true ||
        next.status == MessageStatus.failed ||
        next.status == MessageStatus.sending) {
      return false;
    }
    final nextKey = (key.$1, next.id);
    final track = _get(nextKey, note, null);
    track.resolve ??= (source) => thread.widget.resolveSource(next.id, source);
    track.speed = previousSpeed;
    if (!track.playing && !track.loading) unawaited(track.toggle());
    return true;
  }

  // Cells can appear or disappear while a sliver is laying out. Updating the
  // app-level transport must wait until every cell has been reconciled.
  void _scheduleFloating() {
    if (_scheduled || _disposed) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_disposed) return;
      _scheduled = false;
      final active = _active;
      floating.value = active == null || _users.containsKey(active)
          ? null
          : _tracks[active];
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void dismiss() {
    final active = _active;
    _active = null;
    floating.value = null;
    if (active != null && !_users.containsKey(active)) {
      _tracks.remove(active)?.dispose();
    }
  }

  void dispose() {
    _disposed = true;
    floating.dispose();
    for (final track in _tracks.values) {
      track.dispose();
    }
    _tracks.clear();
    _users.clear();
    _threads.clear();
  }
}

class _VoiceMiniPlayer extends StatelessWidget {
  const _VoiceMiniPlayer({super.key, required this.track, required this.close});
  final VoiceTrack track;
  final VoidCallback close;

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context) ?? AppLocalizationsFr();
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.surfaceContainerHigh,
      child: SafeArea(
        bottom: false,
        child: ListenableBuilder(
          listenable: track,
          builder: (_, _) {
            final duration = track.duration.inMilliseconds;
            final progress = duration == 0
                ? 0.0
                : (track.position.inMilliseconds / duration).clamp(0.0, 1.0);
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    IconButton(
                      onPressed: track.loading ? null : track.toggle,
                      icon: Icon(
                        track.playing
                            ? CupertinoIcons.pause_fill
                            : CupertinoIcons.play_fill,
                        semanticLabel: track.playing
                            ? strings.voiceToolsPauseAudio
                            : strings.voiceToolsPlayAudio,
                        color: colors.primary,
                        size: DesignTokens.iconS,
                      ),
                    ),
                    Expanded(
                      child: Text(
                        strings.voiceToolsNote,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Text(
                      voiceTime(track.position),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    if (track.canChangeSpeed)
                      VoiceRateButton(track: track, foreground: colors.primary),
                    IconButton(
                      onPressed: close,
                      icon: Icon(
                        CupertinoIcons.xmark,
                        semanticLabel: strings.voiceToolsStop,
                        size: DesignTokens.iconS,
                      ),
                    ),
                  ],
                ),
                LinearProgressIndicator(minHeight: 2, value: progress),
              ],
            );
          },
        ),
      ),
    );
  }
}

String voiceTime(Duration d) =>
    '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

class VoiceRateButton extends StatelessWidget {
  const VoiceRateButton({
    super.key,
    required this.track,
    required this.foreground,
  });
  final VoiceTrack track;
  final Color foreground;
  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context) ?? AppLocalizationsFr();
    final label = switch (track.speed) {
      1.5 => strings.voiceToolsSpeedOneHalf,
      2 => strings.voiceToolsSpeedDouble,
      _ => strings.voiceToolsSpeedNormal,
    };
    return Semantics(
      button: true,
      label: strings.voiceToolsSpeed,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: track.cycleSpeed,
        child: SizedBox(
          height: 40,
          width: 42,
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: foreground,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
