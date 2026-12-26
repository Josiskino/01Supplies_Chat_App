import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supplies_chat_app/core/services/audio_playback_service.dart';
import 'package:supplies_chat_app/core/services/chat_sounds.dart';

import '../../helpers/recorded_sounds.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  var now = DateTime(2026);
  late RecordedSounds output;
  late ChatSounds sounds;

  setUp(() {
    now = DateTime(2026);
    output = RecordedSounds();
    sounds = ChatSounds(clock: () => now);
    addTearDown(sounds.stop);
  });
  void after(int milliseconds) =>
      now = now.add(Duration(milliseconds: milliseconds));

  test('every sound has its file, short enough not to get in the way', () {
    for (final sound in ChatSound.values) {
      final file = File(sound.asset);
      expect(file.existsSync(), isTrue, reason: sound.asset);
      // 16-bit mono at 44.1 kHz.
      expect(file.lengthSync() / 88200, lessThan(0.6), reason: sound.asset);
    }
  });

  test('nothing sounds before the app starts them, nor once turned off', () {
    sounds.play(ChatSound.sent);
    sounds.start(output);
    sounds.enabled = false;
    sounds.play(ChatSound.sent);
    expect(output.played, isEmpty);
    sounds.enabled = true;
    sounds.play(ChatSound.sent);
    expect(output.played, [ChatSound.sent]);
  });

  test('several photos sent together make one sound', () {
    sounds.start(output);
    for (var i = 0; i < 5; i++) {
      sounds.play(ChatSound.sent);
      after(20);
    }
    expect(output.played, [ChatSound.sent]);
    after(500);
    sounds.play(ChatSound.sent);
    expect(output.played, hasLength(2));
  });

  test('a message noticed twice is announced once', () {
    sounds.start(output);
    sounds.play(ChatSound.received);
    after(50);
    sounds.play(ChatSound.notice);
    expect(output.played, [ChatSound.received]);
  });

  test('a call is never disturbed', () async {
    sounds.start(output);
    await VoicePlaybackCoordinator.shared.setCallActive(true);
    addTearDown(() => VoicePlaybackCoordinator.shared.setCallActive(false));
    sounds.play(ChatSound.notice);
    expect(output.played, isEmpty);
  });

  testWidgets('silent in the background, and for what arrived meanwhile', (
    tester,
  ) async {
    void go(List<AppLifecycleState> states) =>
        states.forEach(tester.binding.handleAppLifecycleStateChanged);
    go([AppLifecycleState.resumed]);
    sounds.start(output);
    go([AppLifecycleState.inactive, AppLifecycleState.hidden]);
    sounds.play(ChatSound.received);
    expect(output.played, isEmpty);
    go([AppLifecycleState.inactive, AppLifecycleState.resumed]);
    sounds.play(ChatSound.received);
    expect(output.played, isEmpty);
    // What the user does is heard at once.
    sounds.play(ChatSound.sent);
    after(3500);
    sounds.play(ChatSound.received);
    expect(output.played, [ChatSound.sent, ChatSound.received]);
  });

  testWidgets('the recording waits for its own sound, not for a silent one', (
    tester,
  ) async {
    var ready = 0;
    sounds.announceRecording().then((_) => ready++);
    await tester.pump();
    expect(ready, 1);
    sounds.start(output);
    sounds.announceRecording().then((_) => ready++);
    await tester.pump(const Duration(milliseconds: 100));
    expect(output.played, [ChatSound.recordStart]);
    expect(ready, 1);
    await tester.pump(const Duration(milliseconds: 50));
    expect(ready, 2);
  });

  testWidgets('the phone receives the names and files it has to play', (
    tester,
  ) async {
    final calls = <MethodCall>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(MobileChatSoundOutput.channel, (
      call,
    ) async {
      calls.add(call);
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(
        MobileChatSoundOutput.channel,
        null,
      ),
    );
    sounds.start(MobileChatSoundOutput());
    sounds.play(ChatSound.voiceSent);
    await tester.pump();
    expect(calls.map((c) => c.method), ['prepare', 'play']);
    expect(
      calls.first.arguments,
      containsPair('voice_sent', 'assets/sounds/voice_sent.wav'),
    );
    expect(calls.last.arguments, 'voice_sent');
  });

  test('a phone that cannot play them changes nothing else', () async {
    sounds.start(BrokenSounds());
    sounds.play(ChatSound.sent);
    await Future<void>.delayed(Duration.zero);
  });
}
