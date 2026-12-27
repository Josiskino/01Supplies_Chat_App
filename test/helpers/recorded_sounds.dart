import 'package:flutter_test/flutter_test.dart';
import 'package:supplies_chat_app/core/services/chat_sounds.dart';

/// Notes the sounds instead of playing them.
class RecordedSounds implements ChatSoundOutput {
  final played = <ChatSound>[];

  @override
  Future<void> prepare() async {}

  @override
  Future<void> play(ChatSound sound) async => played.add(sound);
}

class BrokenSounds implements ChatSoundOutput {
  @override
  Future<void> prepare() => throw StateError('no audio');

  @override
  Future<void> play(ChatSound sound) => throw StateError('no audio');
}

/// Turns on the sounds of the app for one test.
List<ChatSound> recordSounds() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final output = RecordedSounds();
  ChatSounds.shared.start(output);
  addTearDown(ChatSounds.shared.stop);
  return output.played;
}
