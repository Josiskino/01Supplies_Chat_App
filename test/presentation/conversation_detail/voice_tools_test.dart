import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supplies_chat_app/core/l10n/generated/app_localizations.dart';
import 'package:supplies_chat_app/core/services/audio_playback_service.dart';
import 'package:supplies_chat_app/core/services/audio_recording_service.dart';
import 'package:supplies_chat_app/core/services/chat_sounds.dart';
import 'package:supplies_chat_app/presentation/pages/conversation_detail/widgets/voice_capture_gesture.dart';
import 'package:supplies_chat_app/presentation/pages/conversation_detail/widgets/voice_note_bubble.dart';
import 'package:supplies_chat_app/presentation/pages/conversation_detail/widgets/voice_playback_host.dart';
import 'package:supplies_chat_app/presentation/pages/conversation_detail/widgets/voice_recorder_bar.dart';
import 'package:supplies_chat_app/presentation/pages/conversation_detail/widgets/voice_track.dart';
import 'package:supplies_chat_app/presentation/shared/models/conversation_view_data.dart';

import '../../core/services/audio_recording_service_test.dart' show FakeCapture;
import '../../helpers/recorded_sounds.dart';
import 'voice_note_playback_test.dart' show FakePlayback;

class _Capture extends FakeCapture implements PausableVoiceCapture {
  final events = <String>[];
  Completer<void>? block;
  @override
  Future<void> pause() async {
    events.add('pause');
    await block?.future;
  }

  @override
  Future<void> resume() async => events.add('resume');
}

class _Player extends FakePlayback implements VariableSpeedPlayback {
  final speeds = <double>[];
  @override
  Future<void> setSpeed(double value) async => speeds.add(value);
}

VoiceRecordingSession _session(_Capture device) => VoiceRecordingSession(
  device: device,
  minimumDuration: Duration.zero,
  createPath: () async => '/tmp/voice_test.m4a',
  deleteFile: (_) async {},
);

Widget _host(Widget child) => MaterialApp(
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  locale: const Locale('fr'),
  home: Scaffold(body: child),
);

void main() {
  test(
    'a slow download never overtakes the next note or the microphone',
    () async {
      const note = VoiceNoteData(
        duration: Duration.zero,
        waveform: [],
        source: 'url',
      );
      final slow = _Player();
      final fast = _Player();
      final download = Completer<String?>();
      final first = VoiceTrack(note, () => slow)
        ..resolve = (_) => download.future;
      final second = VoiceTrack(note, () => fast);
      addTearDown(first.dispose);
      addTearDown(second.dispose);
      final pending = first.toggle();
      await second.toggle();
      download.complete('cached');
      await pending;
      expect(fast.plays, 1);
      expect(slow.plays, 0);
      final another = Completer<String?>();
      first.resolve = (_) => another.future;
      final waiting = first.toggle();
      await VoicePlaybackCoordinator.shared.pauseActive();
      another.complete('cached-again');
      await waiting;
      expect(slow.plays, 0);
    },
  );

  test('pause and resume are serialized before capture is finalized', () async {
    final device = _Capture()..block = Completer<void>();
    final session = _session(device);
    await session.start();
    final pause = session.pause();
    final resume = session.resume();
    await Future<void>.delayed(Duration.zero);
    expect(device.events, ['pause']);
    final finishing = session.finish();
    expect(device.stops, 0);
    device.block!.complete();
    await Future.wait([pause, resume, finishing]);
    expect(device.events, ['pause', 'resume']);
    expect(device.stops, 1);
    await session.close();
  });

  testWidgets('microphone holds survive replacement of the composer', (
    tester,
  ) async {
    final gesture = VoiceCaptureGesture();
    addTearDown(gesture.dispose);
    final device = _Capture();
    var recording = false;
    var sent = false;
    await tester.pumpWidget(
      _host(
        StatefulBuilder(
          builder: (_, change) {
            return recording
                ? VoiceRecorderBar(
                    gesture: gesture,
                    sessionFactory: () => _session(device),
                    onCancel: () => change(() => recording = false),
                    onSend: (_, _) => sent = true,
                  )
                : Center(
                    child: VoiceMicGesture(
                      gesture: gesture,
                      onRecordVoice: () => change(() => recording = true),
                      child: const Icon(CupertinoIcons.mic),
                    ),
                  );
          },
        ),
      ),
    );
    final pointer = await tester.startGesture(
      tester.getCenter(find.byIcon(CupertinoIcons.mic)),
    );
    await tester.pump(const Duration(milliseconds: 650));
    await tester.pump();
    expect(find.byType(VoiceRecorderBar), findsOneWidget);
    await pointer.moveBy(const Offset(-135, 0));
    await pointer.up();
    await tester.pump();
    await tester.pump();
    expect(recording, isFalse);
    expect(sent, isFalse);
    expect(device.cancels, 1);

    final locked = await tester.startGesture(
      tester.getCenter(find.byIcon(CupertinoIcons.mic)),
    );
    await tester.pump(const Duration(milliseconds: 650));
    await tester.pump();
    await locked.moveBy(const Offset(0, -130));
    await locked.up();
    await tester.pump();
    expect(recording, isTrue);
    expect(sent, isFalse);
    await tester.tap(find.byKey(const ValueKey('voice-send')));
    await tester.pump();
    expect(sent, isTrue);
  });

  testWidgets('the microphone sounds before recording, and when thrown away', (
    tester,
  ) async {
    final sounds = recordSounds();
    final gesture = VoiceCaptureGesture();
    addTearDown(gesture.dispose);
    final device = _Capture();
    await tester.pumpWidget(
      _host(
        VoiceRecorderBar(
          gesture: gesture,
          sessionFactory: () => _session(device),
          onCancel: () {},
          onSend: (_, _) {},
        ),
      ),
    );
    await tester.pump();
    expect(sounds, [ChatSound.recordStart]);
    expect(device.starts, 0, reason: 'the sound is not recorded');
    await tester.pump(const Duration(milliseconds: 150));
    expect(device.starts, 1);
    gesture.value = VoiceHoldState.cancelled;
    await tester.pump();
    expect(sounds, [ChatSound.recordStart, ChatSound.recordCancel]);
  });

  testWidgets('pause, resume, finalize for preview and only send explicitly', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 620);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final device = _Capture();
    final player = _Player();
    final sent = <String>[];
    await tester.pumpWidget(
      _host(
        VoiceRecorderBar(
          sessionFactory: () => _session(device),
          previewFactory: () => player,
          onCancel: () {},
          onSend: (_, path) => sent.add(path),
        ),
      ),
    );
    await tester.pump();
    // At the edge of the bar, where the composer has its own send button.
    expect(
      tester.getRect(find.byKey(const ValueKey('voice-send'))).right,
      greaterThan(320 - 12),
    );
    for (final action in ['pause', 'resume', 'pause', 'review']) {
      await tester.tap(find.byKey(ValueKey('voice-$action')));
      await tester.pump();
    }
    await tester.pump();
    expect(device.events, ['pause', 'resume', 'pause']);
    expect(device.stops, 1);
    expect(player.plays, 1);
    expect(sent, isEmpty);
    await tester.tap(find.byKey(const ValueKey('voice-send')));
    await tester.pump();
    expect(sent, ['/tmp/voice_test.m4a']);
    expect(device.stops, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'rate is applied to the actual player and cycles back to normal',
    (tester) async {
      final player = _Player();
      await tester.pumpWidget(
        _host(
          VoiceNoteBubble(
            voice: const VoiceNoteData(
              duration: Duration(seconds: 8),
              waveform: [.3],
              source: 'a',
            ),
            foreground: Colors.black,
            accent: Colors.blue,
            playerFactory: () => player,
          ),
        ),
      );
      await tester.tap(find.byIcon(CupertinoIcons.play_fill));
      await tester.pump();
      for (final rate in ['1×', '1,5×', '2×']) {
        await tester.tap(find.text(rate));
        await tester.pump();
      }
      expect(player.speeds, [1.5, 2, 1]);
    },
  );

  testWidgets(
    'plays consecutive notes, keeps transport outside the chat and ends on account change',
    (tester) async {
      final sounds = recordSounds();
      final players = [_Player(), _Player()];
      final messages = [
        for (final id in ['1', '2'])
          ChatMessageData(
            id: id,
            text: '',
            timeLabel: '',
            senderName: 'Awa',
            isMine: false,
            voice: VoiceNoteData(
              duration: const Duration(seconds: 8),
              waveform: const [.2],
              source: id,
            ),
          ),
      ];
      Future<void> render(String user, {bool inside = true}) async {
        await tester.pumpWidget(
          _host(
            VoicePlaybackHost(
              accountId: user,
              child: inside
                  ? VoiceThreadPlaylist(
                      conversationId: 'c',
                      messages: messages,
                      resolveSource: (id, source) async => source,
                      child: Column(
                        children: [
                          for (final (i, msg) in messages.indexed)
                            VoiceNoteBubble(
                              messageId: msg.id,
                              voice: msg.voice!,
                              foreground: Colors.black,
                              accent: Colors.blue,
                              playerFactory: () => players[i],
                            ),
                        ],
                      ),
                    )
                  : const SizedBox.expand(),
            ),
          ),
        );
        await tester.pump();
      }

      await render('me');
      await tester.tap(find.byIcon(CupertinoIcons.play_fill).first);
      await tester.pump();
      players.first.completions.add(null);
      await tester.pump();
      await tester.pump();
      expect(players.last.plays, 1);
      expect(sounds, isEmpty, reason: 'another note follows');
      await render('me', inside: false);
      expect(players.last.disposed, isFalse);
      expect(find.byKey(const ValueKey('voice-mini-player')), findsOneWidget);
      await tester.tap(find.byIcon(CupertinoIcons.pause_fill));
      await tester.pump();
      await tester.tap(find.byIcon(CupertinoIcons.play_fill));
      await tester.pump();
      expect(players.last.plays, 2);
      players.last.completions.add(null);
      await tester.pump();
      expect(sounds, [ChatSound.voiceEnd]);
      await render('me');
      await tester.tap(find.byIcon(CupertinoIcons.play_fill).last);
      await tester.pump();
      await render('me', inside: false);
      await render('other', inside: false);
      expect(find.byKey(const ValueKey('voice-mini-player')), findsNothing);
      expect(players.last.disposed, isTrue);
    },
  );
}
