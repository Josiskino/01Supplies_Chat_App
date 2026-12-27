import 'package:calls_domain/calls_domain.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:supplies_calls/support.dart'
    hide SupportCall, SupportCallActor, SupportCallContext, SupportCallStatus;
import 'package:supplies_chat_app/core/calls/agent_calls.dart';
import 'package:supplies_chat_app/core/constants/app_ui_route.dart';
import 'package:supplies_chat_app/core/l10n/generated/app_localizations.dart';
import 'package:supplies_chat_app/core/platform/app_platform.dart';
import 'package:supplies_chat_app/core/platform/platform_ui_provider.dart';
import 'package:supplies_chat_app/core/providers/auth/auth_provider.dart';
import 'package:supplies_chat_app/core/providers/request/api_provider.dart';
import 'package:supplies_chat_app/core/services/wattisend_session.dart';
import 'package:supplies_chat_app/core/utils/api_types.dart';
import 'package:supplies_chat_app/core/utils/chat_date_formatter.dart';
import 'package:supplies_chat_app/core/whatsapp/whatsapp_repository.dart';
import 'package:supplies_chat_app/data/models/messaging/message_model.dart';
import 'package:supplies_chat_app/domain/entity/auth/user_entity.dart';
import 'package:supplies_chat_app/domain/entity/auth/user_role.dart';
import 'package:supplies_chat_app/flavors.dart';
import 'package:supplies_chat_app/presentation/pages/calls/calls_screen.dart';
import 'package:supplies_chat_app/presentation/pages/calls/widgets/call_history_row.dart';
import 'package:supplies_chat_app/presentation/pages/conversation_detail/conversation_header.dart';
import 'package:supplies_chat_app/presentation/pages/conversation_detail/forward_messages_screen.dart';
import 'package:supplies_chat_app/presentation/pages/conversation_detail/widgets/call_trace.dart';
import 'package:supplies_chat_app/presentation/pages/conversation_detail/widgets/deleted_message.dart';
import 'package:supplies_chat_app/presentation/pages/conversation_detail/widgets/message_composer.dart';
import 'package:supplies_chat_app/presentation/pages/conversation_detail/widgets/message_selection.dart';
import 'package:supplies_chat_app/presentation/pages/conversation_detail/widgets/sticky_date_list.dart';
import 'package:supplies_chat_app/presentation/pages/whatsapp/whatsapp_inbox.dart';

import 'inbox_test.dart' show FakeClient, noPoll, noStorage;

/// The day of every message and call below.
final day = DateTime.now().subtract(const Duration(days: 1));
DateTime at(int hour, [int minute = 0]) =>
    DateTime(day.year, day.month, day.day, hour, minute);
String iso(int hour, [int minute = 0]) =>
    at(hour, minute).toUtc().toIso8601String();

Map<String, dynamic> whatsAppCall(
  String id,
  int hour, {
  String direction = 'inbound',
  String state = 'ended',
  int? seconds,
}) => {
  'id': id,
  'conversation_id': 'a',
  'name': 'Afi Mensah',
  'phone': '22890000000',
  'direction': direction,
  'state': state,
  'mine': true,
  'at': iso(hour),
  'answered_at': seconds == null ? null : iso(hour),
  'ended_at': iso(hour, 5),
  'duration_seconds': seconds,
};

/// A customer who called, was called back, and whose messages changed.
class RichClient extends FakeClient {
  RichClient() {
    mine = true;
    writable = true;
  }

  final answered = whatsAppCall('out', 11, direction: 'outbound', seconds: 125);
  final missed = whatsAppCall('missed', 9, state: 'missed');
  int olderCalls = 0;

  @override
  Future<ApiResult<Map<String, dynamic>>> respond(
    String path,
    String method,
    dynamic data,
  ) async {
    if (method == 'GET' && path.endsWith('/calls')) {
      olderCalls++;
      return ApiSuccess(
        statusCode: 200,
        data: {
          'items': [whatsAppCall('old', 6, seconds: 30)],
          'next_cursor': null,
        },
      );
    }
    final answer = await super.respond(path, method, data);
    if (method != 'GET' || answer.data == null) return answer;
    if (path.endsWith('/conversations')) {
      return ApiSuccess(
        statusCode: 200,
        data: {
          'items': [
            {
              'id': 'a',
              'name': 'Afi Mensah',
              'phone': '22890000000',
              'unread': 0,
              'preview': 'D’accord',
              'last_at': iso(12),
            },
          ],
          'calls': {
            'items': [answered, missed],
            'next_cursor': 'older',
          },
        },
      );
    }
    if (!path.endsWith('/messages')) return answer;
    return ApiSuccess(
      statusCode: 200,
      data: {
        ...answer.data!,
        'contact': {'name': 'Afi Mensah', 'phone': '22890000000'},
        'calls': [answered, missed],
        'items': [
          {
            'id': 'edited',
            'direction': 'outbound',
            'type': 'text',
            'author': 'team',
            'text': 'Nous livrons à 15 h.',
            'status': 'read',
            'at': iso(12),
            'edited_at': iso(12, 4),
            'sender': {'id': 'kofi', 'name': 'Kofi Mensah', 'mine': false},
          },
          {
            'id': 'mine',
            'direction': 'outbound',
            'type': 'text',
            'author': 'team',
            'text': 'Je vérifie le stock.',
            'status': 'read',
            'at': iso(11, 58),
            'sender': {'id': 'me', 'name': 'Agent', 'mine': true},
          },
          {
            'id': 'phone',
            'direction': 'outbound',
            'type': 'text',
            'author': 'team',
            'text': 'Un instant.',
            'status': 'read',
            'at': iso(11, 57),
            'reply_to': 'mine',
            'sender': null,
          },
          {
            'id': 'deleted',
            'direction': 'outbound',
            'type': 'revoked',
            'author': 'team',
            'status': 'read',
            'at': iso(10, 30),
            'deleted_at': iso(10, 42),
          },
          {
            'id': 'ai',
            'direction': 'outbound',
            'type': 'text',
            'author': 'ai',
            'text': 'Oui, il en reste douze.',
            'status': 'read',
            'at': iso(10, 1),
          },
          {
            'id': 'question',
            'direction': 'inbound',
            'type': 'text',
            'author': 'customer',
            'text': 'Avez-vous des ramettes ?',
            'at': iso(10),
          },
          {
            'id': 'hello',
            'direction': 'inbound',
            'type': 'text',
            'author': 'customer',
            'text': 'Bonjour',
            'at': iso(8),
          },
        ],
      },
    );
  }
}

/// A finished 01 Chat call at [hour], unanswered unless [answered].
SupportCall supportCall(String id, int hour, {bool answered = false}) {
  final start = at(hour);
  return SupportCall(
    id: id,
    caller: const SupportCallActor(
      id: 'client',
      name: 'Kossi Test',
      role: 'client',
    ),
    context: const SupportCallContext(
      conversationId: 'chat',
      reference: '01DEL-123',
      kind: 'delivery',
    ),
    status: answered ? SupportCallStatus.ended : SupportCallStatus.expired,
    createdAt: start,
    expiresAt: start.add(const Duration(seconds: 45)),
    acceptedAt: answered ? start.add(const Duration(seconds: 4)) : null,
    connectedAt: answered ? start.add(const Duration(seconds: 8)) : null,
    endedAt: start.add(const Duration(seconds: 73)),
    agentId: answered ? 'colleague' : null,
    agentName: answered ? 'Essi' : null,
  );
}

class History extends SupportCallController {
  History(this.calls);
  final List<SupportCall> calls;
  @override
  SupportCallState build() =>
      SupportCallState(history: calls, historyLoaded: true);
  @override
  Future<void> refreshHistory() async {}
  @override
  Future<void> markHistoryViewed() async {}
}

ProviderContainer signedIn(
  RichClient client, {
  List<SupportCall> history = const [],
  bool supportCalls = true,
}) {
  final container = ProviderContainer(
    overrides: [
      apiClientProvider.overrideWithValue(client),
      wattisendDioProvider.overrideWithValue(client.direct),
      noStorage,
      noPoll,
      appPlatformProvider.overrideWithValue(AppPlatform.android),
      supportCallsEnabledProvider.overrideWithValue(supportCalls),
      supportCallControllerProvider.overrideWith(() => History(history)),
    ],
  );
  container
      .read(currentUserProvider.notifier)
      .set(
        const UserEntity(
          id: 'agent',
          email: 'agent@example.test',
          firstName: 'Agent',
          lastName: 'A',
          role: UserRole.support,
        ),
      );
  return container;
}

/// [home], with the forward screen replaced by one that notes what it gets.
Widget host(
  ProviderContainer container,
  Widget home, {
  List<ForwardMessagesArgs>? forwarded,
}) => UncontrolledProviderScope(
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
          path: AppUiRoute.forwardMessages,
          builder: (_, state) {
            forwarded?.add(state.extra! as ForwardMessagesArgs);
            return const Scaffold(body: Text('Destinations'));
          },
        ),
      ],
    ),
  ),
);

void main() {
  FlavorConfig.flavor = Flavor.development;

  test('call traces take their place, older ones wait for their messages', () {
    List<String> order({required bool complete}) => [
      for (final row in withCallTraces(
        [
          for (final hour in [10, 12])
            DatedMessage(sentAt: at(hour), child: Text('m$hour')),
        ],
        [
          for (final hour in [13, 9, 11])
            CallTrace.whatsapp(whatsAppCall('$hour', hour)),
        ],
        complete: complete,
        build: (call) => Text('c${call.id}'),
      ))
        (row.child as Text).data!,
    ];
    expect(order(complete: true), ['c9', 'm10', 'c11', 'm12', 'c13']);
    expect(order(complete: false), ['m10', 'c11', 'm12', 'c13']);
  });

  test('01 Chat messages keep when they were edited and deleted', () {
    final base = {
      'id': 'm',
      'conversationId': 'c',
      'senderId': 'u',
      'content': 'Bonjour',
      'type': 'text',
      'createdAt': iso(10),
      'updatedAt': iso(11),
    };
    final edited = MessageModel.fromJson({
      ...base,
      'metadata': {'isEdited': true, 'editedAt': iso(10, 20)},
    }).toEntity();
    expect(edited.editedAt, at(10, 20));
    expect(edited.deletedAt, isNull);
    final plain = MessageModel.fromJson(base).toEntity();
    expect(plain.editedAt, isNull);
    final gone = edited.asDeleted(at: at(10, 45));
    expect(gone.isDeleted, isTrue);
    expect(gone.deletedAt, at(10, 45));
  });

  testWidgets('a WhatsApp thread shows calls, changes and who answered', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final client = RichClient();
    final container = signedIn(client);
    addTearDown(container.dispose);
    await tester.pumpWidget(
      host(container, const WhatsAppThread(thread: 'a', name: 'Afi Mensah')),
    );
    await tester.pumpAndSettle();

    final traces = tester
        .widgetList<CallTraceBubble>(find.byType(CallTraceBubble))
        .toList();
    expect(traces.map((t) => t.call.id), unorderedEquals(['missed', 'out']));
    expect(find.text('Appel vocal manqué'), findsOneWidget);
    expect(find.text(ChatDateFormatter.timeLabel(at(9))), findsOneWidget);
    double top(Finder finder) => tester.getTopLeft(finder).dy;
    Finder said(String text) => find.textContaining(text, findRichText: true);
    expect(
      top(find.text('Appel vocal manqué')),
      inExclusiveRange(top(said('Bonjour')), top(said('Avez-vous'))),
    );

    expect(find.byType(DeletedMessage), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(DeletedMessage),
        matching: find.text(ChatDateFormatter.timeLabel(at(10, 42))),
      ),
      findsOneWidget,
    );
    expect(said('Modifié'), findsOneWidget);
    // Each bubble of the team is signed, as in the internal messaging.
    expect(find.text('IA Wattisend'), findsOneWidget);
    expect(find.text('Kofi Mensah'), findsOneWidget);
    expect(find.text('Agent A'), findsOneWidget);
    expect(find.text('Équipe'), findsOneWidget);
    expect(find.text('Vous'), findsOneWidget);
    expect(top(find.text('Kofi Mensah')), lessThan(top(said('à 15 h'))));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(minutes: 2));
  });

  testWidgets('several WhatsApp messages are forwarded together', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final client = RichClient();
    final container = signedIn(client);
    addTearDown(container.dispose);
    final forwarded = <ForwardMessagesArgs>[];
    await tester.pumpWidget(
      host(
        container,
        const WhatsAppThread(thread: 'a', name: 'Afi Mensah'),
        forwarded: forwarded,
      ),
    );
    await tester.pumpAndSettle();
    Finder said(String text) => find.textContaining(text, findRichText: true);

    await tester.enterText(find.byType(TextField), 'Brouillon');
    await tester.longPress(said('Nous livrons'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sélectionner'));
    await tester.pumpAndSettle();
    expect(find.byType(ConversationHeader), findsNothing);
    expect(find.byType(MessageComposer), findsNothing);
    // A deleted message cannot be picked: the others can.
    expect(find.byType(SelectableMessage), findsNWidgets(6));
    await tester.tapAt(tester.getCenter(said('Avez-vous')));
    await tester.pumpAndSettle();
    expect(find.text('Transférer (2)'), findsOneWidget);
    await tester.tap(find.text('Transférer (2)'));
    await tester.pumpAndSettle();
    expect(find.text('Destinations'), findsOneWidget);
    expect(forwarded.single.messages.map((m) => m.id), ['question', 'edited']);

    // Back, then cancelled: the draft is still there.
    Navigator.of(tester.element(find.text('Destinations'))).pop();
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.close).first);
    await tester.pumpAndSettle();
    expect(find.byType(SelectableMessage), findsNothing);
    expect(find.text('Brouillon'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(minutes: 2));
  });

  testWidgets('the Calls tab mixes WhatsApp and 01 Chat calls by date', (
    tester,
  ) async {
    final client = RichClient();
    final container = signedIn(
      client,
      history: [
        supportCall('chat-missed', 8),
        supportCall('chat-answered', 10, answered: true),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(host(container, const CallsScreen()));
    await tester.pumpAndSettle();
    List<Object?> rows() => [
      for (final row in tester.widgetList<Widget>(
        find.byWidgetPredicate(
          (w) => w is SupportCallHistoryRow || w is WhatsAppCallHistoryRow,
        ),
      ))
        (row.key! as ValueKey).value,
    ];
    // The next page was read, because the list goes further than the first.
    expect(client.olderCalls, 1);
    expect(rows(), [
      'whatsapp-out',
      'chat-answered',
      'whatsapp-missed',
      'chat-missed',
      'whatsapp-old',
    ]);
    // The badge counts both origins, until the tab is seen.
    container.read(missedCallsSeenProvider.notifier).state = null;
    expect(container.read(missedCallsCountProvider), 2);

    await tester.tap(find.text('Manqués'));
    await tester.pumpAndSettle();
    expect(rows(), ['whatsapp-missed', 'chat-missed']);

    await tester.tap(find.byKey(const ValueKey('whatsapp-missed')));
    await tester.pumpAndSettle();
    expect(find.byType(WhatsAppThread), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(minutes: 2));
  });

  testWidgets('WhatsApp calls show even without 01 Chat calls', (tester) async {
    final client = RichClient();
    final container = signedIn(client, supportCalls: false);
    addTearDown(container.dispose);
    await tester.pumpWidget(host(container, const CallsScreen()));
    await tester.pumpAndSettle();
    expect(find.byType(WhatsAppCallHistoryRow), findsNWidgets(3));
    expect(container.read(whatsAppRepositoryProvider)!.hasMoreCalls, isFalse);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(minutes: 2));
  });
}
