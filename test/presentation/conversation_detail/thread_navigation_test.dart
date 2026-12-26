import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:supplies_chat_app/core/constants/app_ui_route.dart';
import 'package:supplies_chat_app/core/l10n/generated/app_localizations.dart';
import 'package:supplies_chat_app/core/platform/app_platform.dart';
import 'package:supplies_chat_app/core/platform/platform_ui_provider.dart';
import 'package:supplies_chat_app/core/providers/messaging/message_provider.dart';
import 'package:supplies_chat_app/core/providers/messaging/support_provider.dart';
import 'package:supplies_chat_app/core/providers/messaging/thread_marks_provider.dart';
import 'package:supplies_chat_app/core/providers/messaging/thread_snapshot_store.dart';
import 'package:supplies_chat_app/core/services/chat_sounds.dart';
import 'package:supplies_chat_app/core/services/current_location_service.dart';
import 'package:supplies_chat_app/core/services/live_position_session.dart';
import 'package:supplies_chat_app/core/utils/chat_location_message.dart';
import 'package:supplies_chat_app/domain/entity/messaging/conversation_list_entry.dart';
import 'package:supplies_chat_app/domain/entity/messaging/message_entity.dart';
import 'package:supplies_chat_app/presentation/pages/conversation_detail/contact_info_screen.dart';
import 'package:supplies_chat_app/presentation/pages/conversation_detail/conversation_detail_screen.dart';
import 'package:supplies_chat_app/presentation/pages/conversation_detail/widgets/chat_bubble.dart';
import 'package:supplies_chat_app/presentation/pages/conversation_detail/widgets/sticky_date_list.dart';
import 'package:supplies_chat_app/presentation/pages/search/search_screen.dart';

import '../../helpers/recorded_sounds.dart';
import '../../helpers/test_environment.dart';

MessageEntity message(int n) => MessageEntity(
  id: 'm$n',
  conversationId: 'conv',
  senderId: 'peer',
  content: 'Point de livraison $n.',
  type: MessageType.text,
  delivery: MessageDelivery.sent,
  sentAt: DateTime(2026, 1, 1, 10, n),
);

class _History extends Thread {
  int reads = 0;
  int requests = 0;
  String? reaction;
  @override
  Future<ThreadState> build(String conversationId) async =>
      ThreadMessages([for (int i = 10; i <= 88; i++) message(i)]);
  @override
  Future<void> markRead() async {
    reads++;
  }

  @override
  Future<bool> react(String messageId, String emoji) async {
    reaction = '$messageId:$emoji';
    return true;
  }

  void append(int i) {
    state = AsyncData(
      ThreadMessages([
        ...(state.requireValue as ThreadMessages).messages,
        message(i),
      ]),
    );
  }

  void reply(String id) => state = AsyncData(
    ThreadMessages([
      ...(state.requireValue as ThreadMessages).messages,
      MessageEntity(
        id: id,
        conversationId: 'conv',
        senderId: 'me',
        content: 'Merci',
        type: MessageType.text,
        delivery: MessageDelivery.sent,
        sentAt: DateTime(2026, 1, 1, 12),
      ),
    ]),
  );

  @override
  Future<void> loadOlder() async {
    requests++;
    hasMore = false;
    state = AsyncData(
      ThreadMessages([
        for (int i = 0; i < 10; i++) message(i),
        ...(state.requireValue as ThreadMessages).messages,
      ]),
    );
  }
}

class _Inbox extends SupportQueue {
  _Inbox(this.count);
  final int count;
  @override
  Future<List<ConversationListEntry>> build() async => [
    ConversationListEntry(
      conversationId: 'conv',
      title: 'Ama',
      preview: 'Hello',
      date: DateTime(2026),
      unreadCount: count,
    ),
  ];
}

class _SearchInbox extends SupportQueue {
  @override
  Future<List<ConversationListEntry>> build() async => [
    for (final id in ['direct', 'mine', 'other', 'expired'])
      ConversationListEntry(
        conversationId: id,
        title: id,
        preview: 'Hello',
        date: DateTime(2026),
        ticketId: id == 'direct' ? null : id,
        assigneeId: id == 'other' ? 'colleague' : 'me',
      ),
  ];
}

class _Cache extends ThreadSnapshotStore {
  final requested = <String>[];
  @override
  Future<ThreadSnapshot?> load(String owner, String thread) async {
    requested.add('$owner/$thread');
    return ThreadSnapshot(
      [message(1)],
      thread == 'expired' ? null : DateTime.now(),
      false,
      null,
    );
  }
}

class _Location extends CurrentLocationService {
  _Location() : super(platform: TargetPlatform.android);
  final pending = Completer<CurrentLocationResult>();
  @override
  Future<CurrentLocationResult> locate() => pending.future;
}

void main() {
  setUpAll(setUpTestEnvironment);
  Future<_History> pump(
    WidgetTester tester, {
    int count = 0,
    String? target,
  }) async {
    tester.view.physicalSize = const Size(390, 825);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final history = _History();
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => ConversationDetailScreen(
            conversationId: 'conv',
            initialMessageId: target,
          ),
        ),
        GoRoute(
          path: AppUiRoute.contactInfo,
          builder: (_, state) =>
              ContactInfoScreen(args: state.extra! as ContactInfoArgs),
        ),
        GoRoute(
          path: AppUiRoute.search,
          builder: (_, state) => SearchScreen(
            conversationId: state.uri.queryParameters['thread'],
            initialFilter: MessageFilter.values.byName(
              state.uri.queryParameters['filter']!,
            ),
          ),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentUserIdProvider.overrideWithValue('me'),
          appPlatformProvider.overrideWithValue(AppPlatform.android),
          supportQueueProvider.overrideWith(() => _Inbox(count)),
          threadProvider('conv').overrideWith(() => history),
        ],
        child: MaterialApp.router(
          routerConfig: router,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('fr'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return history;
  }

  Finder bubble(int n) => find.byWidgetPredicate(
    (w) => w is ChatBubble && w.message.id == 'm$n' && !w.isPreview,
  );
  testWidgets('a message of the contact sounds in its open thread', (
    tester,
  ) async {
    final sounds = recordSounds();
    final history = await pump(tester);
    expect(sounds, isEmpty, reason: 'opening is silent');
    await history.loadOlder();
    await tester.pump();
    expect(sounds, isEmpty, reason: 'older pages too');
    history.append(89);
    await tester.pumpAndSettle();
    expect(sounds, [ChatSound.received]);
    history.reply('mine');
    await tester.pumpAndSettle();
    expect(sounds, [ChatSound.received], reason: 'my own message');
  });

  testWidgets(
    'floating date follows the visible day when headers are off screen',
    (tester) async {
      final now = DateTime(2026, 1, 3);
      final controller = ScrollController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StickyDateList(
              controller: controller,
              now: now,
              messages: [
                for (int i = 0; i < 100; i++)
                  DatedMessage(
                    sentAt: i < 50 ? DateTime(2026, 1, 1) : now,
                    child: const SizedBox(height: 80),
                  ),
              ],
            ),
          ),
        ),
      );
      controller.jumpTo(500);
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<DatePill>(
              find.byWidgetPredicate((w) => w is DatePill && w.floating),
            )
            .label,
        "Aujourd'hui",
      );
    },
  );
  testWidgets(
    'lands on the first unread, counts arrivals and returns to the latest',
    (tester) async {
      final history = await pump(tester, count: 34);
      expect(find.text('Messages non lus · 34'), findsOneWidget);
      expect(bubble(55).hitTestable(), findsOneWidget);
      expect(history.reads, 0);
      final initialY = tester.getTopLeft(bubble(55)).dy;
      expect(initialY, lessThan(300));
      history.append(89);
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(bubble(55)).dy, closeTo(initialY, 1));
      expect(
        find.descendant(of: find.byType(Badge), matching: find.text('1')),
        findsOneWidget,
      );
      final jump = find.byTooltip('Aller au dernier message');
      final background = tester.widget<Material>(
        find
            .ancestor(
              of: jump,
              matching: find.byWidgetPredicate(
                (widget) => widget is Material && widget.shape is CircleBorder,
              ),
            )
            .first,
      );
      expect(background.color!.a, inInclusiveRange(.65, .8));
      final badge = tester.widget<Badge>(
        find.ancestor(of: jump, matching: find.byType(Badge)),
      );
      expect(badge.backgroundColor!.a, 1);
      await tester.tap(jump);
      await tester.pumpAndSettle();
      expect(bubble(89).hitTestable(), findsOneWidget);
      expect(history.reads, greaterThan(0));
      expect(find.byTooltip('Aller au dernier message'), findsNothing);
    },
  );
  testWidgets('the first unread can predate the loaded page', (tester) async {
    final history = await pump(tester, count: 84);
    expect(history.requests, 1);
    expect(bubble(5).hitTestable(), findsOneWidget);
    expect(find.text('Messages non lus · 84'), findsOneWidget);
    expect(history.reads, 0);
  });
  testWidgets('new arrivals after reading start a fresh unread group', (
    tester,
  ) async {
    final history = await pump(tester, count: 34);
    await tester.tap(find.byTooltip('Aller au dernier message'));
    await tester.pumpAndSettle();
    final controller = tester
        .widget<StickyDateList>(find.byType(StickyDateList))
        .controller!;
    controller.jumpTo(210);
    await tester.pumpAndSettle();
    history.append(89);
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: find.byType(Badge), matching: find.text('1')),
      findsOneWidget,
    );
    controller.jumpTo(0);
    await tester.pumpAndSettle();
    expect(find.text('Messages non lus · 1'), findsOneWidget);
  });
  testWidgets(
    'a deep link loads missing history, seeks off screen and does not mark it read',
    (tester) async {
      final history = await pump(tester, target: 'm3');
      expect(history.requests, 1);
      expect(bubble(3).hitTestable(), findsOneWidget);
      expect(history.reads, 0);
      expect(find.text('Charger les messages précédents'), findsNothing);
    },
  );
  testWidgets('reaching the oldest edge fetches one page automatically', (
    tester,
  ) async {
    final history = await pump(tester);
    final controller = tester
        .widget<StickyDateList>(find.byType(StickyDateList))
        .controller!;
    for (var i = 0; i < 5 && history.requests == 0; i++) {
      controller.jumpTo(controller.position.maxScrollExtent);
      await tester.pumpAndSettle();
    }
    expect(history.requests, 1);
    expect(bubble(9), findsOneWidget);
  });
  testWidgets(
    'global search excludes revoked support and invalidated snapshots',
    (tester) async {
      final cache = _Cache();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            currentUserIdProvider.overrideWithValue('me'),
            appPlatformProvider.overrideWithValue(AppPlatform.android),
            supportQueueProvider.overrideWith(_SearchInbox.new),
            threadSnapshotStoreProvider.overrideWithValue(cache),
          ],
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: Locale('fr'),
            home: SearchScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'livraison');
      await tester.pumpAndSettle();
      expect(
        cache.requested,
        unorderedEquals(['me/direct', 'me/mine', 'me/expired']),
      );
      expect(find.text('direct'), findsOneWidget);
      expect(find.text('mine'), findsOneWidget);
      expect(find.text('other'), findsNothing);
      expect(find.text('expired'), findsNothing);
    },
  );
  testWidgets('profile opens, searches and navigates to a distant result', (
    tester,
  ) async {
    await pump(tester);
    await tester.tap(find.text('Ama').first);
    await tester.pumpAndSettle();
    expect(find.text('Infos du contact'), findsOneWidget);
    expect(find.text('Médias, liens et documents'), findsOneWidget);
    await tester.tap(find.text('Rechercher'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'livraison 18.');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Point de livraison 18.'));
    await tester.pumpAndSettle();
    expect(bubble(18).hitTestable(), findsOneWidget);
    expect(find.text('1 / 1'), findsOneWidget);
  });
  testWidgets('pin and unpin in context, double tap to react', (tester) async {
    final history = await pump(tester);
    await tester.longPress(bubble(88));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Épingler pour moi'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Désépingler'), findsOneWidget);
    await tester.tap(find.byTooltip('Désépingler'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Désépingler'), findsNothing);
    await tester.tap(bubble(88));
    await tester.pump(const Duration(milliseconds: 90));
    await tester.tap(bubble(88));
    await tester.pumpAndSettle();
    expect(history.reaction, 'm88:❤️');
  });
  test(
    'pins, favorites and forwarded markers are scoped to account and conversation',
    () async {
      ProviderContainer make(String user) => ProviderContainer(
        overrides: [currentUserIdProvider.overrideWithValue(user)],
      );
      final first = make('a');
      final provider = threadMarksProvider('thread1');
      final marks = first.read(provider.notifier);
      await Future.wait([
        marks.pin('one'),
        marks.toggleStar('two'),
        marks.markForwarded('three'),
      ]);
      first.dispose();
      for (final owner in ['a', 'b']) {
        final session = make(owner);
        session.read(provider);
        await Future<void>.delayed(Duration.zero);
        expect(session.read(provider).pinned, owner == 'a' ? 'one' : null);
        expect(session.read(provider).stars.contains('two'), owner == 'a');
        expect(
          session.read(provider).forwarded.contains('three'),
          owner == 'a',
        );
        expect(session.read(threadMarksProvider('thread2')).pinned, isNull);
        session.dispose();
      }
    },
  );
  testWidgets('live updates skip duplicate fixes and expire after 15 minutes', (
    tester,
  ) async {
    final service = _Location();
    final updates = <ChatLocation>[];
    final stops = <bool>[];
    final session = LivePositionSession(
      service: service,
      canShare: () => true,
      update: (position) async {
        updates.add(position);
        return true;
      },
      onStop: stops.add,
      initial: const ChatLocation(latitude: 6, longitude: 1),
    );
    service.pending.complete(
      const LocationFound(
        ChatLocation(latitude: 6.001, longitude: 1),
        accuracyMeters: 5,
      ),
    );
    session.start();
    await tester.pump(const Duration(seconds: 65));
    expect(updates.single.latitude, 6.001);
    expect(stops, isEmpty);
    await tester.pump(const Duration(minutes: 14));
    expect(stops, [false]);
    expect(updates, hasLength(1));
  });
  testWidgets('stopping a live session discards in-flight fixes', (
    tester,
  ) async {
    final service = _Location();
    final updates = <ChatLocation>[];
    var stops = 0;
    final session = LivePositionSession(
      service: service,
      canShare: () => true,
      update: (position) async {
        updates.add(position);
        return true;
      },
      onStop: (_) => stops++,
      initial: const ChatLocation(latitude: 6, longitude: 1),
    );
    session.start();
    await tester.pump(const Duration(seconds: 21));
    session.stop();
    service.pending.complete(
      const LocationFound(
        ChatLocation(latitude: 7, longitude: 2),
        accuracyMeters: 5,
      ),
    );
    await tester.pump(const Duration(minutes: 20));
    expect(updates, isEmpty);
    expect(stops, 1);
  });
}
