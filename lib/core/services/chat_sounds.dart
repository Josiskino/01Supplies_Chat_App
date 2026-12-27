import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../utils/app_logger.dart';
import 'audio_playback_service.dart';

/// The short sounds of a discussion. Drawn by `tool/generate_sounds.py`.
enum ChatSound {
  /// A message leaves.
  sent('sent'),

  /// A message arrives in the discussion on screen.
  received('received'),

  /// A message arrives in another discussion while the app is open.
  notice('notice'),

  /// The microphone is about to record.
  recordStart('record_start'),

  /// A voice note leaves.
  voiceSent('voice_sent'),

  /// A voice note is thrown away.
  recordCancel('record_cancel'),

  /// A message did not leave.
  failed('failed'),

  /// A voice note has been heard to the end.
  voiceEnd('voice_end'),

  /// A reaction is placed on a message.
  reaction('reaction');

  const ChatSound(this.file);
  final String file;
  String get asset => 'assets/sounds/$file.wav';

  bool get _arrival => this == received || this == notice;
}

/// Where the sounds come out.
abstract interface class ChatSoundOutput {
  Future<void> prepare();
  Future<void> play(ChatSound sound);
}

/// Plays the sounds of the discussions.
///
/// Silent until [start], so that nothing but the running app makes noise.
/// Callers never wait for a sound nor handle its failure: a message leaves
/// whether or not it was heard.
class ChatSounds {
  ChatSounds({DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  static final shared = ChatSounds();

  /// Several photos or forwards sent together make one sound.
  static const _burst = Duration(milliseconds: 400);

  /// Coming back to the app shows what arrived meanwhile. The notifications
  /// already rang for it.
  static const _afterResume = Duration(seconds: 3);

  /// The sound of the microphone ends before the recording begins, or it
  /// would be heard in the voice note.
  static const _beforeRecording = Duration(milliseconds: 140);

  final DateTime Function() _clock;
  final _last = <ChatSound, DateTime>{};
  ChatSoundOutput? _output;
  AppLifecycleListener? _lifecycle;
  bool _background = false;
  DateTime? _resumedAt;

  /// The choice made in the settings.
  bool enabled = true;

  void start([ChatSoundOutput? output]) {
    if (_output != null) return;
    final created = _output = output ?? _deviceOutput();
    // A computer keeps its discussions open behind other windows, where a
    // sound is precisely what tells a message arrived.
    if (created is! DesktopChatSoundOutput) {
      _lifecycle = AppLifecycleListener(
        onHide: () => _background = true,
        onShow: () {
          _background = false;
          _resumedAt = _clock();
        },
      );
    }
    unawaited(_guard(created.prepare));
  }

  void stop() {
    _lifecycle?.dispose();
    _lifecycle = null;
    _output = null;
    _background = false;
    _resumedAt = null;
    _last.clear();
    enabled = true;
  }

  void play(ChatSound sound) => _play(sound);

  /// Announces the recording and waits for the sound to be over.
  Future<void> announceRecording() async {
    if (_play(ChatSound.recordStart)) {
      await Future<void>.delayed(_beforeRecording);
    }
  }

  bool _play(ChatSound sound) {
    final output = _output;
    if (output == null || !enabled || _background) return false;
    // Nothing is mixed into a call.
    if (VoicePlaybackCoordinator.shared.callActive) return false;
    final now = _clock();
    bool within(DateTime? moment, Duration span) =>
        moment != null && now.difference(moment).abs() < span;
    if (sound._arrival && within(_resumedAt, _afterResume)) return false;
    // One message is announced once, wherever it is noticed first.
    final same = sound._arrival
        ? const [ChatSound.received, ChatSound.notice]
        : [sound];
    if (same.any((other) => within(_last[other], _burst))) return false;
    _last[sound] = now;
    unawaited(_guard(() => output.play(sound)));
    return true;
  }

  Future<void> _guard(Future<void> Function() action) async {
    try {
      await action();
    } catch (error) {
      AppLogger().warning('Sound unavailable: $error', feature: 'Sounds');
    }
  }

  static ChatSoundOutput _deviceOutput() => switch (defaultTargetPlatform) {
    TargetPlatform.android || TargetPlatform.iOS => MobileChatSoundOutput(),
    _ => DesktopChatSoundOutput(),
  };
}

/// Android and iOS play them natively, as interface sounds: they follow the
/// silent mode, leave the music playing, and never touch the audio session
/// that recordings, voice notes and calls share.
class MobileChatSoundOutput implements ChatSoundOutput {
  static const channel = MethodChannel('com.zeroonesupplies.chat/sounds');

  @override
  Future<void> prepare() => channel.invokeMethod<void>('prepare', {
    for (final sound in ChatSound.values) sound.file: sound.asset,
  });

  @override
  Future<void> play(ChatSound sound) =>
      channel.invokeMethod<void>('play', sound.file);
}

class DesktopChatSoundOutput implements ChatSoundOutput {
  final _players = <ChatSound, AudioPlayer>{};

  @override
  Future<void> prepare() async {}

  @override
  Future<void> play(ChatSound sound) async {
    final player = _players[sound] ??= AudioPlayer(
      playerId: '01chat-sound-${sound.file}',
    );
    await player.setReleaseMode(ReleaseMode.stop);
    await player.stop();
    await player.play(AssetSource('sounds/${sound.file}.wav'));
  }
}
