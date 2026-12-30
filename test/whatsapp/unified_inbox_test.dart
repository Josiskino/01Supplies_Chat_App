import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supplies_chat_app/core/platform/app_platform.dart';
import 'package:supplies_chat_app/core/platform/platform_ui_provider.dart';
import 'package:supplies_chat_app/core/providers/auth/auth_provider.dart';
import 'package:supplies_chat_app/core/providers/messaging/support_provider.dart';
import 'package:supplies_chat_app/core/providers/request/api_provider.dart';
import 'package:supplies_chat_app/core/services/wattisend_session.dart';
import 'package:supplies_chat_app/core/utils/api_types.dart';
import 'package:supplies_chat_app/core/whatsapp/whatsapp_repository.dart';
import 'package:supplies_chat_app/core/whatsapp/whatsapp_store.dart';
import 'package:supplies_chat_app/domain/entity/auth/user_entity.dart';
import 'package:supplies_chat_app/domain/entity/auth/user_role.dart';
import 'package:supplies_chat_app/domain/entity/messaging/conversation_list_entry.dart';
import 'package:supplies_chat_app/flavors.dart';
import 'package:supplies_chat_app/presentation/pages/conversations/conversations_screen.dart';
import 'package:supplies_chat_app/presentation/pages/conversations/widgets/conversation_row.dart';
import 'package:supplies_chat_app/presentation/shared/models/inbox_source.dart';
import 'package:supplies_chat_app/presentation/widgets/inbox/waiting_customers.dart';
import 'package:supplies_chat_app/presentation/widgets/search/custom_search_bar.dart';

import 'inbox_test.dart';

ConversationListEntry entry(
  String id,
  DateTime date, {
  bool support = false,
  int unread = 0,
}) => ConversationListEntry(
  conversationId: id,
  title: id,
  preview: 'Message de $id',
  date: date,
  isSupport: support,
  unreadCount: unread,
);

/// Two pages of Wattisend conversations.
class _Pages extends FakeClient {
  bool offline = false;
  int pages = 0;

  /// Left to the team by the assistant, further than the pages read.
  List<Map<String, dynamic>> waiting = [];

  static Map<String, dynamic> _row(String id, DateTime at, [int unread = 0]) =>
      {
        'id': id,
        'name': id,
        'preview': 'Message de $id',
        'last_at': at.toIso8601String(),
        'unread': unread,
      };

  @override
  Future<ApiResult<Map<String, dynamic>>> respond(
    String path,
    String method,
    dynamic data,
  ) async {
    if (!path.endsWith('/conversations')) {
      return super.respond(path, method, data);
    }
    if (offline) {
      return const ApiError<Map<String, dynamic>>(
        message: 'offline',
        statusCode: 503,
      );
    }
    pages++;
    final older = requests.last.uri.queryParameters['cursor'] != null;
    return ApiSuccess(
      data: {
        'items': older
            ? [_row('wa-old', _at(6))]
            : [_row('wa-new', _at(10), 2), _row('wa-mid', _at(8))],
        'next_cursor': older ? null : 'next',
        if (!older) 'waiting': waiting,
      },
      statusCode: 200,
    );
  }
}

DateTime _at(int hour) => DateTime.utc(2026, 12, 20, hour);

class _Queue extends SupportQueue {
  _Queue(this.entries);

  final List<ConversationListEntry>? entries;

  @override
  Future<List<ConversationListEntry>> build() async =>
      entries ?? (throw Exception('down'));
}

final _chat = [
  entry('direct-new', _at(11)),
  entry('support-mid', _at(9), support: true, unread: 1),
  entry('direct-old', _at(7)),
  entry('support-old', _at(5), support: true),
];

Future<ProviderContainer> _open(
  WidgetTester tester,
  FakeClient client,
  List<ConversationListEntry>? chat,
) async {
  tester.view.physicalSize = const Size(360, 780);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
  final container = ProviderContainer(
    retry: (_, _) => null,
    overrides: [
      apiClientProvider.overrideWithValue(client),
      wattisendDioProvider.overrideWithValue(client.direct),
      appPlatformProvider.overrideWithValue(AppPlatform.android),
      supportQueueProvider.overrideWith(() => _Queue(chat)),
      whatsAppStoreProvider.overrideWithValue(
        WhatsAppStore(root: () => Future.error('no storage')),
      ),
      noPoll,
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
  await tester.pumpWidget(whatsAppHost(container, const ConversationsScreen()));
  await tester.pumpAndSettle();
  return container;
}

List<String> _rows(WidgetTester tester) => [
  for (final row in tester.widgetList<ConversationRow>(
    find.byType(ConversationRow),
  ))
    row.data.name,
];

void main() {
  FlavorConfig.flavor = Flavor.development;
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('older chats wait for the Wattisend conversations around them', () {
    final whatsApp = [entry('wa:1', _at(10)), entry('wa:2', _at(8))];
    List<String> ids({required bool olderToCome, String? pinned}) => [
      for (final e in mergeInboxes(
        _chat,
        whatsApp,
        olderToCome: olderToCome,
        alwaysShow: (e) => e.conversationId == pinned,
      ))
        e.conversationId,
    ];
    expect(ids(olderToCome: true), [
      'direct-new',
      'wa:1',
      'support-mid',
      'wa:2',
    ]);
    expect(ids(olderToCome: true, pinned: 'support-old').last, 'support-old');
    expect(ids(olderToCome: false), [
      'direct-new',
      'wa:1',
      'support-mid',
      'wa:2',
      'direct-old',
      'support-old',
    ]);
    // Nothing received from Wattisend holds nothing back.
    expect(mergeInboxes(_chat, const [], olderToCome: true), hasLength(4));
  });

  testWidgets('one list mixes the three sources by time and names them', (
    tester,
  ) async {
    await _open(tester, _Pages(), _chat);
    expect(_rows(tester), [
      'direct-new',
      'wa-new',
      'support-mid',
      'wa-mid',
      'direct-old',
      'wa-old',
      'support-old',
    ]);
    expect(find.text('Wattisend · '), findsNWidgets(3));
    expect(find.text('Support · '), findsNWidgets(2));
    expect(find.text('Direct · '), findsNWidgets(2));
    // Nothing to choose between: no tab.
    expect(find.text('Wattisend'), findsNothing);
    expect(find.text('Direct'), findsNothing);

    await tester.tap(find.text('Non lues'));
    await tester.pumpAndSettle();
    expect(_rows(tester), ['wa-new', 'support-mid']);

    expect(tester.takeException(), isNull);
  });

  testWidgets('a customer nobody answers stays in sight until somebody does', (
    tester,
  ) async {
    Map<String, dynamic> left(String id, DateTime at, String kind) => {
      ..._Pages._row(id, at),
      'state': kind == 'waiting' ? 'waiting_human' : 'human',
      'holder': {'kind': kind, 'name': null},
    };
    final client = _Pages()
      ..waiting = [
        left('wa-recent', _at(4), 'waiting'),
        left('wa-forgotten', _at(1), 'waiting'),
      ];
    final container = await _open(tester, client, _chat);
    List<String> cards() => [
      for (final card
          in tester
              .widget<WaitingCustomers>(find.byType(WaitingCustomers))
              .customers)
        card.name,
    ];
    // The longest wait first, though the list did not reach them.
    expect(cards(), ['wa-forgotten', 'wa-recent']);
    expect(find.text('2 clients attendent l’équipe'), findsOneWidget);

    // Neither a filter, nor a search, nor the scroll hides them.
    await tester.tap(find.text('Non lues'));
    await tester.enterText(find.byType(TextField), 'old');
    await tester.pumpAndSettle();
    expect(cards(), hasLength(2));
    await tester.enterText(find.byType(TextField), '');
    await tester.tap(find.text('Toutes'));
    await tester.pumpAndSettle();
    await tester.drag(
      find.byType(ConversationRow).first,
      const Offset(0, -400),
    );
    await tester.pumpAndSettle();
    expect(find.text('Répondre').hitTestable(), findsWidgets);

    // Somebody took the first one.
    client.waiting = [left('wa-recent', _at(4), 'waiting')];
    unawaited(container.read(whatsAppRepositoryProvider)!.refresh());
    await tester.pumpAndSettle();
    expect(cards(), ['wa-recent']);
    expect(find.text('Un client attend l’équipe'), findsOneWidget);
    client.waiting = [];
    unawaited(container.read(whatsAppRepositoryProvider)!.refresh());
    await tester.pumpAndSettle();
    expect(find.byType(WaitingCustomers), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the search covers every source', (tester) async {
    await _open(tester, _Pages(), _chat);
    // The field keeps its distance from the title bar.
    expect(
      tester.getTopLeft(find.byType(CustomSearchBar)).dy -
          tester.getBottomLeft(find.byType(AppBar)).dy,
      12,
    );
    await tester.enterText(find.byType(TextField), 'old');
    await tester.pumpAndSettle();
    expect(_rows(tester), ['direct-old', 'wa-old', 'support-old']);
  });

  testWidgets('chats stay readable while Wattisend is down, and it says so', (
    tester,
  ) async {
    await _open(tester, _Pages()..offline = true, _chat);
    expect(_rows(tester), [
      'direct-new',
      'support-mid',
      'direct-old',
      'support-old',
    ]);
    expect(find.textContaining('Wattisend hors connexion'), findsOneWidget);
  });

  testWidgets('Wattisend stays readable while the chats are down', (
    tester,
  ) async {
    final container = await _open(tester, _Pages(), null);
    expect(_rows(tester), ['wa-new', 'wa-mid', 'wa-old']);
    expect(
      find.textContaining('Support et messages directs indisponibles'),
      findsOneWidget,
    );
    // The queue retries by itself.
    container.dispose();
  });

  testWidgets('large text keeps every row within the screen', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final client = _Pages()
      ..waiting = [
        {
          ..._Pages._row('Une cliente au nom vraiment long', _at(4)),
          'state': 'waiting_human',
        },
      ];
    await _open(tester, client, _chat);
    expect(find.byType(WaitingCustomers), findsOneWidget);
    expect(find.text('Wattisend · '), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('without access to Wattisend the list keeps the other two', (
    tester,
  ) async {
    final client = _Pages()..permissions = [];
    await _open(tester, client, _chat);
    expect(find.textContaining('Wattisend'), findsNothing);
    expect(client.pages, 0);
    expect(_rows(tester), hasLength(4));
    expect(tester.takeException(), isNull);
  });
}
