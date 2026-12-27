import 'package:socket_io_client/socket_io_client.dart' as io;
import 'package:dio/dio.dart';
import 'package:supplies_chat_app/core/services/wattisend_session.dart';
import 'package:supplies_chat_app/presentation/pages/conversation_detail/widgets/attachment_menu.dart';
import 'package:supplies_chat_app/core/platform/app_platform.dart';
import 'package:supplies_chat_app/core/platform/platform_ui_provider.dart';
import 'package:supplies_chat_app/presentation/pages/conversation_detail/conversation_header.dart';
import 'package:supplies_chat_app/core/services/whatsapp_updates.dart';
import 'package:supplies_chat_app/core/whatsapp/whatsapp_repository.dart';
import 'package:supplies_chat_app/core/whatsapp/whatsapp_store.dart';
import 'package:supplies_chat_app/presentation/pages/conversation_detail/widgets/message_composer.dart';
import 'package:supplies_chat_app/presentation/pages/conversation_detail/widgets/chat_layout.dart';
import 'package:supplies_chat_app/presentation/pages/conversation_detail/widgets/chat_bubble.dart';
import 'package:supplies_chat_app/presentation/pages/conversation_detail/widgets/sticky_date_list.dart';
import 'package:supplies_chat_app/core/constants/app_images.dart';
import 'package:supplies_chat_app/core/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supplies_chat_app/core/constants/app_ui_route.dart';
import 'package:supplies_chat_app/core/providers/messaging/support_provider.dart';
import 'package:supplies_chat_app/domain/entity/messaging/conversation_list_entry.dart';
import 'package:supplies_chat_app/presentation/pages/conversation_detail/message_info_screen.dart';
import 'package:supplies_chat_app/presentation/pages/conversation_detail/thread_media.dart';
import 'package:supplies_chat_app/presentation/pages/conversations/conversations_screen.dart';
import 'package:supplies_chat_app/presentation/pages/search/search_screen.dart';
import 'package:supplies_chat_app/presentation/widgets/inbox/inbox_avatar.dart';
import 'package:supplies_chat_app/presentation/widgets/inbox/inbox_conversation_tile.dart';
import 'package:supplies_chat_app/presentation/pages/whatsapp/whatsapp_contact_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supplies_chat_app/core/abstract/api_client_interface.dart';
import 'package:supplies_chat_app/core/providers/request/api_provider.dart';
import 'package:supplies_chat_app/core/providers/auth/auth_provider.dart';
import 'package:supplies_chat_app/core/utils/api_types.dart';
import 'package:supplies_chat_app/domain/entity/auth/user_entity.dart';
import 'package:supplies_chat_app/domain/entity/auth/user_role.dart';
import 'package:supplies_chat_app/flavors.dart';
import 'package:supplies_chat_app/presentation/pages/whatsapp/whatsapp_inbox.dart';

class TestSocket implements io.Socket {
  final handlers = <String, Function>{};
  bool disposed = false;
  @override
  bool active = true;
  @override
  Function() on(String event, dynamic Function(dynamic) handler) {
    handlers[event] = handler;
    return () => handlers.remove(event);
  }

  @override
  io.Socket connect() => this;
  @override
  void dispose() {
    disposed = true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeClient implements ApiClientInterface {
  bool socketEnabled = false;
  int reads = 0;
  int identities = 0;
  bool expireNext = false;
  List<String> permissions = [
    'read',
    'takeover',
    'send',
    'attachments',
    'release',
    'assign',
  ];
  final requests = <RequestOptions>[];
  Dio get direct => Dio()
    ..interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          requests.add(options);
          expectSync(options.uri.origin, 'https://api-dev.wattisend.com');
          expectSync(options.uri.path, startsWith('/api/v1/connect/'));
          expectSync(
            options.headers['Authorization'],
            'Bearer jwt-$identities',
          );
          expectSync(options.headers.containsKey('x-api-key'), isFalse);
          expectSync(options.followRedirects, isFalse);
          if (expireNext) {
            expireNext = false;
            handler.resolve(Response(requestOptions: options, statusCode: 401));
            return;
          }
          final result = await respond(
            options.uri.path,
            options.method,
            options.data,
          );
          handler.resolve(
            Response(
              requestOptions: options,
              statusCode: result is ApiError
                  ? (result as ApiError).statusCode
                  : 200,
              data: {'success': result.isSuccess, 'data': result.data},
            ),
          );
        },
      ),
    );

  Map<String, dynamic> permission = {
    'can_call': false,
    'can_request': true,
    'status': 'no_permission',
    'reason': null,
  };
  bool identityOffline = false;
  bool denied = false;

  /// The name Wattisend knows; without the key, a server that has none.
  Map<String, dynamic> known = {};
  bool mine = false;
  bool window = true;
  bool writable = false;
  bool failNext = false;
  final writes = <Map<String, dynamic>>[];
  final uploads = <FormData>[];

  /// What the agent sent, without the read receipts.
  Iterable<Map<String, dynamic>> get sent =>
      writes.where((w) => w['operation'] != 'read');

  @override
  Future<ApiResult<T>> request<T>({
    String? baseUrl,
    required String path,
    required HttpMethod method,
    required JsonParser<T> fromJson,
    Object? data,
    Map<String, dynamic>? queryParameters,
    Map<String, String>? headers,
    String? dataKey,
    List<MetadataConfig> metadataConfigs = const [],
    JsonParser<dynamic>? itemFromJson,
    List<String>? listPath,
  }) async {
    expectSync(path, 'messaging/whatsapp/identity');
    expectSync(method, HttpMethod.post);
    expectSync(dataKey, 'data');
    if (identityOffline) {
      return ApiError<T>(message: 'offline', statusCode: 503);
    }
    return ApiSuccess(
      data: fromJson({'token': 'jwt-${++identities}'}),
      statusCode: 200,
    );
  }

  Future<ApiResult<Map<String, dynamic>>> respond(
    String path,
    String method,
    dynamic data,
  ) async {
    if (path.endsWith('/media')) {
      uploads.add(data as FormData);
      return const ApiSuccess(data: ({'asset_id': 'asset'}), statusCode: 200);
    }
    if (method == 'POST') {
      final body = data as Map<String, dynamic>;
      writes.add(body);
      if (failNext) {
        failNext = false;
        return const ApiError<Map<String, dynamic>>(
          message: 'lost',
          statusCode: 503,
        );
      }
      if (body['operation'] == 'takeover') mine = true;
      if (body['operation'] == 'resume') mine = false;
      return const ApiSuccess(data: ({'message_id': 'id'}), statusCode: 200);
    }
    reads++;
    expectSync(method, 'GET');

    if (denied) {
      return const ApiError<Map<String, dynamic>>(
        message: 'Denied',
        statusCode: 403,
      );
    }
    return ApiSuccess(
      data: path.endsWith('/me')
          ? {'permissions': permissions, 'socket_io': socketEnabled, ...known}
          : path.endsWith('/templates')
          ? {
              'items': [
                {
                  'name': 'suivi_commande',
                  'language': 'fr',
                  'body': 'Bonjour {{1}}, votre commande est prête.',
                  'variables': ['1'],
                  'sendable': true,
                },
              ],
            }
          : path.endsWith('/call-permission')
          ? permission
          : path.endsWith('/agents')
          ? {
              'items': [
                {'id': 'agent-id', 'email': 'agent@test.dev'},
              ],
            }
          : {
              'can_reply': writable,
              'native_replies': true,
              'attachments': true,
              'mine': mine,
              'state': mine ? 'human' : 'bot',
              'window_open': window,
              'contact': {'name': 'Afi', 'phone': '22890000000'},
              'items': [
                if (path.endsWith('/messages')) ...[
                  {
                    'id': 'reply',
                    'direction': 'outbound',
                    'text': 'Merci',
                    'status': 'sent',
                    'at': '2026-12-12T10:02:00Z',
                  },
                  {
                    'id': 'second',
                    'direction': 'inbound',
                    'text': 'Ma livraison',
                    'at': '2026-12-12T10:01:00Z',
                  },
                  {
                    'id': 'm',
                    'direction': 'inbound',
                    'text': 'Bonjour',
                    'at': '2026-12-12T10:00:00Z',
                  },
                ] else
                  {'id': 'a', 'name': 'Afi', 'unread': 1},
              ],
            },
      statusCode: 200,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A device that keeps nothing: widget tests cannot wait for real files.
final noStorage = whatsAppStoreProvider.overrideWithValue(
  WhatsAppStore(root: () => Future.error('no storage')),
);

/// No 01 Chat conversation beside the WhatsApp ones.
class _NoQueue extends SupportQueue {
  @override
  Future<List<ConversationListEntry>> build() async => const [];
}

final noQueue = supportQueueProvider.overrideWith(_NoQueue.new);

/// Tests announce every change themselves.
final noPoll = whatsAppPollProvider.overrideWithValue(null);

/// [home] with the routes a WhatsApp conversation leads to.
Widget whatsAppHost(ProviderContainer container, Widget home) =>
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(
        debugShowCheckedModeBanner: false,
        locale: const Locale('fr'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        routerConfig: GoRouter(
          routes: [
            GoRoute(path: '/', builder: (_, _) => home),
            GoRoute(
              path: AppUiRoute.conversationDetail,
              builder: (_, state) {
                final extra = state.extra as Map<String, dynamic>?;
                return WhatsAppThread(
                  thread: state.pathParameters['id']!.substring(3),
                  name: extra?['contactName'] as String?,
                  messageId: extra?['messageId'] as String?,
                );
              },
            ),
            GoRoute(
              path: AppUiRoute.search,
              builder: (_, state) => SearchScreen(
                conversationId: state.uri.queryParameters['thread'],
                initialFilter: MessageFilter.values.byName(
                  state.uri.queryParameters['filter'] ?? 'all',
                ),
              ),
            ),
            GoRoute(
              path: AppUiRoute.threadMedia,
              builder: (_, state) =>
                  ThreadMediaScreen(args: state.extra! as ThreadMediaArgs),
            ),
            GoRoute(
              path: AppUiRoute.messageInfo,
              builder: (_, state) =>
                  MessageInfoScreen(args: state.extra! as MessageInfoArgs),
            ),
          ],
        ),
      ),
    );

void main() {
  FlavorConfig.flavor = Flavor.development;
  setUp(() => SharedPreferences.setMockInitialValues({}));
  test(
    'Socket.IO renews on reconnect, refreshes grants on change and closes on revocation',
    () async {
      final client = FakeClient()..socketEnabled = true;
      final updates = WhatsAppUpdates();
      final events = <String>[];
      final sub = updates.changes.stream.listen(events.add);
      final socket = TestSocket();
      late Function auth;
      final session = WattisendSession(
        client,
        client.direct,
        updates,
        () => true,
        socketFactory: (url, options) {
          expectSync(url, 'https://api-dev.wattisend.com');
          expectSync(options['path'], '/ws/connect/socket.io');
          expectSync(options['transports'], ['websocket']);
          auth = options['auth'];
          return socket;
        },
      );
      addTearDown(session.dispose);
      await session.refreshPermissions();
      final tokens = <String>[];
      void done(dynamic data) => tokens.add(data['token']);
      await auth(done);
      await auth(done);
      expect(tokens, ['jwt-1', 'jwt-2']);
      socket.handlers['connect.changed']!(null);
      await Future<void>.delayed(const Duration(milliseconds: 350));
      expect(events, ['*']);
      client.permissions = [];
      socket.handlers['connect.changed']!(null);
      await Future<void>.delayed(const Duration(milliseconds: 350));
      expect(socket.disposed, isTrue);
      expect(session.permissions, isEmpty);
      expect((await session.request('conversations')).isError, isTrue);
      await sub.cancel();
      await updates.changes.close();
    },
  );

  test('the agent gives their name once, when Wattisend has none', () async {
    final client = FakeClient();
    WattisendSession open() {
      final session = WattisendSession(
        client,
        client.direct,
        WhatsAppUpdates(),
        () => true,
        name: () => 'Kofi Mensah',
      );
      addTearDown(session.dispose);
      return session;
    }

    await open().refreshPermissions();
    client.known = {'name': 'Kofi, accueil'};
    await open().refreshPermissions();
    await Future<void>.delayed(Duration.zero);
    expect(client.writes, isEmpty);

    client.known = {'name': null};
    final session = open();
    await session.refreshPermissions();
    await session.refreshPermissions();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(client.writes, [
      {'name': 'Kofi Mensah'},
    ]);
    expect(client.requests.last.uri.path, '/api/v1/connect/me');
  });

  test('A refused socket keeps the inbox open and reconnects later', () async {
    final client = FakeClient()..socketEnabled = true;
    final updates = WhatsAppUpdates();
    final sockets = <TestSocket>[];
    final session = WattisendSession(
      client,
      client.direct,
      updates,
      () => true,
      socketRetry: const Duration(milliseconds: 20),
      socketFactory: (_, _) {
        sockets.add(TestSocket());
        return sockets.last;
      },
    );
    addTearDown(session.dispose);
    await session.refreshPermissions();
    sockets.single.active = false;
    sockets.single.handlers['connect_error']!({'message': 'Unauthorized'});
    expect(sockets.single.disposed, isTrue);
    expect(session.permissions, contains('read'));
    expect((await session.request('conversations')).isSuccess, isTrue);
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(sockets, hasLength(2));
    client.denied = true;
    sockets.last.active = false;
    sockets.last.handlers['connect_error']!({'message': 'Unauthorized'});
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(session.permissions, isEmpty);
    expect(session.temporarilyUnavailable, isFalse);
    expect(sockets, hasLength(2));
    await updates.changes.close();
  });

  test('coming back in front opens a new connection at once', () async {
    final client = FakeClient()..socketEnabled = true;
    final updates = WhatsAppUpdates();
    final sockets = <TestSocket>[];
    final session = WattisendSession(
      client,
      client.direct,
      updates,
      () => true,
      socketFactory: (_, _) {
        sockets.add(TestSocket());
        return sockets.last;
      },
    );
    addTearDown(session.dispose);
    await session.refreshPermissions();
    // The system froze the first one: it still says that it is open.
    await session.wake();
    expect(sockets, hasLength(2));
    expect(sockets.first.disposed, isTrue);
    expect(sockets.last.disposed, isFalse);
    expect(client.identities, 1, reason: 'the identity is still valid');
    await updates.changes.close();
  });

  testWidgets('01 Chat motif follows light and dark mode', (tester) async {
    for (final dark in [false, true]) {
      await tester.pumpWidget(
        Theme(
          data: dark ? ThemeData.dark() : ThemeData.light(),
          child: const Directionality(
            textDirection: TextDirection.ltr,
            child: Stack(children: [ChatPattern()]),
          ),
        ),
      );
      final image = tester.widget<Image>(find.byType(Image));
      expect(
        (image.image as AssetImage).assetName,
        dark ? AppImages.chatPatternDark : AppImages.chatPatternLight,
      );
      expect(image.repeat, ImageRepeat.repeat);
    }
  });
  test(
    'identity outages stay retryable while missing read permission stays hidden',
    () async {
      final client = FakeClient()..identityOffline = true;
      final updates = WhatsAppUpdates();
      final session = WattisendSession(
        client,
        client.direct,
        updates,
        () => true,
      );
      await session.refreshPermissions();
      expect(session.temporarilyUnavailable, isTrue);
      expect(session.permissions, isEmpty);
      client.identityOffline = false;
      client.permissions = [];
      final denied = WattisendSession(
        client,
        client.direct,
        updates,
        () => true,
      );
      await denied.refreshPermissions();
      expect(denied.temporarilyUnavailable, isFalse);
      expect(denied.permissions, isEmpty);
      await updates.changes.close();
    },
  );
  testWidgets('WhatsApp conversations join the inbox and follow its search', (
    tester,
  ) async {
    final client = FakeClient();
    final scope = ProviderContainer(
      overrides: [
        apiClientProvider.overrideWithValue(client),
        wattisendDioProvider.overrideWithValue(client.direct),
        noStorage,
        noQueue,
        noPoll,
      ],
    );
    addTearDown(scope.dispose);
    scope
        .read(currentUserProvider.notifier)
        .set(
          const UserEntity(
            id: '1',
            email: 'test@example.test',
            firstName: 'A',
            lastName: 'B',
            role: UserRole.delivery,
          ),
        );
    // The unread dot of the tabs pulses for ever otherwise.
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pumpWidget(whatsAppHost(scope, const ConversationsScreen()));
    await tester.pumpAndSettle();
    expect(find.byType(InboxConversationTile), findsOneWidget);
    expect(client.identities, 1);
    expect(client.requests.map((r) => r.uri.pathSegments.last), [
      'me',
      'conversations',
      // Read ahead, so that the conversation opens with its messages.
      'messages',
    ]);
    expect(client.requests.last.uri.queryParameters['images'], 'none');
    client.expireNext = true;

    final retry = scope
        .read(wattisendSessionProvider)!
        .request('conversations');
    await tester.pumpAndSettle();
    expect((await retry).isSuccess, isTrue);
    expect(client.identities, 2);
    await tester.enterText(find.byType(TextField), 'xyz');
    await tester.pumpAndSettle();
    expect(find.text('Afi'), findsNothing);
    await tester.enterText(find.byType(TextField), 'afi');
    await tester.pumpAndSettle();
    expect(find.text('Afi'), findsOneWidget);
  });
  for (final role in [UserRole.delivery, UserRole.support]) {
    testWidgets('hide WhatsApp when access is denied for ${role.name}', (
      tester,
    ) async {
      final client = FakeClient()..permissions = [];
      final container = ProviderContainer(
        overrides: [
          apiClientProvider.overrideWithValue(client),
          wattisendDioProvider.overrideWithValue(client.direct),
          noStorage,
          noQueue,
          noPoll,
        ],
      );
      addTearDown(container.dispose);
      container
          .read(currentUserProvider.notifier)
          .set(
            UserEntity(
              id: '2',
              email: 'blocked@example.test',
              firstName: 'Test',
              lastName: 'B',
              role: role,
            ),
          );
      await tester.pumpWidget(
        whatsAppHost(container, const Scaffold(body: WhatsAppEntry())),
      );
      await tester.pumpAndSettle();
      expect(find.text('Wattisend'), findsNothing);
    });
  }
  testWidgets(
    'authorized agent reads a thread and loses its content on revocation',
    (tester) async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final client = FakeClient();
      final container = ProviderContainer(
        overrides: [
          apiClientProvider.overrideWithValue(client),
          wattisendDioProvider.overrideWithValue(client.direct),
          noStorage,
          noQueue,
          noPoll,
          appPlatformProvider.overrideWithValue(AppPlatform.android),
        ],
      );
      addTearDown(container.dispose);
      container
          .read(currentUserProvider.notifier)
          .set(
            const UserEntity(
              id: '1',
              email: 'agent@example.test',
              firstName: 'Agent',
              lastName: 'A',
              role: UserRole.support,
            ),
          );
      await tester.pumpWidget(
        whatsAppHost(container, const Scaffold(body: WhatsAppEntry())),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Wattisend'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Afi'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Bonjour', findRichText: true),
        findsOneWidget,
      );
      expect(find.byType(TextField), findsNothing);
      expect(find.byType(ChatPattern), findsOneWidget);
      expect(find.byType(StickyDateList), findsOneWidget);
      Finder bubble(String id) =>
          find.byWidgetPredicate((w) => w is ChatBubble && w.message.id == id);
      final first = tester.widget<ChatBubble>(bubble('m'));
      final second = tester.widget<ChatBubble>(bubble('second'));
      final reply = tester.widget<ChatBubble>(bubble('reply'));
      expect(first.isFirstOfGroup && !first.isLastOfGroup, isTrue);
      expect(!second.isFirstOfGroup && second.isLastOfGroup, isTrue);
      expect(
        reply.isFirstOfGroup && reply.isLastOfGroup && reply.message.isOutgoing,
        isTrue,
      );
      expect(
        tester.getTopLeft(bubble('m')).dy,
        lessThan(tester.getTopLeft(bubble('second')).dy),
      );
      expect(find.byType(ConversationHeader), findsOneWidget);
      expect(find.byIcon(Icons.refresh), findsNothing);
      final reads = client.reads;
      await tester.pump(const Duration(seconds: 65));
      expect(client.reads, reads);
      expect(find.byType(LinearProgressIndicator), findsNothing);
      Future<void> notifyThread() async {
        container.read(whatsappUpdatesProvider).changes.add('wa:a');
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pumpAndSettle();
      }

      client.writable = true;
      await notifyThread();
      await tester.tap(find.text('Prendre la main'));
      await tester.pumpAndSettle();
      expect(find.byType(MessageComposer), findsOneWidget);
      expect(find.byType(TextField), findsOneWidget);
      expect(
        tester
            .widget<EditableText>(find.byType(EditableText))
            .focusNode
            .hasFocus,
        isTrue,
      );
      await tester.tap(find.byTooltip('Ajouter une pièce jointe'));
      await tester.pumpAndSettle();
      final menu = tester.widget<AttachmentMenu>(find.byType(AttachmentMenu));
      expect(menu.choices, hasLength(8));
      expect(menu.choices.last.label, 'Modèle');
      expect(
        menu.choices.where((c) => c.action != null).length,
        greaterThanOrEqualTo(6),
      );
      expect(
        tester
            .widget<MessageComposer>(find.byType(MessageComposer))
            .onRecordVoice,
        isNotNull,
      );
      Navigator.of(tester.element(find.byType(AttachmentMenu))).pop();
      await tester.pumpAndSettle();
      await tester.drag(
        find.textContaining('Ma livraison', findRichText: true),
        const Offset(130, 0),
      );
      await tester.pumpAndSettle();
      MessageComposer composer() =>
          tester.widget<MessageComposer>(find.byType(MessageComposer));
      expect(composer().replyTo?.messageId, 'second');
      composer().onCancelReply!();
      await tester.pumpAndSettle();
      expect(composer().replyTo, isNull);
      await tester.longPress(
        find.textContaining('Bonjour', findRichText: true),
      );
      await tester.pumpAndSettle();
      final labels = AppLocalizations.of(
        tester.element(find.byType(MessageComposer)),
      )!;
      expect(find.text(labels.threadToolsCopy), findsOneWidget);
      await tester.tap(find.text(labels.threadToolsReply));
      await tester.pumpAndSettle();
      expect(composer().replyTo?.messageId, 'm');
      await tester.enterText(find.byType(TextField), 'Bonjour Afi');
      await tester.pumpAndSettle();
      client.failNext = true;
      await tester.tap(find.byTooltip('Envoyer'));
      await tester.pumpAndSettle();
      // The message shows at once, says why it stayed, and leaves on a tap.
      expect(find.text('Écrire un message…'), findsOneWidget);
      expect(composer().replyTo, isNull);
      expect(find.textContaining('Envoi non confirmé'), findsOneWidget);
      final failed = client.sent.last;
      expect(failed['text'], 'Bonjour Afi');
      expect(failed['reply_to'], 'm');
      await tester.tap(find.textContaining('Envoi non confirmé'));
      await tester.pumpAndSettle();
      expect(client.sent.last['request_id'], failed['request_id']);
      expect(client.sent.last['reply_to'], 'm');
      expect(find.textContaining('Envoi non confirmé'), findsNothing);

      // The tap asks a customer who has not allowed calls, with no other step.
      await tester.tap(find.byTooltip('Appeler'));
      await tester.pumpAndSettle();
      expect(client.sent.last['operation'], 'call_permission');
      expect(find.textContaining('Demande envoyée'), findsOneWidget);
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      // A second tap says it was already asked, and sends nothing more.
      client.permission = {
        'can_call': false,
        'can_request': false,
        'status': 'pending',
        'reason': null,
      };
      final before = client.sent.length;
      await tester.tap(find.byTooltip('Appeler'));
      await tester.pumpAndSettle();
      expect(client.sent.length, before);
      expect(find.textContaining('déjà été envoyée'), findsOneWidget);
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      // The name opens the contact, the avatar its photo.
      await tester.tap(
        find.descendant(
          of: find.byType(ConversationHeader),
          matching: find.text('Afi'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(WhatsAppContactScreen), findsOneWidget);
      expect(find.text('+228 90 00 00 00'), findsOneWidget);
      Navigator.of(tester.element(find.byType(WhatsAppContactScreen))).pop();
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(ConversationHeader),
          matching: find.byType(InboxAvatar),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byTooltip(labels.avatarCardMessage), findsOneWidget);
      await tester.tap(find.byTooltip(labels.avatarCardMessage));
      await tester.pumpAndSettle();

      client.window = false;
      await notifyThread();
      expect(find.byType(MessageComposer), findsOneWidget);
      expect(find.byType(TextField), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Brouillon');
      await tester.pumpAndSettle();
      expect(find.byTooltip('Envoyer'), findsNothing);
      expect(find.textContaining('Fenêtre de réponse fermée'), findsOneWidget);
      // Out of the reply window, a template still reaches the customer.
      await tester.tap(find.text('Envoyer un modèle'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Suivi commande'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('template-1')), 'Afi');
      await tester.pumpAndSettle();
      expect(
        find.text('Bonjour Afi, votre commande est prête.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Envoyer le modèle'));
      await tester.pumpAndSettle();
      expect(client.sent.last['operation'], 'template');
      expect(client.sent.last['template'], {
        'name': 'suivi_commande',
        'language': 'fr',
        'values': {'1': 'Afi'},
      });
      await tester.tap(find.text('Rendre la main à l’IA'));
      await tester.pumpAndSettle();
      expect(client.mine, false);
      expect(find.byType(TextField), findsNothing);
      await tester.tap(find.byTooltip(labels.threadToolsMore));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Attribuer la conversation'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('agent@test.dev'));
      await tester.pumpAndSettle();
      expect(client.sent.last['operation'], 'assign');
      expect(client.sent.last['agent_id'], 'agent-id');
      client.permissions = ['read', 'send'];
      client.mine = true;
      client.window = true;
      final refresh1 = container
          .read(wattisendSessionProvider)!
          .refreshPermissions();
      await tester.pumpAndSettle();
      await refresh1;
      await notifyThread();
      expect(find.byType(MessageComposer), findsOneWidget);
      expect(find.byTooltip('Ajouter une pièce jointe'), findsNothing);
      expect(find.text('Rendre la main à l’IA'), findsNothing);
      client.permissions = ['read'];
      final refresh2 = container
          .read(wattisendSessionProvider)!
          .refreshPermissions();
      await tester.pumpAndSettle();
      await refresh2;
      await notifyThread();
      expect(find.byType(MessageComposer), findsNothing);
      client.denied = true;
      await notifyThread();
      expect(find.textContaining('Bonjour', findRichText: true), findsNothing);
      expect(find.text('Accès indisponible'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
