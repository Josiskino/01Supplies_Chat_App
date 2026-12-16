import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supplies_chat_app/core/providers/messaging/inbox_tools_provider.dart';
import 'package:supplies_chat_app/core/providers/messaging/message_provider.dart';
import 'package:supplies_chat_app/core/services/push_background_handler.dart';
import 'package:supplies_chat_app/core/services/push_message.dart';
import 'package:supplies_chat_app/domain/entity/messaging/conversation_list_entry.dart';

import '../services/push_notification_service_test.dart'
    show FakeDisplay, MemoryStore;

ProviderContainer _session(String owner) {
  final container = ProviderContainer(
    overrides: [currentUserIdProvider.overrideWithValue(owner)],
  );
  addTearDown(container.dispose);
  return container;
}

ConversationListEntry _entry(int day) => ConversationListEntry(
  conversationId: 'one',
  title: 'Ama',
  preview: 'Hello',
  date: DateTime.utc(2026, 2, day),
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test(
    'concurrent changes survive reload and stay private to one agent',
    () async {
      final tools = _session('a').read(inboxToolsProvider.notifier);
      expect(
        await Future.wait([
          tools.setMuted(['one'], true),
          tools.setArchived(['two'], true),
          tools.setUnread(['one', 'two'], true),
        ]),
        everyElement(isTrue),
      );
      final restored = _session('a');
      await restored.read(inboxToolsProvider.notifier).ready;
      final state = restored.read(inboxToolsProvider);
      expect(state.muted, {'one'});
      expect(
        await restored.read(inboxToolsProvider.notifier).allowsBanner('one'),
        isFalse,
      );
      expect(
        await restored.read(inboxToolsProvider.notifier).allowsBanner('two'),
        isTrue,
      );
      expect(state.archived, {'two'});
      expect(state.unread, {'one', 'two'});
      final other = _session('b');
      await other.read(inboxToolsProvider.notifier).ready;
      expect(other.read(inboxToolsProvider).muted, isEmpty);
      expect(other.read(inboxToolsProvider).archived, isEmpty);
      expect(other.read(inboxToolsProvider).unread, isEmpty);
    },
  );

  test(
    'removal hides only the previous activity and clears stale flags',
    () async {
      final container = _session('a');
      final tools = container.read(inboxToolsProvider.notifier);
      await tools.setArchived(['one', 'two'], true);
      await tools.setUnread(['one'], true);
      await tools.setMuted(['one'], true);
      expect(await tools.remove([_entry(1)]), isTrue);
      final state = container.read(inboxToolsProvider);
      expect(state.isHidden(_entry(1)), isTrue);
      expect(state.isHidden(_entry(2)), isFalse);
      expect(state.archived, {'two'});
      expect(state.unread, isEmpty);
      expect(state.muted, isEmpty);
    },
  );

  test(
    'background notifications honor account-specific conversation mute',
    () async {
      final tools = _session('a').read(inboxToolsProvider.notifier);
      await tools.setMuted(['one'], true);
      final display = FakeDisplay();
      final store = MemoryStore()..account = 'a';
      Future<bool> deliver(String id) => displayBackgroundPush(
        PushMessage({'type': 'message.new', 'conversationId': id}),
        sessionStore: store,
        notifications: display,
      );
      expect(await deliver('one'), isFalse);
      expect(await deliver('two'), isTrue);
      store.account = 'b';
      expect(await deliver('one'), isTrue);
      store.account = 'a';
      await tools.setMuted(['one'], false);
      expect(await deliver('one'), isTrue);
    },
  );
}
