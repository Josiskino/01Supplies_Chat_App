import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supplies_chat_app/core/providers/media/media_provider.dart';
import 'package:supplies_chat_app/core/providers/messaging/message_provider.dart';
import 'package:supplies_chat_app/core/providers/messaging/support_provider.dart';
import 'package:supplies_chat_app/core/providers/messaging/thread_snapshot_store.dart';
import 'package:supplies_chat_app/core/providers/realtime/push_provider.dart';
import 'package:supplies_chat_app/core/providers/realtime/realtime_provider.dart';
import 'package:supplies_chat_app/core/services/chat_sounds.dart';
import 'package:supplies_chat_app/core/services/message_events_service.dart';
import 'package:supplies_chat_app/domain/entity/messaging/conversation_list_entry.dart';
import 'package:supplies_chat_app/domain/entity/messaging/message_entity.dart';

import '../../helpers/recorded_sounds.dart';
import 'document_send_test.dart' show FakeMedia, RecordingMessages;
import 'thread_reliability_test.dart'
    show FakeEvents, FakeQueue, FakeReadNotifications, message;

/// A queue whose claim waits for [gate], like a slow network.
class SlowClaimQueue extends FakeQueue {
  SlowClaimQueue(super.calls) : super(support: true);
  final gate = Completer<void>();
  @override
  Future<bool> join({required String ticketId, required String agentId}) async {
    await gate.future;
    return super.join(ticketId: ticketId, agentId: agentId);
  }
}

void main() {
  late RecordingMessages messages;
  late FakeEvents events;
  late FakeMedia media;
  late ProviderContainer container;

  Future<Thread> setup({
    bool support = false,
    FakeQueue Function(List<String> calls)? queue,
    ThreadSnapshotStore? snapshots,
    bool awaitThread = true,
  }) async {
    messages = RecordingMessages();
    events = FakeEvents();
    media = FakeMedia();
    container = ProviderContainer(
      overrides: [
        pushNotificationsProvider.overrideWithValue(FakeReadNotifications()),
        currentUserIdProvider.overrideWithValue('me'),
        messageRepositoryProvider.overrideWithValue(messages),
        messageEventsProvider.overrideWithValue(events),
        mediaRepositoryProvider.overrideWithValue(media),
        if (snapshots != null)
          threadSnapshotStoreProvider.overrideWithValue(snapshots),
        supportQueueProvider.overrideWith(
          () =>
              queue?.call(messages.calls) ??
              FakeQueue(messages.calls, support: support),
        ),
      ],
    );
    final queueSubscription = container.listen(supportQueueProvider, (_, _) {});
    final subscription = container.listen(threadProvider('c1'), (_, _) {});
    addTearDown(() {
      subscription.close();
      queueSubscription.close();
      container.dispose();
      events.changes.close();
      events.messages.close();
    });
    await container.read(supportQueueProvider.future);
    if (awaitThread) await container.read(threadProvider('c1').future);
    return container.read(threadProvider('c1').notifier);
  }

  List<MessageEntity> shown() =>
      (container.read(threadProvider('c1')).requireValue as ThreadMessages)
          .messages;

  Future<void> settle() async {
    for (var i = 0; i < 5; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  }

  test(
    'a text shows as pending at once while the claim runs behind it',
    () async {
      late SlowClaimQueue slow;
      final thread = await setup(
        queue: (calls) => slow = SlowClaimQueue(calls),
      );

      expect(thread.enqueueText('  First reply  '), isTrue);
      final pending = shown().single;
      expect(pending.isPending, isTrue);
      expect(pending.content, 'First reply');
      await settle();
      expect(messages.calls, isEmpty, reason: 'the claim is still pending');

      slow.gate.complete();
      await settle();
      expect(messages.calls, ['claim:ticket:me', 'send']);
      expect(shown().map((m) => m.id), ['sent']);
    },
  );

  test('messages written in a row leave in order, one at a time', () async {
    final thread = await setup();
    messages.sending = Completer<void>();
    thread.enqueueText('one');
    thread.enqueueText('two');
    await settle();
    expect(messages.sent.map((p) => p.content), ['one']);
    expect(shown().where((m) => m.isPending), hasLength(2));

    messages.sending!.complete();
    await settle();
    expect(messages.sent.map((p) => p.content), ['one', 'two']);
    expect(shown().where((m) => m.isPending), isEmpty);
  });

  test('a failed text becomes a failed bubble that a retry sends', () async {
    final thread = await setup();
    messages.fail = true;
    thread.enqueueText('Hello');
    await settle();
    final failed = shown().single;
    expect(failed.isFailed, isTrue);

    messages.fail = false;
    expect(await thread.retryAttachment(failed.id), isTrue);
    expect(shown().map((m) => m.id), ['sent']);
  });

  test('a message sounds as it leaves, and when it could not', () async {
    final sounds = recordSounds();
    final thread = await setup();
    thread.enqueueText('Hello');
    expect(sounds, [ChatSound.sent], reason: 'heard with the bubble');
    await settle();
    expect(sounds, [ChatSound.sent]);
  });

  test('a message that did not leave says so', () async {
    final sounds = recordSounds();
    final thread = await setup();
    messages.fail = true;
    thread.enqueueText('Hello');
    await settle();
    expect(sounds, [ChatSound.sent, ChatSound.failed]);
  });

  test('a failed text goes away when its server echo arrives', () async {
    final thread = await setup();
    messages.fail = true;
    thread.enqueueText('Hello');
    await settle();
    expect(shown().single.isFailed, isTrue);

    events.messages.add(
      ConversationRealtimeEvent('c1', 'message.new', {
        'messageId': 'kept-by-server',
        'senderId': 'me',
        'content': 'Hello',
        'type': 'text',
        'createdAt': DateTime.now().toUtc().toIso8601String(),
      }),
    );
    await settle();
    expect(shown().map((m) => m.id), ['kept-by-server']);
  });

  test(
    'a catch-up removes a failed copy only for a message sent after it',
    () async {
      final thread = await setup();
      messages.fail = true;
      thread.enqueueText('Hello');
      await settle();
      final failed = shown().single.id;

      // An older message with the same words is history, not the lost send.
      messages.messages = [message('older-hello')];
      await thread.refresh();
      expect(shown().where((m) => m.id == failed), hasLength(1));

      messages.messages = [
        message('older-hello'),
        MessageEntity(
          id: 'kept',
          conversationId: 'c1',
          senderId: 'me',
          content: 'Hello',
          type: MessageType.text,
          delivery: MessageDelivery.sent,
          sentAt: DateTime.now().toUtc(),
        ),
      ];
      await thread.refresh();
      expect(shown().where((m) => m.isFailed), isEmpty);
      expect(shown().map((m) => m.id), contains('kept'));
    },
  );

  test(
    'an attachment captured during another send waits for its turn',
    () async {
      final thread = await setup();
      messages.sending = Completer<void>();
      final first = thread.send('sending');
      await settle();
      final second = thread.sendAttachments(
        filePaths: ['/tmp/voice-test.m4a'],
        type: MessageType.audio,
      );
      await settle();
      expect(
        shown().where((m) => m.isPending && m.type == MessageType.audio),
        hasLength(1),
      );
      expect(media.uploads, isEmpty);

      messages.sending!.complete();
      expect(await first, isTrue);
      expect(await second, isTrue);
      expect(media.uploads, ['/tmp/voice-test.m4a']);
    },
  );

  test('a stale local copy opens without waiting for the network', () async {
    final root = await Directory.systemTemp.createTemp('thread_outbox_test');
    addTearDown(() => root.delete(recursive: true));
    final snapshots = ThreadSnapshotStore(root: () async => root);
    await snapshots.save(
      'me',
      'c1',
      [message('cached')],
      hasMore: false,
      validatedAt: DateTime.now().subtract(const Duration(days: 2)),
    );
    final thread = setup(snapshots: snapshots, awaitThread: false);
    // The server never answers during this test.
    messages.fetching = Completer<void>();
    await thread;
    final opened = await container.read(threadProvider('c1').future);
    expect((opened as ThreadMessages).catchingUp, isTrue);
    expect(opened.messages.single.id, 'cached');
    messages.fetching!.complete();
  });

  test('a thread held in memory opens in its first frame', () async {
    final root = await Directory.systemTemp.createTemp('thread_outbox_test');
    addTearDown(() => root.delete(recursive: true));
    final snapshots = ThreadSnapshotStore(root: () async => root);
    await snapshots.save(
      'me',
      'c1',
      [message('cached')],
      hasMore: false,
      validatedAt: DateTime.now(),
    );
    await setup(snapshots: snapshots, awaitThread: false);
    messages.fetching = Completer<void>();
    container.invalidate(threadProvider('c1'));
    // Read synchronously: no loading state for a spinner to show in.
    final opened = container.read(threadProvider('c1'));
    expect(opened.isLoading, isFalse);
    expect(
      (opened.requireValue as ThreadMessages).messages.single.id,
      'cached',
    );
    messages.fetching!.complete();
  });

  group('isThreadSnapshotCurrent', () {
    final now = DateTime.utc(2026, 12, 22, 12);
    ConversationListEntry entry({DateTime? date, String? ticket}) =>
        ConversationListEntry(
          conversationId: 'c1',
          title: 'Client',
          preview: '',
          date: date ?? DateTime.utc(2026, 11, 10),
          ticketId: ticket,
          assigneeId: ticket == null ? null : 'me',
        );
    ThreadSnapshot snapshot(DateTime? validatedAt) =>
        ThreadSnapshot([message('m')], validatedAt, false, null);

    test(
      'a copy with no later inbox activity is current, whatever its age',
      () {
        for (final age in [
          const Duration(seconds: 30),
          const Duration(days: 30),
        ]) {
          expect(
            isThreadSnapshotCurrent(
              snapshot(now.subtract(age)),
              entry: entry(),
              owner: 'me',
            ),
            isTrue,
          );
        }
      },
    );

    test('later activity, an unconfirmed copy or an unknown entry need a '
        'catch-up', () {
      final recent = now.subtract(const Duration(seconds: 30));
      expect(
        isThreadSnapshotCurrent(
          snapshot(recent),
          entry: entry(date: now),
          owner: 'me',
        ),
        isFalse,
      );
      expect(
        isThreadSnapshotCurrent(snapshot(null), entry: entry(), owner: 'me'),
        isFalse,
      );
      expect(
        isThreadSnapshotCurrent(snapshot(recent), entry: null, owner: 'me'),
        isFalse,
      );
    });
  });
}
