import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:supplies_chat_app/core/abstract/failure.dart';
import 'package:supplies_chat_app/core/providers/media/media_provider.dart';
import 'package:supplies_chat_app/core/providers/messaging/message_forwarder.dart';
import 'package:supplies_chat_app/core/providers/messaging/message_provider.dart';
import 'package:supplies_chat_app/core/providers/messaging/support_provider.dart';
import 'package:supplies_chat_app/core/providers/messaging/thread_marks_provider.dart';
import 'package:supplies_chat_app/core/providers/realtime/push_provider.dart';
import 'package:supplies_chat_app/core/providers/realtime/realtime_provider.dart';
import 'package:supplies_chat_app/core/services/document_file_service.dart';
import 'package:supplies_chat_app/domain/entity/messaging/conversation_list_entry.dart';
import 'package:supplies_chat_app/domain/entity/messaging/message_attachment_entity.dart';
import 'package:supplies_chat_app/domain/entity/messaging/message_entity.dart';
import 'package:supplies_chat_app/domain/repository/messaging/message_repository.dart';

import '../../helpers/test_environment.dart';
import 'document_send_test.dart' show FakeMedia;
import 'thread_reliability_test.dart'
    show FakeEvents, FakeMessages, FakeReadNotifications;

MessageEntity _message(String id, MessageType type, {String? file}) =>
    MessageEntity(
      id: id,
      conversationId: 'source',
      senderId: 'peer',
      content: file == null ? 'text $id' : '',
      type: type,
      delivery: MessageDelivery.sent,
      sentAt: DateTime.utc(2026, 1, 1),
      attachmentDetails: [
        if (file != null)
          MessageAttachmentEntity(
            name: file,
            url: 'https://media.example.test/$file',
            mediaId: 'old-$id',
          ),
      ],
    );

class _Messages extends FakeMessages {
  final sent = <SendMessageParams>[];
  bool offline = false;

  @override
  Future<Either<Failure, List<MessageEntity>>> fetchMessages(
    FetchMessagesParams p,
  ) async => p.conversationId == 'source'
      ? Right(messages)
      : offline
      ? Left(NetworkFailure('offline'))
      : const Right([]);

  @override
  Future<Either<Failure, MessageEntity>> sendMessage(
    SendMessageParams p,
  ) async {
    await sending?.future;
    if (this.fail) return Left(NetworkFailure('offline'));
    sent.add(p);
    return Right(
      MessageEntity(
        id: 'sent-${sent.length}',
        conversationId: p.conversationId,
        senderId: 'me',
        content: p.content,
        type: p.type,
        delivery: MessageDelivery.sent,
        sentAt: DateTime.now(),
      ),
    );
  }
}

class _Queue extends SupportQueue {
  @override
  Future<List<ConversationListEntry>> build() async => [
    for (final id in ['source', 'target'])
      ConversationListEntry(
        conversationId: id,
        title: id,
        preview: '',
        date: DateTime(2026),
      ),
  ];
}

/// Each file waits for its [gates], like a slow download.
class _Files extends DocumentFileService {
  _Files() : super(isDesktop: false);
  final asked = <String>[];
  final gates = <String, Completer<void>>{};

  @override
  Future<File> obtain({
    required String source,
    required String fileName,
    String? mediaId,
    int? expectedSize,
    Future<String?> Function()? renewUrl,
    void Function(double)? onProgress,
    CancelToken? cancelToken,
    String? playbackScope,
  }) async {
    asked.add(fileName);
    await gates[fileName]?.future;
    return File('/device/$fileName');
  }
}

void main() {
  setUpAll(setUpTestEnvironment);
  late _Messages messages;
  late _Files files;
  late FakeMedia media;
  late ProviderContainer container;
  late ProviderSubscription<Object?> source;
  late List<ForwardFailure> failures;

  final selection = [
    _message('1', MessageType.text),
    _message('2', MessageType.image, file: 'photo.png'),
    _message('3', MessageType.audio, file: 'memo.m4a'),
    _message('4', MessageType.text),
  ];

  Future<void> settle() async {
    for (var i = 0; i < 20; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  }

  setUp(() async {
    messages = _Messages()..messages = selection;
    files = _Files();
    media = FakeMedia();
    failures = [];
    container = ProviderContainer(
      overrides: [
        pushNotificationsProvider.overrideWithValue(FakeReadNotifications()),
        currentUserIdProvider.overrideWithValue('me'),
        messageRepositoryProvider.overrideWithValue(messages),
        messageEventsProvider.overrideWithValue(FakeEvents()),
        mediaRepositoryProvider.overrideWithValue(media),
        documentFileServiceProvider.overrideWithValue(files),
        supportQueueProvider.overrideWith(_Queue.new),
      ],
    );
    addTearDown(container.dispose);
    container.listen(supportQueueProvider, (_, _) {});
    source = container.listen(threadProvider('source'), (_, _) {});
    await container.read(supportQueueProvider.future);
    await container.read(threadProvider('source').future);
    container.read(messageForwarderProvider).failures.listen(failures.add);
  });

  ForwardRequest request({
    List<MessageEntity>? picked,
    String comment = '',
    String destination = 'target',
  }) => ForwardRequest(
    owner: 'me',
    source: 'source',
    destination: destination,
    name: 'Ama',
    messages: picked ?? selection,
    comment: comment,
  );

  List<MessageEntity> shown() =>
      (container.read(threadProvider('target')).requireValue as ThreadMessages)
          .messages;

  test('everything shows at once, then leaves one after another', () async {
    files.gates['photo.png'] = Completer();
    container.read(messageForwarderProvider).forward(request(comment: 'Vu ?'));
    // The reader leaves the source for the conversation of the recipient.
    source.close();
    container.listen(threadProvider('target'), (_, _) {});
    await settle();

    expect(messages.sent.map((p) => p.content), ['text 1']);
    final pending = shown().where((m) => m.isPending).toList();
    expect(pending.map((m) => m.type), [
      MessageType.image,
      MessageType.audio,
      MessageType.text,
      MessageType.text,
    ]);
    expect(
      pending.first.attachmentDetails.single.url,
      'https://media.example.test/photo.png',
      reason: 'shown before it is on the device',
    );
    expect(files.asked, ['photo.png'], reason: 'one at a time');

    files.gates['photo.png']!.complete();
    await settle();
    expect(shown().any((m) => m.isPending || m.isFailed), isFalse);
    expect(files.asked, ['photo.png', 'memo.m4a']);
    expect(media.uploads, ['/device/photo.png', '/device/memo.m4a']);
    expect(
      messages.sent.map(
        (p) => (p.type, p.content, p.attachmentMediaIds.join()),
      ),
      [
        (MessageType.text, 'text 1', ''),
        (MessageType.image, '', 'media-1'),
        (MessageType.audio, '', 'media-2'),
        (MessageType.text, 'text 4', ''),
        (MessageType.text, 'Vu ?', ''),
      ],
    );
    // The comment was written here: it is not a forward.
    expect(container.read(threadMarksProvider('target')).forwarded, {
      for (var i = 1; i < 5; i++) 'sent-$i',
    });
    expect(failures, isEmpty);
  });

  test('a failed file stays in its bubble and only it is retried', () async {
    media.failUpload = true;
    container.read(messageForwarderProvider).forward(request());
    source.close();
    container.listen(threadProvider('target'), (_, _) {});
    await settle();
    // The others did not wait for it.
    expect(messages.sent.map((p) => p.content), ['text 1', 'text 4']);
    expect(shown().where((m) => m.isFailed), hasLength(2));
    expect(failures.single.shown, isTrue, reason: 'told once');

    media
      ..failUpload = false
      ..uploads.clear();
    final photo = shown().firstWhere(
      (m) => m.isFailed && m.type == MessageType.image,
    );
    expect(
      await container
          .read(threadProvider('target').notifier)
          .retryAttachment(photo.id),
      isTrue,
    );
    expect(media.uploads, ['/device/photo.png']);
    expect(messages.sent.last.type, MessageType.image);
    expect(shown().where((m) => m.isFailed), hasLength(1));
  });

  test('a file already uploaded is not sent twice', () async {
    messages.fail = true;
    container
        .read(messageForwarderProvider)
        .forward(request(picked: [selection[1]]));
    container.listen(threadProvider('target'), (_, _) {});
    await settle();
    expect(shown().single.isFailed, isTrue);
    messages.fail = false;
    await container
        .read(threadProvider('target').notifier)
        .retryAttachment(shown().single.id);
    expect(media.uploads, hasLength(1));
    expect(messages.sent.single.attachmentMediaIds, ['media-1']);
  });

  test('a message deleted before its turn does not leave', () async {
    files.gates['photo.png'] = Completer();
    container.read(messageForwarderProvider).forward(request());
    container.listen(threadProvider('target'), (_, _) {});
    await settle();
    messages.messages = [
      for (final message in selection)
        message.id == '2' || message.id == '4' ? message.asDeleted() : message,
    ];
    await container.read(threadProvider('source').notifier).refresh();
    files.gates['photo.png']!.complete();
    await settle();
    expect(messages.sent.map((p) => p.type), [
      MessageType.text,
      MessageType.audio,
    ]);
    expect(shown().where((m) => m.isFailed), hasLength(2));
  });

  test('a conversation that cannot open is announced', () async {
    messages.offline = true;
    container.read(messageForwarderProvider).forward(request());
    await settle();
    expect(failures.single.shown, isFalse);
    expect(messages.sent, isEmpty);
    expect(
      () => container
          .read(messageForwarderProvider)
          .forward(request(destination: 'gone')),
      throwsStateError,
    );
  });
}
