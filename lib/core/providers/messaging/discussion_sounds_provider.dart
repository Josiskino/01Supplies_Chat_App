import 'dart:async';

import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../services/chat_sounds.dart';
import '../../utils/preferences.dart';

part 'discussion_sounds_provider.g.dart';

/// Whether discussions make sounds. On by default; the setting is per device.
@Riverpod(keepAlive: true)
class DiscussionSounds extends _$DiscussionSounds {
  static const storageKey = 'discussion_sounds';

  @override
  bool build() {
    unawaited(_restore());
    return true;
  }

  Future<void> _restore() async {
    final stored = await SharedPreferencesHelper.getBoolValue(storageKey);
    if (!ref.mounted || stored == null) return;
    state = ChatSounds.shared.enabled = stored;
  }

  Future<void> set(bool value) async {
    state = ChatSounds.shared.enabled = value;
    // Turning them on lets one be heard.
    ChatSounds.shared.play(ChatSound.received);
    await SharedPreferencesHelper.setBoolValue(storageKey, value);
  }
}
