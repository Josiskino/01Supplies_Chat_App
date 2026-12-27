import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:supplies_chat_app/core/providers/messaging/thread_prefetch.dart';
import 'package:supplies_chat_app/core/providers/messaging/thread_snapshot_store.dart';
import 'package:supplies_chat_app/domain/entity/messaging/conversation_list_entry.dart';
import 'package:supplies_chat_app/domain/entity/messaging/message_entity.dart';

MessageEntity _message(String id, String conversation, {int minute = 0}) =>
    MessageEntity(
      id: id,
      conversationId: conversation,
      senderId: 'peer',
      content: 'Hello',
      type: MessageType.text,
      delivery: MessageDelivery.sent,
      sentAt: DateTime.utc(2026, 12, 22).add(Duration(minutes: minute)),
    );

ConversationListEntry _entry(String id, {int day = 1}) => ConversationListEntry(
  conversationId: id,
  title: id,
  preview: '',
  date: DateTime.utc(2026, 12, day),
);

void main() {
  late Directory root;
  late ThreadSnapshotStore store;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('thread_prefetch_test');
    store = ThreadSnapshotStore(root: () async => root);
  });
  tearDown(() => root.delete(recursive: true));

  group('ThreadSnapshotStore memory', () {
    test('peek answers synchronously once a snapshot was written', () async {
      expect(store.peek('me', 'c1'), isNull);
      await store.save(
        'me',
        'c1',
        [_message('m1', 'c1')],
        hasMore: false,
        validatedAt: DateTime.now(),
      );
      expect(store.peek('me', 'c1')?.messages.single.id, 'm1');
      expect(store.peek('other', 'c1'), isNull);

      await store.remove('me', 'c1');
      expect(store.peek('me', 'c1'), isNull);
    });

    test('a fresh store finds the disk copy through load, then peek', () async {
      await store.save(
        'me',
        'c1',
        [_message('m1', 'c1')],
        hasMore: false,
        validatedAt: DateTime.now(),
      );
      final relaunched = ThreadSnapshotStore(root: () async => root);
      expect(relaunched.peek('me', 'c1'), isNull);
      await relaunched.load('me', 'c1');
      expect(relaunched.peek('me', 'c1')?.messages.single.id, 'm1');
    });

    test('keeps the whole history and every thread', () async {
      await store.save(
        'me',
        'c1',
        [for (var i = 0; i < 400; i++) _message('m$i', 'c1', minute: i)],
        hasMore: true,
        validatedAt: DateTime.now(),
      );
      for (var i = 0; i < 300; i++) {
        await store.append('me', _message('r$i', 'c1', minute: 1000 + i));
      }
      for (var t = 0; t < 80; t++) {
        await store.append('me', _message('x', 't$t'));
      }
      final relaunched = ThreadSnapshotStore(root: () async => root);
      final kept = await relaunched.load('me', 'c1');
      expect(kept!.messages, hasLength(700));
      expect(kept.messages.first.id, 'm0');
      expect(kept.messages.last.id, 'r299');
      expect(await relaunched.load('me', 't0'), isNotNull);
      expect(await relaunched.load('me', 't79'), isNotNull);
    });

    test('a realtime message reaches a thread that is not open', () async {
      await store.append('me', _message('live', 'c9'));
      final relaunched = ThreadSnapshotStore(root: () async => root);
      expect((await relaunched.load('me', 'c9'))!.messages.single.id, 'live');
    });
  });

  group('ThreadPrefetcher', () {
    test('reads the latest local copies into memory, newest first', () async {
      for (final id in ['old', 'new']) {
        await store.save(
          'me',
          id,
          [_message('$id-m', id)],
          hasMore: false,
          validatedAt: DateTime.now(),
        );
      }
      final relaunched = ThreadSnapshotStore(root: () async => root);
      final subject = ThreadPrefetcher(store: relaunched);
      subject.consider('me', [
        _entry('old', day: 1),
        _entry('new', day: 5),
        _entry('never-opened', day: 9),
      ]);
      await subject.idle;

      expect(relaunched.peek('me', 'new')?.messages.single.id, 'new-m');
      expect(relaunched.peek('me', 'old')?.messages.single.id, 'old-m');
      // Not opened yet: it waits for its first opening, with no request.
      expect(relaunched.peek('me', 'never-opened'), isNull);
      expect(await relaunched.load('me', 'never-opened'), isNull);
    });

    test('stops at the depth', () async {
      final entries = [
        for (var i = 0; i < ThreadPrefetcher.depth + 5; i++)
          _entry('c$i', day: i + 1),
      ];
      for (final entry in entries) {
        await store.save(
          'me',
          entry.conversationId,
          [_message('m', entry.conversationId)],
          hasMore: false,
          validatedAt: DateTime.now(),
        );
      }
      final relaunched = ThreadSnapshotStore(root: () async => root);
      final subject = ThreadPrefetcher(store: relaunched);
      subject.consider('me', entries);
      await subject.idle;
      // The oldest entries are left on disk.
      expect(relaunched.peek('me', 'c0'), isNull);
      expect(
        relaunched.peek('me', 'c${ThreadPrefetcher.depth + 4}'),
        isNotNull,
      );
    });
  });
}
