import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:go_router/go_router.dart';
import 'package:supplies_chat_app/core/abstract/failure.dart';
import 'package:supplies_chat_app/core/constants/app_ui_route.dart';
import 'package:supplies_chat_app/core/providers/directory/directory_provider.dart';
import 'package:supplies_chat_app/core/providers/media/media_provider.dart';
import 'package:supplies_chat_app/core/providers/messaging/message_provider.dart';
import 'package:supplies_chat_app/core/providers/messaging/support_provider.dart';
import 'package:supplies_chat_app/core/providers/messaging/thread_marks_provider.dart';
import 'package:supplies_chat_app/core/services/document_file_service.dart';
import 'package:supplies_chat_app/data/datasources/remote/private_video_upload.dart';
import 'package:supplies_chat_app/core/utils/chat_location_message.dart';
import 'package:supplies_chat_app/core/utils/localization_helper.dart';
import 'package:supplies_chat_app/domain/entity/directory/directory_contact_entity.dart';
import 'package:supplies_chat_app/domain/entity/media/media_upload_entity.dart';
import 'package:supplies_chat_app/domain/entity/messaging/conversation_entity.dart';
import 'package:supplies_chat_app/domain/entity/messaging/conversation_list_entry.dart';
import 'package:supplies_chat_app/domain/entity/messaging/message_attachment_entity.dart';
import 'package:supplies_chat_app/domain/entity/messaging/message_entity.dart';
import 'package:supplies_chat_app/domain/repository/media/media_repository.dart';
import 'package:supplies_chat_app/domain/repository/messaging/support_repository.dart';
import 'package:supplies_chat_app/domain/usecases/messaging/support_usecases.dart';
import 'package:supplies_chat_app/presentation/pages/conversation_detail/conversation_detail_screen.dart';
import 'package:supplies_chat_app/presentation/pages/conversation_detail/forward_messages_screen.dart';
import 'package:supplies_chat_app/presentation/widgets/search/custom_search_bar.dart';
import 'package:supplies_chat_app/presentation/widgets/section_app_bar_title.dart';

import '../../helpers/test_environment.dart';

const _position = ChatLocation(
  latitude: 6.13748,
  longitude: 1.21227,
  address: 'Rue des Flamboyants',
);

class _OpenDirect implements OpenDirectConversationUseCase {
  final opened = <String>[];

  @override
  Future<Either<Failure, ConversationEntity>> call(
    OpenDirectParams params,
  ) async {
    opened.add(params.userId);
    return Right(
      ConversationEntity(
        id: 'direct-${params.userId}',
        updatedAt: DateTime(2026),
      ),
    );
  }
}

class _Inbox extends SupportQueue {
  @override
  Future<List<ConversationListEntry>> build() async => [
    ConversationListEntry(
      conversationId: 'private',
      title: 'Unassigned',
      preview: '',
      date: DateTime(2026),
      peerId: 'private-contact',
      isSupport: true,
      ticketId: 'ticket',
      assigneeId: 'another-agent',
    ),
    for (final (id, title) in [('source', 'Dispatch'), ('target', 'Driver A')])
      ConversationListEntry(
        conversationId: id,
        title: title,
        isSupport: id == 'target',
        ticketId: id == 'target' ? 't1' : null,
        assigneeId: id == 'target' ? 'me' : null,
        orderNumber: id == 'target' ? 'ORD-771' : null,
        preview: '',
        date: DateTime(2026),
      ),
  ];
}

class _Thread extends Thread {
  _Thread(
    this.sent, {
    this.source,
    this.expectedDestination = 'target',
    this.onDelivery,
  });

  final String expectedDestination;
  final bool Function(String, String, List<String>)? onDelivery;

  final List<String> sent;
  final List<MessageEntity>? source;

  @override
  Future<ThreadState> build(String conversationId) async => ThreadMessages(
    conversationId == 'source'
        ? source ??
              [
                for (final (i, content) in [
                  'Pickup at 8',
                  _position.encode(),
                ].indexed)
                  MessageEntity(
                    id: 'message-$i',
                    conversationId: conversationId,
                    senderId: i == 0 ? 'me' : 'sender',
                    content: content,
                    type: MessageType.text,
                    delivery: MessageDelivery.sent,
                    sentAt: DateTime(2026, 1, 1, i),
                  ),
              ]
        : [],
  );

  @override
  Future<void> markRead() async {}

  @override
  Future<bool> send(
    String content, {
    String? replyTo,
    MessageType type = MessageType.text,
    List<String> attachmentMediaIds = const [],
  }) async {
    if (onDelivery == null) expect(conversationId, expectedDestination);
    expect(replyTo, isNull);
    if (onDelivery?.call(conversationId, content, attachmentMediaIds) ==
        false) {
      return false;
    }
    sent.add(content);
    return true;
  }
}

class _ImageDownloads extends DocumentFileService {
  _ImageDownloads() : super(isDesktop: false);

  int count = 0;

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
    expect(source, 'https://media.example.test/private/photo');
    expect(mediaId, 'original-media');
    expect(fileName, 'photo.png');
    expect(renewUrl, isNotNull);
    count++;
    return File('/downloaded/photo.png');
  }
}

class _ImageUploads implements MediaRepository {
  int count = 0;

  @override
  Future<Either<Failure, MediaUploadEntity>> upload(
    UploadMediaParams params,
  ) async {
    expect(params.filePath, '/downloaded/photo.png');
    count++;
    return Right(
      MediaUploadEntity(
        id: 'new-media-$count',
        url: 'https://media.example.test/new',
      ),
    );
  }

  @override
  Future<Either<Failure, MediaUploadEntity>> getById(String mediaId) =>
      throw UnimplementedError();
}

class _ForwardDownloads extends DocumentFileService {
  _ForwardDownloads() : super(isDesktop: false);
  final received = <String>[];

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
    expect(renewUrl, isNotNull);
    expect(mediaId, startsWith('old-'));
    received.add(fileName);
    return File('/download/$fileName');
  }
}

class _ForwardVideos implements PrivateVideoUpload {
  final keys = <String>[];
  @override
  Future<String?> upload(
    String path, {
    required String idempotencyKey,
    required bool Function() isActive,
    required void Function(int, int) onProgress,
  }) async {
    expect(path, '/download/gate.mp4');
    expect(isActive(), isTrue);
    keys.add(idempotencyKey);
    return 'copy-video';
  }
}

class _ForwardFiles implements MediaRepository {
  final received = <String>[];

  @override
  Future<Either<Failure, MediaUploadEntity>> upload(
    UploadMediaParams params,
  ) async {
    final filename = params.filePath.split('/').last;
    received.add(filename);
    return Right(
      MediaUploadEntity(
        id: 'copy-$filename',
        url: 'https://media.example.test/new',
      ),
    );
  }

  @override
  Future<Either<Failure, MediaUploadEntity>> getById(String mediaId) =>
      throw UnimplementedError();
}

class _ReceiptThread extends _Thread {
  _ReceiptThread(super.sent, {super.source, super.onDelivery});
  @override
  String? get lastConfirmedMessageId => 'confirmed-${sent.length}';
}

void main() {
  setUpAll(setUpTestEnvironment);

  testWidgets(
    'long press forwards to a searchable contact only after confirmation',
    (tester) async {
      final sent = <String>[];
      final direct = _OpenDirect();
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) =>
                const ConversationDetailScreen(conversationId: 'source'),
          ),
          GoRoute(
            path: AppUiRoute.forwardMessages,
            builder: (_, state) => ForwardMessagesScreen(
              args: state.extra! as ForwardMessagesArgs,
            ),
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            openDirectConversationUseCaseProvider.overrideWithValue(direct),
            supportQueueProvider.overrideWith(_Inbox.new),
            contactDirectoryProvider.overrideWithValue(
              const ContactDirectoryView(
                contacts: [
                  DirectoryContactEntity(
                    key: 'me',
                    userId: 'me',
                    name: 'My account',
                  ),
                  DirectoryContactEntity(
                    key: 'old',
                    name: 'Driver A',
                    conversationId: 'target',
                  ),
                  DirectoryContactEntity(key: 'unknown', name: 'No account'),
                  DirectoryContactEntity(
                    key: 'private-contact',
                    userId: 'private-contact',
                    name: 'Unassigned',
                  ),
                  DirectoryContactEntity(
                    key: 'other',
                    userId: 'other',
                    name: 'Amélie',
                    phones: ['+228 90 12 34 56'],
                  ),
                ],
              ),
            ),
            threadProvider.overrideWith(
              () => _Thread(sent, expectedDestination: 'direct-other'),
            ),
            currentUserIdProvider.overrideWithValue('me'),
          ],
          child: MaterialApp.router(
            routerConfig: router,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.longPress(find.textContaining('Pickup at 8'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Forward'));
      await tester.pumpAndSettle();
      expect(find.byType(SectionAppBarTitle), findsOneWidget);
      expect(find.byType(CustomSearchBar), findsOneWidget);
      expect(
        find.byIcon(CupertinoIcons.arrowshape_turn_up_right_fill),
        findsOneWidget,
      );
      final close = find.byIcon(Icons.close);
      expect(
        tester.widget<Icon>(close).color,
        Theme.of(tester.element(close)).colorScheme.onSurface,
      );
      expect(find.text('My account'), findsNothing);
      expect(find.text('Unassigned'), findsNothing);
      expect(find.text('No account'), findsNothing);
      expect(find.text('Driver A'), findsOneWidget);
      await tester.tap(find.text('Amélie'));
      await tester.pumpAndSettle();
      await tester.tap(close);
      await tester.pumpAndSettle();
      expect(find.byType(ForwardMessagesScreen), findsNothing);
      expect(direct.opened, isEmpty);
      expect(sent, isEmpty);
      await tester.longPress(find.textContaining('Pickup at 8'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Forward'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'amelie');
      await tester.pumpAndSettle();
      expect(find.text('Amélie'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '9012');
      await tester.pumpAndSettle();
      expect(find.text('Driver A'), findsNothing);
      await tester.tap(find.text('Amélie'));
      await tester.pumpAndSettle();
      expect(direct.opened, isEmpty);
      expect(sent, isEmpty);
      await tester.tap(find.widgetWithText(FilledButton, 'Forward'));
      await tester.pumpAndSettle();
      expect(direct.opened, ['other']);
      expect(sent, ['Pickup at 8']);
    },
  );

  testWidgets('forwards selected text and original location in thread order', (
    tester,
  ) async {
    final sent = <String>[];
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) =>
              const ConversationDetailScreen(conversationId: 'source'),
        ),
        GoRoute(
          path: AppUiRoute.forwardMessages,
          builder: (_, state) =>
              ForwardMessagesScreen(args: state.extra! as ForwardMessagesArgs),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          supportQueueProvider.overrideWith(_Inbox.new),
          threadProvider.overrideWith(() => _Thread(sent)),
          currentUserIdProvider.overrideWithValue('me'),
        ],
        child: MaterialApp.router(
          routerConfig: router,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.longPress(find.textContaining('Pickup at 8'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Select'));
    await tester.pumpAndSettle();
    await tester.tapAt(tester.getCenter(find.text('Rue des Flamboyants')));
    await tester.pumpAndSettle();
    expect(find.text('2 messages selected'), findsOneWidget);
    expect(
      find.byIcon(CupertinoIcons.arrowshape_turn_up_right_fill),
      findsOneWidget,
    );
    await tester.tap(find.byTooltip('Forward'));
    await tester.pumpAndSettle();

    expect(find.text('Dispatch'), findsNothing);
    expect(sent, isEmpty);
    await tester.tap(find.text('Driver A'));
    await tester.pumpAndSettle();
    expect(sent, isEmpty);
    await tester.tap(find.widgetWithText(FilledButton, 'Forward'));
    await tester.pumpAndSettle();

    expect(sent, ['Pickup at 8', _position.encode()]);
    expect(ChatLocation.tryParse(sent.last)?.address, _position.address);
  });

  testWidgets(
    'selection survives filtering and retries only missing deliveries',
    (tester) async {
      final direct = _OpenDirect();
      final deliveries = <(String, String)>[];
      final attempts = <(String, String)>[];
      var failOnce = true;
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) =>
                const ConversationDetailScreen(conversationId: 'source'),
          ),
          GoRoute(
            path: AppUiRoute.forwardMessages,
            builder: (_, state) => ForwardMessagesScreen(
              args: state.extra! as ForwardMessagesArgs,
            ),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            supportQueueProvider.overrideWith(_Inbox.new),
            openDirectConversationUseCaseProvider.overrideWithValue(direct),
            currentUserIdProvider.overrideWithValue('me'),
            contactDirectoryProvider.overrideWithValue(
              const ContactDirectoryView(
                contacts: [
                  DirectoryContactEntity(key: 'a', userId: 'a', name: 'Amélie'),
                  DirectoryContactEntity(key: 'b', userId: 'b', name: 'Blaise'),
                  DirectoryContactEntity(key: 'c', userId: 'c', name: 'Carol'),
                ],
              ),
            ),
            threadProvider.overrideWith(
              () => _Thread(
                [],
                onDelivery: (id, text, _) {
                  attempts.add((id, text));
                  if (id == 'direct-a' &&
                      text == _position.encode() &&
                      failOnce) {
                    failOnce = false;
                    return false;
                  }
                  deliveries.add((id, text));
                  return true;
                },
              ),
            ),
          ],
          child: MaterialApp.router(
            routerConfig: router,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.longPress(find.textContaining('Pickup at 8'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Select'));
      await tester.pumpAndSettle();
      await tester.tapAt(tester.getCenter(find.text('Rue des Flamboyants')));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Forward'));
      await tester.pumpAndSettle();

      Future<void> toggle(String name) async {
        await tester.tap(find.widgetWithText(ListTile, name));
        await tester.pumpAndSettle();
      }

      await tester.enterText(find.byType(TextField), '771');
      await tester.pumpAndSettle();
      expect(find.text('Carol'), findsNothing);
      expect(find.textContaining('ORD-771'), findsNothing);
      await toggle('Driver A');
      expect(find.widgetWithText(InputChip, 'Driver A'), findsOneWidget);
      expect(find.textContaining('ORD-771'), findsNothing);
      await tester.enterText(find.byType(TextField), '');
      await tester.pumpAndSettle();
      await toggle('Carol');
      await toggle('Carol');
      await tester.tap(
        find.descendant(
          of: find.widgetWithText(ListTile, 'Carol'),
          matching: find.byType(Checkbox),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.widgetWithText(InputChip, 'Carol'),
          matching: find.byIcon(Icons.close_rounded),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(InputChip), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'amelie');
      await tester.pumpAndSettle();
      await toggle('Amélie');
      expect(find.widgetWithText(InputChip, 'Driver A'), findsOneWidget);
      expect(find.widgetWithText(InputChip, 'Amélie'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Blaise');
      await tester.pumpAndSettle();
      await toggle('Blaise');
      expect(find.byType(InputChip), findsNWidgets(3));
      expect(direct.opened, isEmpty);
      expect(deliveries, isEmpty);
      await tester.tap(
        find.widgetWithText(FilledButton, 'Forward to 3 recipients'),
      );
      await tester.pumpAndSettle();

      expect(direct.opened, ['a', 'b']);
      expect(deliveries, [
        ('target', 'Pickup at 8'),
        ('target', _position.encode()),
        ('direct-a', 'Pickup at 8'),
        ('direct-b', 'Pickup at 8'),
        ('direct-b', _position.encode()),
      ]);
      expect(find.text('Delivery incomplete for 1 recipient.'), findsOneWidget);
      expect(find.byType(ForwardMessagesScreen), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Retry'));
      await tester.pumpAndSettle();
      expect(deliveries.last, ('direct-a', _position.encode()));
      expect(attempts.length, 7);
      expect(deliveries.toSet().length, 6);
      expect(direct.opened, ['a', 'b']);
      expect(find.byType(ForwardMessagesScreen), findsNothing);
      expect(find.text('1 message selected'), findsNothing);
    },
  );

  testWidgets(
    'private files, video jobs and voice notes are copied once even when the comment fails',
    (tester) async {
      final sent = <String>[];
      final downloads = _ForwardDownloads();
      final uploads = _ForwardFiles();
      final videos = _ForwardVideos();
      final ids = <String>[];
      var comments = 0;
      final messages = [
        for (final filename in ['invoice.pdf', 'gate.mp4', 'memo.m4a'])
          MessageEntity(
            id: filename,
            conversationId: 'source',
            senderId: 'sender',
            content: filename,
            type: filename.endsWith('m4a')
                ? MessageType.audio
                : MessageType.file,
            delivery: MessageDelivery.sent,
            sentAt: DateTime(2026),
            attachmentDetails: [
              MessageAttachmentEntity(
                name: filename,
                url: 'https://media.example.test/private/$filename',
                mediaId: 'old-$filename',
              ),
            ],
          ),
      ];
      ForwardOutcome? outcome;
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (context, _) => Consumer(
              builder: (context, ref, _) {
                ref.watch(threadProvider('source'));
                return Scaffold(
                  body: TextButton(
                    onPressed: () async =>
                        outcome = await context.push<ForwardOutcome>(
                          AppUiRoute.forwardMessages,
                          extra: ForwardMessagesArgs(
                            sourceConversationId: 'source',
                            messages: messages,
                            onForwarded: (_) {},
                          ),
                        ),
                    child: const Text('Open forwarding'),
                  ),
                );
              },
            ),
          ),
          GoRoute(
            path: AppUiRoute.forwardMessages,
            builder: (_, state) => ForwardMessagesScreen(
              args: state.extra! as ForwardMessagesArgs,
            ),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            supportQueueProvider.overrideWith(_Inbox.new),
            contactDirectoryProvider.overrideWithValue(
              const ContactDirectoryView(contacts: []),
            ),
            threadProvider.overrideWith(
              () => _ReceiptThread(
                sent,
                source: messages,
                onDelivery: (dest, text, media) {
                  expect(dest, 'target');
                  if (text == 'Handle with care') return ++comments == 2;
                  ids.addAll(media);
                  return true;
                },
              ),
            ),
            currentUserIdProvider.overrideWithValue('me'),
            documentFileServiceProvider.overrideWithValue(downloads),
            mediaRepositoryProvider.overrideWithValue(uploads),
            privateVideoUploadProvider.overrideWithValue(videos),
          ],
          child: MaterialApp.router(
            routerConfig: router,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Open forwarding'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Driver A'));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.add_comment_outlined));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'Handle with care');
      await tester.tap(find.widgetWithText(FilledButton, 'Forward'));
      await tester.pumpAndSettle();
      expect(comments, 1);
      expect(sent, ['invoice.pdf', 'gate.mp4', 'memo.m4a']);
      await tester.tap(find.widgetWithText(FilledButton, 'Retry'));
      await tester.pumpAndSettle();
      expect(comments, 2);
      expect(sent, ['invoice.pdf', 'gate.mp4', 'memo.m4a', 'Handle with care']);
      expect(downloads.received, ['invoice.pdf', 'gate.mp4', 'memo.m4a']);
      expect(uploads.received, ['invoice.pdf', 'memo.m4a']);
      expect(videos.keys, hasLength(1));
      expect(videos.keys.single, isNotEmpty);
      expect(ids, ['copy-invoice.pdf', 'copy-video', 'copy-memo.m4a']);
      final container = ProviderScope.containerOf(
        tester.element(find.text('Open forwarding')),
      );
      expect(container.read(threadMarksProvider('target')).forwarded, {
        'confirmed-1',
        'confirmed-2',
        'confirmed-3',
      });
      // The source thread opens the only destination next.
      expect(outcome?.single?.conversationId, 'target');
      expect(outcome?.single?.name, 'Driver A');
    },
  );

  for (final multiple in [false, true]) {
    testWidgets(
      'photo retries reuse a private media ID per destination (multiple: $multiple)',
      (tester) async {
        final sent = <String>[];
        final forwarded = <String>[];
        final downloads = _ImageDownloads();
        final uploads = _ImageUploads();
        int imageAttempts = 0;
        final messages = [
          MessageEntity(
            id: 'text',
            conversationId: 'source',
            senderId: 'sender',
            content: 'Gate code',
            type: MessageType.text,
            delivery: MessageDelivery.sent,
            sentAt: DateTime(2026),
          ),
          MessageEntity(
            id: 'photo',
            conversationId: 'source',
            senderId: 'sender',
            content: 'Blue gate',
            type: MessageType.image,
            delivery: MessageDelivery.sent,
            sentAt: DateTime(2026, 1, 1, 1),
            attachmentDetails: const [
              MessageAttachmentEntity(
                url: 'https://media.example.test/private/photo',
                mediaId: 'original-media',
                mimeType: 'image/png',
              ),
            ],
          ),
        ];
        final router = GoRouter(
          routes: [
            GoRoute(
              path: '/',
              builder: (context, _) => Consumer(
                builder: (context, ref, _) {
                  ref.watch(threadProvider('source'));
                  return Scaffold(
                    body: TextButton(
                      onPressed: () => context.push(
                        AppUiRoute.forwardMessages,
                        extra: ForwardMessagesArgs(
                          sourceConversationId: 'source',
                          messages: messages,
                          onForwarded: forwarded.add,
                        ),
                      ),
                      child: const Text('Open forwarding'),
                    ),
                  );
                },
              ),
            ),
            GoRoute(
              path: AppUiRoute.forwardMessages,
              builder: (_, state) => ForwardMessagesScreen(
                args: state.extra! as ForwardMessagesArgs,
              ),
            ),
          ],
        );
        addTearDown(router.dispose);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              supportQueueProvider.overrideWith(_Inbox.new),
              openDirectConversationUseCaseProvider.overrideWithValue(
                _OpenDirect(),
              ),
              contactDirectoryProvider.overrideWithValue(
                const ContactDirectoryView(
                  contacts: [
                    DirectoryContactEntity(
                      key: 'a',
                      userId: 'a',
                      name: 'Amélie',
                    ),
                  ],
                ),
              ),
              threadProvider.overrideWith(
                () => _Thread(
                  sent,
                  source: messages,
                  onDelivery: (id, text, ids) {
                    if (text == 'Gate code') return true;
                    if (id == 'direct-a') {
                      expect(ids, ['new-media-2']);
                      return true;
                    }
                    expect(id, 'target');
                    expect(ids, ['new-media-1']);
                    return ++imageAttempts == 2;
                  },
                ),
              ),
              currentUserIdProvider.overrideWithValue('me'),
              documentFileServiceProvider.overrideWithValue(downloads),
              mediaRepositoryProvider.overrideWithValue(uploads),
            ],
            child: MaterialApp.router(
              routerConfig: router,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Open forwarding'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Driver A'));
        await tester.pumpAndSettle();
        if (multiple) {
          await tester.tap(find.text('Amélie'));
          await tester.pumpAndSettle();
        }
        await tester.tap(
          find.widgetWithText(
            FilledButton,
            multiple ? 'Forward to 2 recipients' : 'Forward',
          ),
        );
        await tester.pumpAndSettle();
        final delivered = [
          'Gate code',
          if (multiple) ...['Gate code', 'Blue gate'],
        ];
        expect(sent, delivered);
        expect(forwarded, ['text']);
        expect(
          find.textContaining(
            multiple ? 'Delivery incomplete' : 'Forwarding stopped',
          ),
          findsOneWidget,
        );

        await tester.tap(find.widgetWithText(FilledButton, 'Retry'));
        await tester.pumpAndSettle();
        expect(sent, [...delivered, 'Blue gate']);
        expect(forwarded, ['text', 'photo']);
        expect(downloads.count, multiple ? 2 : 1);
        expect(uploads.count, multiple ? 2 : 1);
      },
    );
  }
}
