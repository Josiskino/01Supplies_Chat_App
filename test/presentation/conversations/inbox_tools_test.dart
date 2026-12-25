import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supplies_chat_app/core/constants/app_ui_route.dart';
import 'package:supplies_chat_app/core/l10n/generated/app_localizations.dart';
import 'package:supplies_chat_app/core/platform/app_platform.dart';
import 'package:supplies_chat_app/core/platform/platform_ui_provider.dart';
import 'package:supplies_chat_app/core/providers/messaging/draft_provider.dart';
import 'package:supplies_chat_app/core/providers/messaging/inbox_tools_provider.dart';
import 'package:supplies_chat_app/core/providers/messaging/message_provider.dart';
import 'package:supplies_chat_app/core/providers/messaging/support_provider.dart';
import 'package:supplies_chat_app/core/providers/realtime/realtime_provider.dart';
import 'package:supplies_chat_app/domain/entity/messaging/conversation_list_entry.dart';
import 'package:supplies_chat_app/presentation/pages/conversations/conversations_screen.dart';
import 'package:supplies_chat_app/presentation/pages/conversations/widgets/conversation_row.dart';
import 'package:supplies_chat_app/presentation/pages/conversations/widgets/inbox_filters.dart';

import '../../core/messaging/thread_reliability_test.dart' show FakeMessages;
import '../../helpers/test_environment.dart';

ConversationListEntry _entry(String id, {int day = 1, int unread = 0}) =>
    ConversationListEntry(
      conversationId: id,
      title: id,
      preview: 'Last message',
      date: DateTime.utc(2026, 1, day),
      isSupport: true,
      ticketId: 'ticket-$id',
      assigneeId: id == 'Ama' ? 'me' : null,
      isUnclaimed: id != 'Ama',
      unreadCount: unread,
    );

class _Queue extends SupportQueue {
  @override
  Future<List<ConversationListEntry>> build() async => [
    _entry('Ama'),
    _entry('Nora'),
  ];

  void refreshEntry(int day) =>
      state = AsyncData([_entry('Ama', day: day), _entry('Nora')]);
}

void main() {
  setUpAll(setUpTestEnvironment);
  setUp(() => SharedPreferences.setMockInitialValues({}));
  late ProviderContainer container;
  late StreamController<Map<String, String>> typing;
  late FakeMessages messages;
  Future<void> pump(WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 680);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    typing = StreamController.broadcast();
    addTearDown(typing.close);
    messages = FakeMessages();
    final router = GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, _) => const ConversationsScreen()),
        GoRoute(
          path: AppUiRoute.search,
          builder: (_, _) => const Scaffold(body: Text('Global results')),
        ),
        GoRoute(
          path: AppUiRoute.conversationDetail,
          builder: (_, state) =>
              Scaffold(body: Text(state.pathParameters['id']!)),
        ),
      ],
    );
    addTearDown(router.dispose);
    container = ProviderContainer(
      overrides: [
        appPlatformProvider.overrideWithValue(AppPlatform.android),
        currentUserIdProvider.overrideWithValue('me'),
        supportQueueProvider.overrideWith(_Queue.new),
        messageRepositoryProvider.overrideWithValue(messages),
        typingUsersProvider('Ama').overrideWith((_) => typing.stream),
        typingUsersProvider('Nora').overrideWith((_) => Stream.value({})),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          routerConfig: router,
          locale: const Locale('fr'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child!,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> filter(WidgetTester tester, String name) async {
    await tap(tester, find.byTooltip('Filtrer les discussions'));
    await tap(
      tester,
      find.ancestor(
        of: find.text(name).last,
        matching: find.byType(CheckedPopupMenuItem<InboxFilter>),
      ),
    );
  }

  Future<void> action(WidgetTester tester, String id, String label) async {
    await tester.longPress(find.text(id));
    await tester.pumpAndSettle();
    await tap(tester, find.text(label));
  }

  for (final brightness in Brightness.values) {
    testWidgets(
      'Direct pin and label stay neutral in ${brightness.name} mode',
      (tester) async {
        final theme = ThemeData(brightness: brightness);
        var filter = InboxFilter.all;
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            locale: const Locale('fr'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: StatefulBuilder(
                builder: (context, setState) {
                  return InboxFilters(
                    support: false,
                    value: filter,
                    onChanged: (value) => setState(() => filter = value),
                  );
                },
              ),
            ),
          ),
        );
        final label = find.text('Épinglées');
        for (final selected in [false, true]) {
          final pin = find.byIcon(
            selected ? CupertinoIcons.pin_fill : CupertinoIcons.pin,
          );
          expect(pin, findsOneWidget);
          expect(
            tester.getRect(pin).right,
            lessThan(tester.getRect(label).left),
          );
          expect(tester.widget<Icon>(pin).color, theme.colorScheme.onSurface);
          expect(
            tester.widget<Text>(label).style?.color,
            theme.colorScheme.onSurface,
          );
          if (!selected) await tap(tester, pin);
        }
        expect(filter, InboxFilter.pinned);
        await tap(tester, find.byTooltip('Filtrer les discussions'));
        final menu = find.byType(CheckedPopupMenuItem<InboxFilter>);
        expect(
          find.descendant(
            of: menu,
            matching: find.byIcon(CupertinoIcons.pin_fill),
          ),
          findsOneWidget,
        );
        expect(
          tester.widget<Text>(label.last).style?.color,
          theme.colorScheme.onSurface,
        );
      },
    );
  }

  testWidgets(
    'Direct shows an empty pinned state with a neutral reset action',
    (tester) async {
      await pump(tester);
      await tap(tester, find.text('Direct'));
      await tester.ensureVisible(find.text('Épinglées'));
      await tester.pumpAndSettle();
      await tap(tester, find.text('Épinglées'));
      expect(find.text('Aucune discussion épinglée'), findsOneWidget);
      final reset = find.text('Effacer les filtres');
      final context = tester.element(reset);
      expect(
        DefaultTextStyle.of(context).style.color,
        isNot(Theme.of(context).colorScheme.primary),
      );
      await tap(tester, reset);
      expect(find.text('Aucune discussion épinglée'), findsNothing);
      expect(
        tester.widget<InboxFilters>(find.byType(InboxFilters)).value,
        InboxFilter.all,
      );
    },
  );

  testWidgets('bulk actions archive and restore only selected conversations', (
    tester,
  ) async {
    await pump(tester);
    await tap(tester, find.byTooltip('Sélectionner'));
    await tap(tester, find.text('Tout sélectionner'));
    expect(find.text('Sélection (2)'), findsOneWidget);
    await tap(tester, find.text('Nora'));
    expect(find.text('Sélection (1)'), findsOneWidget);
    await tap(tester, find.byTooltip('Archiver'));
    expect(find.text('Ama'), findsNothing);
    expect(find.text('Nora'), findsOneWidget);
    await filter(tester, 'Archivées');
    expect(find.text('Nora'), findsNothing);
    expect(find.text('Ama'), findsOneWidget);
    await tester.drag(find.text('Ama'), const Offset(-260, 0));
    await tester.pumpAndSettle();
    await tap(tester, find.text('Toutes'));
    expect(find.byType(ConversationRow), findsNWidgets(2));
  });

  testWidgets('archiving offers an undo that brings the conversation back', (
    tester,
  ) async {
    await pump(tester);
    await tap(tester, find.byTooltip('Sélectionner'));
    await tap(tester, find.text('Ama'));
    await tap(tester, find.byTooltip('Archiver'));
    expect(find.text('Discussion archivée'), findsOneWidget);
    expect(container.read(inboxToolsProvider).archived, {'Ama'});
    // The list no longer shows the archived conversation.
    expect(find.widgetWithText(ConversationRow, 'Ama'), findsNothing);

    await tap(tester, find.widgetWithText(SnackBarAction, 'Annuler'));
    expect(container.read(inboxToolsProvider).archived, isEmpty);
    expect(find.widgetWithText(ConversationRow, 'Ama'), findsOneWidget);
  });

  testWidgets('the archive undo message goes away by itself', (tester) async {
    await pump(tester);
    await tap(tester, find.byTooltip('Sélectionner'));
    await tap(tester, find.text('Nora'));
    await tap(tester, find.byTooltip('Archiver'));
    expect(find.byType(SnackBar), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing);
    expect(container.read(inboxToolsProvider).archived, {'Nora'});
  });

  testWidgets('manual unread is a reminder and is cleared on open', (
    tester,
  ) async {
    await pump(tester);
    await tester.drag(find.text('Nora'), const Offset(280, 0));
    await tester.pumpAndSettle();
    await tap(tester, find.text('Non lues'));
    expect(find.text('Ama'), findsNothing);
    expect(find.text('Nora'), findsOneWidget);
    expect(container.read(inboxToolsProvider).unread, {'Nora'});
    await tap(tester, find.text('Nora'));
    expect(container.read(inboxToolsProvider).unread, isEmpty);
    expect(messages.readBatches, isEmpty);
  });

  testWidgets(
    'mark read acknowledges assigned tickets without claiming others',
    (tester) async {
      await pump(tester);
      final tools = container.read(inboxToolsProvider.notifier);
      expect(
        await tools.markRead([
          _entry('Ama', unread: 3),
          _entry('Nora', unread: 1),
        ]),
        isTrue,
      );
      expect(messages.readBatches, [null]);
    },
  );

  testWidgets('removal requires confirmation and ends on new activity', (
    tester,
  ) async {
    await pump(tester);
    await action(tester, 'Ama', 'Retirer de ma liste');
    await tap(tester, find.text('Annuler'));
    expect(find.text('Ama'), findsOneWidget);
    await action(tester, 'Ama', 'Retirer de ma liste');
    await tap(tester, find.text('Retirer'));
    expect(find.text('Ama'), findsNothing);
    final queue = container.read(supportQueueProvider.notifier) as _Queue;
    queue.refreshEntry(1);
    await tester.pumpAndSettle();
    expect(find.text('Ama'), findsNothing);
    queue.refreshEntry(2);
    await tester.pumpAndSettle();
    expect(find.text('Ama'), findsOneWidget);
  });

  testWidgets(
    'mute, drafts and live typing are reflected without opening the thread',
    (tester) async {
      await pump(tester);
      await action(tester, 'Ama', 'Mettre en sourdine');
      expect(find.byIcon(CupertinoIcons.bell_slash_fill), findsOneWidget);
      await filter(tester, 'En sourdine');
      expect(find.text('Nora'), findsNothing);
      container.read(messageDraftProvider('Ama').notifier).set('Order status');
      await tester.pumpAndSettle();
      await filter(tester, 'Brouillons');
      expect(
        find.textContaining('Brouillon · Order status', findRichText: true),
        findsOneWidget,
      );
      typing.add({'someone': 'Client'});
      await tester.pumpAndSettle();
      expect(
        find.textContaining('En train d’écrire…', findRichText: true),
        findsOneWidget,
      );
      expect(
        find.textContaining('Order status', findRichText: true),
        findsNothing,
      );
      typing.add({});
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Order status', findRichText: true),
        findsOneWidget,
      );
      await action(tester, 'Ama', 'Réactiver les notifications');
      expect(container.read(inboxToolsProvider).muted, isEmpty);
    },
  );

  testWidgets('assignment filters and global search have distinct actions', (
    tester,
  ) async {
    await pump(tester);
    await tap(tester, find.text('À moi'));
    expect(find.text('Nora'), findsNothing);
    await filter(tester, 'Non assignées');
    expect(find.text('Nora'), findsOneWidget);
    expect(find.text('Ama'), findsNothing);
    await tap(tester, find.byTooltip('Rechercher dans tous les messages'));
    expect(find.text('Global results'), findsOneWidget);
  });
}
