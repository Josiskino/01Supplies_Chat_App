import 'dart:async';
import 'dart:io';
import 'package:supplies_chat_app/core/providers/realtime/push_provider.dart';
import 'package:supplies_chat_app/core/services/push_notification_service.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:supplies_chat_app/core/abstract/failure.dart';
import 'package:supplies_chat_app/core/providers/messaging/message_provider.dart';
import 'package:supplies_chat_app/core/providers/messaging/support_provider.dart';
import 'package:supplies_chat_app/core/providers/messaging/thread_snapshot_store.dart';
import 'package:supplies_chat_app/core/providers/realtime/realtime_provider.dart';
import 'package:supplies_chat_app/core/services/message_events_service.dart';
import 'package:supplies_chat_app/domain/entity/messaging/conversation_list_entry.dart';
import 'package:supplies_chat_app/domain/entity/messaging/message_entity.dart';
import 'package:supplies_chat_app/domain/repository/messaging/message_repository.dart';

class FakeReadNotifications implements PushNotificationService {
  final readIds = <String>[];
  @override
  Future<void> markMessagesRead(Iterable<String> ids) async =>
      readIds.addAll(ids);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

MessageEntity message(String id) => MessageEntity(
  id: id,
  conversationId: 'c1',
  senderId: 'me',
  content: 'Hello',
  type: MessageType.text,
  delivery: MessageDelivery.sent,
  sentAt: DateTime.utc(2026, 11, 10),
);

class FakeEvents implements MessageEventsService {
  final changes = StreamController<String>.broadcast();
  final messages = StreamController<ConversationRealtimeEvent>.broadcast();
  @override
  Stream<String> get threadChanges => changes.stream;
  @override
  Stream<ConversationRealtimeEvent> get conversationEvents => messages.stream;
  @override
  Future<void> watchConversation(String id) async {}
  @override
  Future<void> unwatchConversation(String id) async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeMessages implements MessageRepository {
  final calls = <String>[];
  final readBatches = <List<String>?>[];
  List<MessageEntity> messages = [];
  bool fail = false;
  int fetches = 0;
  Completer<void>? sending;
  Completer<void>? fetching;
  final older = <String, List<MessageEntity>>{};
  @override
  Future<Either<Failure, List<MessageEntity>>> fetchMessages(
    FetchMessagesParams p,
  ) async {
    fetches++;
    await fetching?.future;
    return Right(p.before == null ? messages : (older[p.before] ?? messages));
  }

  @override
  Future<Either<Failure, MessageEntity>> sendMessage(
    SendMessageParams p,
  ) async {
    calls.add('send');
    await sending?.future;
    return fail ? Left(ForbiddenFailure('Taken over')) : Right(message('sent'));
  }

  @override
  Future<Either<Failure, Unit>> markRead(MarkReadParams p) async {
    readBatches.add(p.messageIds);
    return const Right(unit);
  }

  @override
  Future<Either<Failure, Unit>> delete(String id) async => const Right(unit);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeQueue extends SupportQueue {
  FakeQueue(
    this.calls, {
    this.claimAllowed = true,
    this.support = true,
    this.appearOnSecondLoad = false,
  });
  final List<String> calls;
  final bool claimAllowed;
  final bool support;
  final bool appearOnSecondLoad;
  int loads = 0;
  @override
  Future<List<ConversationListEntry>> build() async =>
      appearOnSecondLoad && loads++ == 0
      ? []
      : [
          ConversationListEntry(
            conversationId: 'c1',
            title: 'Client',
            preview: '',
            date: DateTime.utc(2026),
            ticketId: support ? 'ticket' : null,
            assigneeId: support ? 'other-agent' : null,
          ),
        ];
  @override
  Future<bool> join({required String ticketId, required String agentId}) async {
    calls.add('claim:$ticketId:$agentId');
    return claimAllowed;
  }
}

void main() {
  late FakeMessages messages;
  late FakeEvents events;
  late ProviderContainer container;
  late FakeReadNotifications notifications;

  Future<Thread> setup({
    bool claimAllowed = true,
    bool support = true,
    bool appearOnSecondLoad = false,
    ThreadSnapshotStore? snapshots,
  }) async {
    messages = FakeMessages();
    events = FakeEvents();
    notifications = FakeReadNotifications();
    container = ProviderContainer(
      overrides: [
        pushNotificationsProvider.overrideWithValue(notifications),
        currentUserIdProvider.overrideWithValue('me'),
        messageRepositoryProvider.overrideWithValue(messages),
        messageEventsProvider.overrideWithValue(events),
        if (snapshots != null)
          threadSnapshotStoreProvider.overrideWithValue(snapshots),
        supportQueueProvider.overrideWith(
          () => FakeQueue(
            messages.calls,
            claimAllowed: claimAllowed,
            support: support,
            appearOnSecondLoad: appearOnSecondLoad,
          ),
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
    await container.read(threadProvider('c1').future);
    return container.read(threadProvider('c1').notifier);
  }

  test(
    'complete realtime messages are saved and reopening uses the cache',
    () async {
      final root = await Directory.systemTemp.createTemp('thread_cache_test');
      addTearDown(() => root.delete(recursive: true));
      final snapshots = ThreadSnapshotStore(root: () async => root);
      final thread = await setup(support: false, snapshots: snapshots);
      final sentAt = DateTime.now().toUtc();
      final event = ConversationRealtimeEvent('c1', 'message.new', {
        'messageId': 'video-message',
        'senderId': 'client',
        'content': 'video.mp4',
        'type': 'file',
        'createdAt': sentAt.toIso8601String(),
        'attachmentMedia': [
          {
            'id': 'video-id',
            'url': 'https://example.test/video.mp4',
            'originalName': 'video.mp4',
            'mimeType': 'video/mp4',
          },
        ],
      });
      events.messages.add(event);
      await Future<void>.delayed(Duration.zero);
      final saved = await snapshots.load('me', 'c1');
      expect(
        saved?.messages.single.attachmentDetails.single.mediaId,
        'video-id',
      );
      expect(await snapshots.load('another-user', 'c1'), isNull);
      expect(messages.fetches, 1);

      await thread.markRead();
      await snapshots.load('me', 'c1');
      container.invalidate(threadProvider('c1'));
      final reopened = await container.read(threadProvider('c1').future);
      expect((reopened as ThreadMessages).messages.single.id, 'video-message');
      await container.read(threadProvider('c1').notifier).markRead();
      expect(messages.readBatches, hasLength(1));
      expect(messages.fetches, 1);

      await snapshots.expire('me', 'c1');
      container.invalidate(threadProvider('c1'));
      await container.read(threadProvider('c1').future);
      expect(messages.fetches, 2);
    },
  );

  test(
    'first support send claims before sending without manual action',
    () async {
      final thread = await setup();
      expect(await thread.send('Hello'), isTrue);
      expect(messages.calls.take(2), ['claim:ticket:me', 'send']);
    },
  );

  test('claim failure prevents message transmission', () async {
    final thread = await setup(claimAllowed: false);
    expect(await thread.send('Hello'), isFalse);
    expect(messages.calls, ['claim:ticket:me']);
  });

  test('direct send does not claim a support ticket', () async {
    final thread = await setup(support: false);
    expect(await thread.send('Hello'), isTrue);
    expect(messages.calls, ['send']);
  });

  test('takeover between claim and send does not repeatedly reclaim', () async {
    final thread = await setup();
    messages.fail = true;
    expect(await thread.send('Hello'), isFalse);
    expect(messages.calls.take(2), ['claim:ticket:me', 'send']);
    expect(messages.calls.where((v) => v.startsWith('claim:')).length, 1);
  });

  test(
    'sending the server echo already in history does not duplicate it',
    () async {
      final thread = await setup(support: false);
      messages.messages = [message('sent')];
      await thread.refresh();
      expect(await thread.send('Hello'), isTrue);
      final state =
          container.read(threadProvider('c1')).requireValue as ThreadMessages;
      expect(state.messages.map((m) => m.id), ['sent']);
    },
  );
  test(
    'reading acknowledges the whole conversation once, beyond the loaded page',
    () async {
      final thread = await setup(support: false);
      messages.messages = List.generate(
        150,
        (i) => MessageEntity(
          id: 'in-$i',
          conversationId: 'c1',
          senderId: 'customer',
          content: 'Hello',
          type: MessageType.text,
          delivery: MessageDelivery.sent,
          sentAt: DateTime.utc(2026),
        ),
      );
      await thread.refresh();
      await thread.markRead();
      // A bodyless acknowledgement lets the server mark every pending
      // message, including history older than the loaded window.
      expect(messages.readBatches, [null]);
      expect(notifications.readIds, hasLength(150));
      await thread.markRead();
      expect(messages.readBatches.length, 1);
    },
  );
  test(
    'reading before claiming clears local push without acknowledging as another agent',
    () async {
      final thread = await setup(support: true);
      messages.messages = [
        MessageEntity(
          id: 'received',
          conversationId: 'c1',
          senderId: 'customer',
          content: 'Hello',
          type: MessageType.text,
          delivery: MessageDelivery.sent,
          sentAt: DateTime.utc(2026),
        ),
      ];
      await thread.refresh();
      await thread.markRead();
      expect(notifications.readIds, ['received']);
      expect(messages.readBatches, isEmpty);
    },
  );
  test(
    'a stale refresh keeps the deletion marker and cannot restore its content',
    () async {
      final thread = await setup(support: false);
      messages.messages = [message('old')];
      await thread.refresh();
      expect(await thread.delete('old'), isTrue);
      await thread.refresh();
      final state =
          container.read(threadProvider('c1')).requireValue as ThreadMessages;
      final deleted = state.messages.singleWhere((m) => m.id == 'old');
      expect(deleted.isDeleted, isTrue);
      expect(deleted.content, isEmpty);
    },
  );
  test(
    'concurrent refresh callers wait until the shared refresh completes',
    () async {
      final thread = await setup(support: false);
      messages.fetching = Completer<void>();
      final first = thread.refresh();
      var finished = false;
      final second = thread.refresh().then((_) => finished = true);
      await Future<void>.delayed(Duration.zero);
      expect(finished, isFalse);
      messages.fetching!.complete();
      await Future.wait([first, second]);
      expect(finished, isTrue);
    },
  );
  test(
    'an attachment captured during another send keeps a retryable outgoing item',
    () async {
      final thread = await setup(support: false);
      messages.sending = Completer<void>();
      final first = thread.send('sending');
      await Future<void>.delayed(Duration.zero);
      expect(
        await thread.sendAttachments(
          filePaths: ['/tmp/voice-test.m4a'],
          type: MessageType.audio,
        ),
        isFalse,
      );
      final state =
          container.read(threadProvider('c1')).requireValue as ThreadMessages;
      expect(
        state.messages.where((m) => m.isFailed && m.type == MessageType.audio),
        hasLength(1),
      );
      messages.sending!.complete();
      await first;
    },
  );

  test(
    'reconnect catches up across more than one page without leaving a history gap',
    () async {
      final thread = await setup(support: false);
      messages.messages = [message('known')];
      await thread.refresh();
      MessageEntity at(String id, int minute) => MessageEntity(
        id: id,
        conversationId: 'c1',
        senderId: 'customer',
        content: id,
        type: MessageType.text,
        delivery: MessageDelivery.sent,
        sentAt: DateTime.utc(2026, 11, 10).add(Duration(minutes: minute)),
      );
      messages.messages = List.generate(50, (i) => at('recent-$i', i + 60));
      messages.older[DateTime.utc(2026, 11, 10, 1).toIso8601String()] = [
        message('known'),
        at('gap', 30),
      ];
      await thread.refresh();
      final state =
          container.read(threadProvider('c1')).requireValue as ThreadMessages;
      expect(state.messages.where((m) => m.id == 'gap'), hasLength(1));
      expect(state.messages.map((m) => m.id).toSet().length, 52);
    },
  );
  test(
    'a newly created direct conversation refreshes missing inbox metadata before sending',
    () async {
      final thread = await setup(support: false, appearOnSecondLoad: true);
      expect(await thread.send('First message'), isTrue);
      expect(messages.calls, ['send']);
    },
  );

  test(
    'pull refresh fetches the latest messages and keeps older pages loaded',
    () async {
      MessageEntity at(String id, int minute) => MessageEntity(
        id: id,
        conversationId: 'c1',
        senderId: 'client',
        content: id,
        type: MessageType.text,
        delivery: MessageDelivery.sent,
        sentAt: DateTime.utc(2026, 11, 10, 12, minute),
      );
      final thread = await setup(support: false);
      // The first page, as an open thread holds it.
      messages.messages = [at('m10', 10), at('m11', 11)];
      await thread.refresh();
      // The agent scrolled back and loaded an older page.
      messages.older[DateTime.utc(2026, 11, 10, 12, 10).toIso8601String()] = [
        at('m1', 1),
        at('m2', 2),
      ];
      // The server said a full first page came back: history continues.
      thread.hasMore = true;
      await thread.loadOlder();
      expect(
        (container.read(threadProvider('c1')).requireValue as ThreadMessages)
            .messages
            .length,
        4,
      );
      // A message arrived while realtime missed it; the pull refetches.
      messages.messages = [at('m10', 10), at('m11', 11), at('m12', 12)];
      await thread.refresh();
      final state =
          container.read(threadProvider('c1')).requireValue as ThreadMessages;
      expect(state.messages.map((m) => m.id), [
        'm1',
        'm2',
        'm10',
        'm11',
        'm12',
      ]);
      expect(state.syncError, isNull);
    },
  );
}
