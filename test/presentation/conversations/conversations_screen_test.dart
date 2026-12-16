import 'package:flutter/cupertino.dart'
    show CupertinoIcons, CupertinoSlidingSegmentedControl;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:go_router/go_router.dart';
import 'package:supplies_chat_app/core/abstract/failure.dart';
import 'package:supplies_chat_app/core/constants/app_ui_route.dart';
import 'package:supplies_chat_app/core/l10n/generated/app_localizations.dart';
import 'package:supplies_chat_app/core/platform/app_platform.dart';
import 'package:supplies_chat_app/core/platform/platform_ui_provider.dart';
import 'package:supplies_chat_app/core/providers/location/location_provider.dart';
import 'package:supplies_chat_app/core/providers/messaging/message_provider.dart';
import 'package:supplies_chat_app/core/providers/messaging/pinned_provider.dart';
import 'package:supplies_chat_app/core/providers/messaging/support_provider.dart';
import 'package:supplies_chat_app/core/providers/messaging/thread_snapshot_store.dart';
import 'package:supplies_chat_app/core/providers/realtime/realtime_provider.dart';
import 'package:supplies_chat_app/core/services/current_location_service.dart';
import 'package:supplies_chat_app/core/utils/chat_location_message.dart';
import 'package:supplies_chat_app/domain/entity/auth/user_entity.dart';
import 'package:supplies_chat_app/domain/entity/auth/user_role.dart';
import 'package:supplies_chat_app/domain/entity/messaging/conversation_list_entry.dart';
import 'package:supplies_chat_app/domain/entity/messaging/message_entity.dart';
import 'package:supplies_chat_app/domain/entity/messaging/support_ticket_entity.dart';
import 'package:supplies_chat_app/domain/repository/messaging/message_repository.dart';
import 'package:supplies_chat_app/presentation/pages/conversation_detail/conversation_detail_screen.dart';
import 'package:supplies_chat_app/presentation/pages/conversations/conversations_screen.dart';
import 'package:supplies_chat_app/presentation/pages/conversations/widgets/conversation_row.dart';
import 'package:supplies_chat_app/presentation/widgets/search/custom_search_bar.dart';

import '../../core/messaging/thread_reliability_test.dart' as thread_fixtures;
import '../../helpers/test_environment.dart';

const _location = ChatLocation(latitude: 6.1319, longitude: 1.2228);

ConversationListEntry _ticket(
  String id,
  String name,
  String subject, {
  String? orderId,
  int unread = 0,
}) => ConversationListEntry.fromTicket(
  SupportTicketEntity(
    id: 'ticket-$id',
    conversationId: id,
    subject: subject,
    description: '',
    status: TicketStatus.open,
    priority: TicketPriority.medium,
    category: 'general',
    updatedAt: DateTime.utc(2026),
    lastMessage: 'New request from $name',
    lastMessageType: 'text',
    orderId: orderId,
    unreadCount: unread,
    author: UserEntity(
      id: 'user-$id',
      firstName: name,
      lastName: '',
      email: '',
      role: UserRole.client,
    ),
  ),
);

class _Queue extends SupportQueue {
  _Queue(this.calls);

  final List<String> calls;

  @override
  Future<List<ConversationListEntry>> build() async => [
    _ticket('client', 'Kofi', 'Message direct client', unread: 2),
    _ticket('order', 'Ama', 'Commande 01-ORD 1', orderId: 'order-id'),
    _ticket('express', 'Nora', 'Demande express'),
    ConversationListEntry(
      conversationId: 'dm',
      title: 'Real Driver',
      preview: 'An existing direct message',
      date: DateTime.utc(2026),
    ),
  ];

  @override
  Future<bool> join({required String ticketId, required String agentId}) async {
    calls.add('claim:$ticketId:$agentId');
    return true;
  }
}

class _Pins extends PinnedConversations {
  @override
  Set<String> build() => {};
}

class _Events extends thread_fixtures.FakeEvents {
  @override
  Future<void> setTyping(String id, {required bool isTyping}) async {}
}

class _Messages extends thread_fixtures.FakeMessages {
  SendMessageParams? sent;

  @override
  Future<Either<Failure, MessageEntity>> sendMessage(
    SendMessageParams params,
  ) async {
    sent = params;
    calls.add('send');
    return Right(
      MessageEntity(
        id: 'shared-location',
        conversationId: params.conversationId,
        senderId: 'me',
        content: params.content,
        type: params.type,
        delivery: MessageDelivery.sent,
        sentAt: DateTime.utc(2026, 11),
      ),
    );
  }
}

class _CurrentLocation extends CurrentLocationService {
  _CurrentLocation() : super(platform: TargetPlatform.android);

  @override
  Future<CurrentLocationResult> locate() async =>
      const LocationFound(_location, accuracyMeters: 5);
}

void main() {
  setUpAll(setUpTestEnvironment);

  testWidgets(
    'pins survive restart and shortcuts open the correct conversation',
    (tester) async {
      tester.view.physicalSize = const Size(402, 874);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      Future<GoRouter> launchInbox() async {
        await tester.pumpWidget(const SizedBox.shrink());
        final router = GoRouter(
          routes: [
            GoRoute(path: '/', builder: (_, _) => const ConversationsScreen()),
            GoRoute(
              path: AppUiRoute.conversationDetail,
              builder: (_, state) =>
                  Scaffold(body: Text(state.pathParameters['id']!)),
            ),
          ],
        );
        addTearDown(router.dispose);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appPlatformProvider.overrideWithValue(AppPlatform.android),
              currentUserIdProvider.overrideWithValue('me'),
              supportQueueProvider.overrideWith(() => _Queue([])),
            ],
            child: MaterialApp.router(
              routerConfig: router,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              locale: const Locale('fr'),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(disableAnimations: true),
                child: child!,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        return router;
      }

      Iterable<String> rowIds() => tester
          .widgetList<ConversationRow>(find.byType(ConversationRow))
          .map((row) => row.data.id);
      final shortcut = find.descendant(
        of: find.byType(SliverPersistentHeader),
        matching: find.text('Nora'),
      );

      await launchInbox();
      expect(rowIds(), ['order', 'express']);
      await tester.longPress(find.text('Nora'));
      await tester.pumpAndSettle();
      expect(find.byIcon(CupertinoIcons.pin_fill), findsOneWidget);
      await tester.tap(find.text('Épingler'));
      await tester.pumpAndSettle();
      expect(rowIds(), ['express', 'order']);
      expect(find.byIcon(CupertinoIcons.pin_fill), findsOneWidget);
      expect(shortcut, findsOneWidget);

      await tester.enterText(find.byType(TextField), 'Ama');
      await tester.pumpAndSettle();
      expect(shortcut, findsNothing);
      expect(rowIds(), ['order']);
      await tester.enterText(find.byType(TextField), '');
      await tester.pumpAndSettle();
      expect(shortcut, findsOneWidget);

      await tester.tap(find.text('Direct'));
      await tester.pumpAndSettle();
      expect(shortcut, findsNothing);
      expect(find.byIcon(CupertinoIcons.pin_fill), findsNothing);

      final router = await launchInbox();
      expect(rowIds(), ['express', 'order']);
      await tester.tap(shortcut);
      await tester.pumpAndSettle();
      expect(find.text('express'), findsOneWidget);
      router.pop();
      await tester.pumpAndSettle();

      await tester.longPress(shortcut);
      await tester.pumpAndSettle();
      expect(find.byIcon(CupertinoIcons.pin_slash), findsOneWidget);
      await tester.tap(find.text('Désépingler'));
      await tester.pumpAndSettle();
      expect(shortcut, findsNothing);
      expect(rowIds(), ['order', 'express']);
      await launchInbox();
      expect(find.byIcon(CupertinoIcons.pin_fill), findsNothing);
      expect(shortcut, findsNothing);
    },
  );

  for (final platform in [AppPlatform.android, AppPlatform.ios]) {
    testWidgets('${platform.name} routes a client ticket through Direct', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(402, 874);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final events = _Events();
      addTearDown(events.changes.close);
      addTearDown(events.messages.close);
      final messages = _Messages();
      final router = GoRouter(
        routes: [
          GoRoute(path: '/', builder: (_, _) => const ConversationsScreen()),
          GoRoute(
            path: AppUiRoute.conversationDetail,
            builder: (_, state) => ConversationDetailScreen(
              conversationId: state.pathParameters['id']!,
              contactName: (state.extra as Map<String, dynamic>)['contactName'],
            ),
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appPlatformProvider.overrideWithValue(platform),
            currentUserIdProvider.overrideWithValue('me'),
            supportQueueProvider.overrideWith(() => _Queue(messages.calls)),
            pinnedConversationsProvider.overrideWith(_Pins.new),
            currentLocationServiceProvider.overrideWithValue(
              _CurrentLocation(),
            ),
            messageEventsProvider.overrideWithValue(events),
            messageRepositoryProvider.overrideWithValue(messages),
            threadSnapshotStoreProvider.overrideWithValue(
              ThreadSnapshotStore(
                root: () async =>
                    throw UnsupportedError('No disk in widget test'),
              ),
            ),
            for (final id in ['client', 'order', 'express', 'dm'])
              typingUsersProvider(id).overrideWith((_) => Stream.value({})),
            conversationPresenceProvider(
              'client',
            ).overrideWith((_) => Stream.value({})),
          ],
          child: MaterialApp.router(
            routerConfig: router,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('en'),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: true),
              child: child!,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final tabs = find.byType(CupertinoSlidingSegmentedControl<bool>);
      expect(
        tester.getTopLeft(find.byType(CustomSearchBar)).dy -
            tester.getBottomLeft(tabs).dy,
        12,
      );
      expect(find.text('Ama'), findsOneWidget);
      expect(find.text('Nora'), findsOneWidget);
      expect(find.text('Kofi'), findsNothing);
      expect(find.byKey(const ValueKey('support-unread')), findsNothing);
      expect(find.byKey(const ValueKey('direct-unread')), findsOneWidget);

      await tester.tap(find.text('Direct'));
      await tester.pumpAndSettle();
      expect(find.text('Ama'), findsNothing);
      expect(find.text('Nora'), findsNothing);
      expect(find.text('Kofi'), findsOneWidget);
      expect(find.text('Real Driver'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'request FROM KOFI');
      await tester.pumpAndSettle();
      expect(find.text('Kofi'), findsOneWidget);
      expect(find.text('Real Driver'), findsNothing);
      await tester.tap(find.text('Kofi'));
      await tester.pumpAndSettle();
      expect(
        router.state.uri.path,
        AppUiRoute.conversationDetailPath('client'),
      );
      expect(find.byType(ConversationDetailScreen), findsOneWidget);
      expect(messages.calls, isEmpty);

      await tester.tap(find.byTooltip('Ajouter une pièce jointe'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Send my location'));
      await tester.pumpAndSettle();
      expect(find.text('Send your location?'), findsOneWidget);
      expect(messages.calls, isEmpty);

      await tester.tap(find.text('Send'));
      await tester.pumpAndSettle();
      expect(messages.calls, ['claim:ticket-client:me', 'send']);
      expect(messages.sent?.conversationId, 'client');
      expect(messages.sent?.type, MessageType.text);
      expect(ChatLocation.tryParse(messages.sent?.content), _location);
      expect(find.text(_location.coordinatesText), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });
  }
}
