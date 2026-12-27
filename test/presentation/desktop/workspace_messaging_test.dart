import 'package:flutter/gestures.dart' show kSecondaryMouseButton;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supplies_chat_app/core/l10n/generated/app_localizations.dart';
import 'package:supplies_chat_app/core/platform/app_platform.dart';
import 'package:supplies_chat_app/core/platform/platform_ui_provider.dart';
import 'package:supplies_chat_app/core/providers/messaging/message_provider.dart';
import 'package:supplies_chat_app/core/providers/messaging/pinned_provider.dart';
import 'package:supplies_chat_app/core/providers/messaging/support_provider.dart';
import 'package:supplies_chat_app/core/providers/realtime/realtime_provider.dart';
import 'package:supplies_chat_app/domain/entity/messaging/conversation_list_entry.dart';
import 'package:supplies_chat_app/domain/entity/messaging/support_ticket_entity.dart';
import 'package:supplies_chat_app/presentation/desktop/desktop_workspace_shell.dart';
import 'package:supplies_chat_app/presentation/desktop/widgets/conversation_list_panel.dart';
import 'package:supplies_chat_app/presentation/pages/whatsapp/whatsapp_entries.dart';
import 'package:supplies_chat_app/presentation/desktop/widgets/presence_avatar.dart';
import 'package:supplies_chat_app/presentation/pages/conversation_detail/conversation_detail_screen.dart';
import '../../helpers/test_environment.dart';

class StubQueue extends SupportQueue {
  final List<ConversationListEntry> entries;
  StubQueue(this.entries);
  @override
  Future<List<ConversationListEntry>> build() async => entries;
}

class StubPins extends PinnedConversations {
  @override
  Set<String> build() => {'old'};
}

class StubThread extends Thread {
  @override
  Future<ThreadState> build(String conversationId) async =>
      const ThreadMessages([]);
  @override
  Future<void> markRead() async {}
}

void main() {
  setUpAll(setUpTestEnvironment);
  final entries = [
    ConversationListEntry(
      conversationId: 'new',
      title: 'Real Customer',
      preview: 'Latest request',
      date: DateTime(2026, 2),
      ticketId: 'ticket',
      isSupport: true,
    ),
    ConversationListEntry(
      conversationId: 'old',
      title: 'Real Driver',
      preview: 'Direct exchange',
      date: DateTime(2026, 1),
    ),
  ];
  Future<void> pump(
    WidgetTester tester,
    List<ConversationListEntry> entries, {
    double width = 1400,
    List<ConversationListEntry> whatsApp = const [],
  }) async {
    tester.view.physicalSize = Size(width, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appPlatformProvider.overrideWithValue(AppPlatform.windows),
          supportQueueProvider.overrideWith(() => StubQueue(entries)),
          whatsAppEntriesProvider.overrideWithValue(whatsApp),
          pinnedConversationsProvider.overrideWith(StubPins.new),
          for (final entry in entries) ...[
            threadProvider(entry.conversationId).overrideWith(StubThread.new),
            typingUsersProvider(
              entry.conversationId,
            ).overrideWith((ref) => Stream.value({})),
            conversationPresenceProvider(
              entry.conversationId,
            ).overrideWith((ref) => Stream.value({})),
          ],
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: Locale('fr'),
          home: Scaffold(body: DesktopWorkspaceShell()),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  testWidgets('right click toggles the pin without opening the conversation', (
    tester,
  ) async {
    await pump(tester, entries);
    Iterable<String> rowIds() => tester
        .widget<ConversationListPanel>(find.byType(ConversationListPanel))
        .conversations
        .map((row) => row.id);
    for (final action in ['Désépingler', 'Épingler']) {
      await tester.tap(
        find.text('Real Driver').first,
        buttons: kSecondaryMouseButton,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(action));
      await tester.pumpAndSettle();
      expect(
        rowIds(),
        action == 'Désépingler' ? ['new', 'old'] : ['old', 'new'],
      );
      expect(find.byType(ConversationDetailScreen), findsNothing);
    }
  });

  testWidgets(
    'desktop uses real queue, pins, shared thread and truthful profile',
    (tester) async {
      await pump(tester, entries);
      final list = tester.widget<ConversationListPanel>(
        find.byType(ConversationListPanel),
      );
      expect(list.conversations.map((c) => c.id), ['old', 'new']);
      expect(find.byType(ConversationDetailScreen), findsNothing);
      await tester.tap(find.text('Real Customer').first);
      await tester.pump();
      await tester.pump();
      expect(
        tester
            .widget<ConversationDetailScreen>(
              find.byType(ConversationDetailScreen),
            )
            .conversationId,
        'new',
      );
      expect(find.textContaining('@exemple.com'), findsNothing);
      expect(find.text('+228 90 11 20 31'), findsNothing);
    },
  );
  testWidgets('sidebar section badges count unread conversations only', (
    tester,
  ) async {
    await pump(tester, [
      ConversationListEntry(
        conversationId: 'new',
        title: 'Real Customer',
        preview: 'Latest request',
        date: DateTime(2026, 2),
        ticketId: 'ticket',
        isSupport: true,
        unreadCount: 3,
      ),
      ...entries.skip(1),
    ]);
    int badge(String section) => tester
        .widget<WorkspaceBadge>(
          find.descendant(
            of: find
                .ancestor(of: find.text(section), matching: find.byType(Row))
                .first,
            matching: find.byType(WorkspaceBadge),
          ),
        )
        .count;
    expect(badge('Discussions'), 1);
    expect(badge('Support'), 1);
    expect(badge('Direct'), 0, reason: 'A read conversation is not a badge');
    expect(badge('Non lues'), 1);
  });
  for (final width in [1400.0, 950.0]) {
    testWidgets('desktop Direct section includes customer support at $width', (
      tester,
    ) async {
      final directTicket = ConversationListEntry.fromTicket(
        SupportTicketEntity(
          id: 't-client',
          conversationId: 'client',
          subject: 'Message direct client',
          description: 'A direct request',
          status: TicketStatus.open,
          priority: TicketPriority.medium,
          category: 'general',
          updatedAt: DateTime(2026, 3),
          unreadCount: 2,
        ),
      );
      await pump(tester, [directTicket, ...entries], width: width);

      final desktopSidebar = width >= WorkspaceBreakpoints.sidebarMin;
      if (desktopSidebar) {
        final directRow = find
            .ancestor(of: find.text('Direct'), matching: find.byType(Row))
            .first;
        final badge = tester.widget<WorkspaceBadge>(
          find.descendant(of: directRow, matching: find.byType(WorkspaceBadge)),
        );
        expect(badge.count, 1);
        await tester.tap(find.text('Direct'));
        await tester.pump(const Duration(milliseconds: 300));
      }

      final list = tester.widget<ConversationListPanel>(
        find.byType(ConversationListPanel),
      );
      // Without the sidebar there is one list, and nothing to switch to.
      expect(
        list.conversations.map((c) => c.id),
        desktopSidebar ? ['old', 'client'] : containsAll(['old', 'client']),
      );
      if (!desktopSidebar) expect(find.text('Direct'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('Wattisend conversations share the desktop list by time', (
    tester,
  ) async {
    await pump(
      tester,
      entries,
      whatsApp: [
        ConversationListEntry(
          conversationId: 'wa:1',
          title: 'Afi',
          preview: 'Bonjour',
          date: DateTime(2030),
          unreadCount: 1,
        ),
      ],
    );
    ConversationListPanel list() => tester.widget<ConversationListPanel>(
      find.byType(ConversationListPanel),
    );
    // The pinned one stays on top.
    expect(list().conversations.map((c) => c.id), ['old', 'wa:1', 'new']);
    expect(find.text('Wattisend · '), findsOneWidget);
    await tester.tap(find.text('Support').first);
    await tester.pump(const Duration(milliseconds: 300));
    expect(list().conversations.map((c) => c.id), isNot(contains('wa:1')));
  });

  testWidgets('empty inbox never renders fixture conversations or messages', (
    tester,
  ) async {
    await pump(tester, []);
    expect(find.text('Awa Traoré'), findsNothing);
    expect(find.byType(ConversationDetailScreen), findsNothing);
    expect(find.text('Aucune conversation'), findsOneWidget);
  });
}
