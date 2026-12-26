import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supplies_chat_app/core/l10n/generated/app_localizations.dart';
import 'package:supplies_chat_app/core/l10n/generated/app_localizations_fr.dart';
import 'package:supplies_chat_app/core/platform/app_platform.dart';
import 'package:supplies_chat_app/core/platform/platform_ui_provider.dart';
import 'package:supplies_chat_app/core/providers/auth/auth_provider.dart';
import 'package:supplies_chat_app/core/providers/messaging/draft_provider.dart';
import 'package:supplies_chat_app/core/providers/messaging/inbox_tools_provider.dart';
import 'package:supplies_chat_app/core/providers/messaging/pinned_provider.dart';
import 'package:supplies_chat_app/core/providers/messaging/thread_marks_provider.dart';
import 'package:supplies_chat_app/core/providers/request/api_provider.dart';
import 'package:supplies_chat_app/core/services/wattisend_session.dart';
import 'package:supplies_chat_app/core/utils/api_types.dart';
import 'package:supplies_chat_app/core/whatsapp/whatsapp_store.dart';
import 'package:supplies_chat_app/domain/entity/auth/user_entity.dart';
import 'package:supplies_chat_app/domain/entity/auth/user_role.dart';
import 'package:supplies_chat_app/flavors.dart';
import 'package:supplies_chat_app/presentation/pages/conversation_detail/message_info_screen.dart';
import 'package:supplies_chat_app/presentation/pages/conversation_detail/thread_media.dart';
import 'package:supplies_chat_app/presentation/pages/conversation_detail/widgets/message_composer.dart';
import 'package:supplies_chat_app/presentation/pages/conversation_detail/widgets/thread_bars.dart';
import 'package:supplies_chat_app/presentation/pages/conversations/conversations_screen.dart';
import 'package:supplies_chat_app/presentation/pages/conversations/widgets/pinned_strip_header.dart';
import 'package:supplies_chat_app/presentation/pages/search/search_screen.dart';
import 'package:supplies_chat_app/presentation/pages/whatsapp/whatsapp_contact_screen.dart';
import 'package:supplies_chat_app/presentation/pages/whatsapp/whatsapp_inbox.dart';
import 'package:supplies_chat_app/presentation/widgets/inbox/inbox_conversation_tile.dart';

import 'inbox_test.dart' show FakeClient, noPoll, noQueue, whatsAppHost;

final AppLocalizations l = AppLocalizationsFr();

/// Two customers, one of whom sent a document.
class TwoCustomers extends FakeClient {
  TwoCustomers() {
    writable = true;
  }

  int afiUnread = 0;

  @override
  Future<ApiResult<Map<String, dynamic>>> respond(
    String path,
    String method,
    dynamic data,
  ) async {
    final answer = await super.respond(path, method, data);
    if (method != 'GET' || answer.data == null) return answer;
    if (path.endsWith('/conversations')) {
      return ApiSuccess(
        statusCode: 200,
        data: {
          'items': [
            for (final (id, name, hour) in [
              ('a', 'Afi Mensah', 12),
              ('k', 'Kossi Doe', 11),
            ])
              {
                'id': id,
                'name': name,
                'phone': id == 'a' ? '22890112233' : '22891445566',
                'unread': id == 'a' ? afiUnread : 0,
                'mine': id == 'a' && mine,
                'preview': 'Dernier message',
                'last_at': '2026-12-20T$hour:00:00Z',
              },
          ],
        },
      );
    }
    if (!path.endsWith('/messages')) return answer;
    return ApiSuccess(
      statusCode: 200,
      data: {
        ...answer.data!,
        'items': [
          {
            'id': 'sent',
            'direction': 'outbound',
            'type': 'text',
            'author': 'team',
            'text': 'Voici notre offre',
            'status': 'read',
            'at': '2026-12-20T12:00:00Z',
            'sent_at': '2026-12-20T12:00:05Z',
            'delivered_at': '2026-12-20T12:01:00Z',
            'read_at': '2026-12-20T12:07:00Z',
          },
          {
            'id': 'file',
            'direction': 'inbound',
            'type': 'document',
            'text': '',
            'media': {
              'ready': true,
              'filename': 'bon.pdf',
              'mime_type': 'application/pdf',
              'size': 1200,
            },
            'at': '2026-12-20T11:30:00Z',
          },
          {
            'id': 'ask',
            'direction': 'inbound',
            'type': 'text',
            'text': 'Avez-vous des ramettes ?',
            'at': '2026-12-20T11:00:00Z',
          },
        ],
      },
    );
  }
}

ProviderContainer signedIn(FakeClient client, {WhatsAppStore? store}) {
  final container = ProviderContainer(
    overrides: [
      apiClientProvider.overrideWithValue(client),
      wattisendDioProvider.overrideWithValue(client.direct),
      // A device of its own: nothing is left from the previous test.
      whatsAppStoreProvider.overrideWithValue(
        store ?? WhatsAppStore(root: () => Future.error('no storage')),
      ),
      noQueue,
      noPoll,
      appPlatformProvider.overrideWithValue(AppPlatform.android),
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
  addTearDown(container.dispose);
  return container;
}

void main() {
  FlavorConfig.flavor = Flavor.development;
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Finder said(String text) => find.textContaining(text, findRichText: true);

  Future<ProviderContainer> open(
    WidgetTester tester,
    FakeClient client,
    Widget home,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    // The unread dot of the tabs pulses for ever otherwise.
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final container = signedIn(client);
    await tester.pumpWidget(whatsAppHost(container, home));
    await tester.pumpAndSettle();
    return container;
  }

  const thread = WhatsAppThread(thread: 'a', name: 'Afi Mensah');

  testWidgets('swiping a message offers to take over, then replies', (
    tester,
  ) async {
    final client = TwoCustomers();
    await open(tester, client, thread);
    await tester.drag(said('ramettes'), const Offset(130, 0));
    await tester.pumpAndSettle();
    expect(find.text('Prendre la main ?'), findsOneWidget);
    await tester.tap(find.text(l.cancel));
    await tester.pumpAndSettle();
    expect(client.sent, isEmpty);
    expect(find.byType(MessageComposer), findsNothing);

    await tester.drag(said('ramettes'), const Offset(130, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Prendre la main').last);
    await tester.pumpAndSettle();
    expect(client.sent.single['operation'], 'takeover');
    expect(
      tester
          .widget<MessageComposer>(find.byType(MessageComposer))
          .replyTo
          ?.messageId,
      'ask',
    );
  });

  testWidgets('a long press gives the 01 Chat menu and reactions', (
    tester,
  ) async {
    final client = TwoCustomers()..mine = true;
    final container = await open(tester, client, thread);
    await tester.longPress(said('Voici notre offre'));
    await tester.pumpAndSettle();
    for (final label in [
      l.chatForward,
      l.chatForwardSelect,
      l.threadToolsReply,
      l.threadToolsCopy,
      l.threadToolsStar,
      l.threadToolsPin,
      l.threadToolsInfo,
    ]) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    // WhatsApp does not let a business change or remove what it sent.
    expect(find.text(l.threadToolsEdit), findsNothing);
    expect(find.text(l.threadToolsDelete), findsNothing);
    expect(find.text('👍'), findsOneWidget);
    await tester.tap(find.text(l.threadToolsPin));
    await tester.pumpAndSettle();
    expect(container.read(threadMarksProvider('wa:a')).pinned, 'sent');
    expect(find.byType(PinnedMessageBar), findsOneWidget);

    await tester.longPress(said('ramettes'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('👍'));
    await tester.pumpAndSettle();
    expect(client.sent.last['operation'], 'react');
    expect(client.sent.last['reply_to'], 'ask');

    await tester.longPress(said('Voici notre offre').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text(l.threadToolsInfo));
    await tester.pumpAndSettle();
    final info = tester.widget<MessageInfoScreen>(
      find.byType(MessageInfoScreen),
    );
    expect(info.args.steps.map((s) => s.at?.toUtc()), [
      DateTime.utc(2026, 12, 20, 12, 7),
      DateTime.utc(2026, 12, 20, 12, 1),
      DateTime.utc(2026, 12, 20, 12, 0, 5),
    ]);
  });

  testWidgets('a closed window explains itself, in grey', (tester) async {
    final client = TwoCustomers()
      ..mine = true
      ..window = false;
    await open(tester, client, thread);
    final notice = tester.widget<Text>(
      find.textContaining('Fenêtre de réponse fermée'),
    );
    expect(notice.style!.color!.a, lessThan(.8));
    await tester.drag(said('ramettes'), const Offset(130, 0));
    await tester.pumpAndSettle();
    expect(find.text('Fenêtre de réponse fermée'), findsOneWidget);
    await tester.tap(
      find.descendant(
        of: find.byType(Dialog),
        matching: find.text('Envoyer un modèle'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Suivi commande'), findsOneWidget);
    expect(client.sent, isEmpty);
  });

  testWidgets('read only access still answers a gesture', (tester) async {
    final client = TwoCustomers()
      ..writable = false
      ..permissions = ['read'];
    await open(tester, client, thread);
    await tester.drag(said('ramettes'), const Offset(130, 0));
    await tester.pumpAndSettle();
    expect(find.textContaining('lecture seule'), findsOneWidget);
    await tester.longPress(said('ramettes'));
    await tester.pumpAndSettle();
    expect(find.text(l.threadToolsCopy), findsOneWidget);
  });

  testWidgets('the thread opens at the unread messages and finds its media', (
    tester,
  ) async {
    final client = TwoCustomers()
      ..mine = true
      ..afiUnread = 1;
    await open(tester, client, const ConversationsScreen());
    await tester.tap(find.text('Afi Mensah'));
    await tester.pumpAndSettle();
    expect(find.byType(UnreadDivider), findsOneWidget);

    await tester.tap(find.byTooltip(l.threadToolsMore));
    await tester.pumpAndSettle();
    for (final label in [
      l.threadToolsProfile,
      l.threadToolsFind,
      l.threadToolsMedia,
      l.threadToolsFavorites,
      l.threadToolsMute,
      l.threadToolsNote,
      l.threadToolsRefresh,
      'Envoyer un modèle',
      'Attribuer la conversation',
    ]) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    await tester.tap(find.text(l.threadToolsFind));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(
        of: find.byType(SearchScreen),
        matching: find.byType(TextField),
      ),
      'ramette',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byType(ListTile));
    await tester.pumpAndSettle();
    expect(find.byType(SearchHitBar), findsOneWidget);
    expect(find.text('1 / 1'), findsOneWidget);

    await tester.tap(find.byTooltip(l.threadToolsMore));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l.threadToolsProfile));
    await tester.pumpAndSettle();
    expect(find.byType(WhatsAppContactScreen), findsOneWidget);
    await tester.tap(find.text(l.threadToolsMedia));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text(l.mediaFilterDocs));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l.mediaFilterDocs));
    await tester.pumpAndSettle();
    await tester.tap(find.text('bon.pdf'));
    await tester.pumpAndSettle();
    expect(find.byType(ThreadMediaScreen), findsNothing);
    expect(find.byType(WhatsAppContactScreen), findsNothing);
  });

  testWidgets('the WhatsApp list has the long press menu of 01 Chat', (
    tester,
  ) async {
    final client = TwoCustomers()..mine = true;
    final container = await open(tester, client, const ConversationsScreen());
    Finder row(String name) =>
        find.widgetWithText(InboxConversationTile, name).first;
    InboxToolsState tools() => container.read(inboxToolsProvider);
    Future<void> choose(String name, String label) async {
      await tester.longPress(row(name));
      await tester.pumpAndSettle();
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }

    await tester.longPress(row('Afi Mensah'));
    await tester.pumpAndSettle();
    for (final label in [
      l.inboxToolsMarkUnread,
      l.inboxPin,
      l.inboxToolsMute,
      l.inboxToolsArchive,
      l.inboxToolsSelect,
      l.inboxToolsRemove,
    ]) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    await tester.tap(find.text(l.inboxPin));
    await tester.pumpAndSettle();
    expect(container.read(pinnedConversationsProvider), contains('wa:a'));
    expect(
      tester.widget<InboxConversationTile>(row('Afi Mensah')).data.whatsapp,
      isTrue,
    );
    expect(
      find.byWidgetPredicate(
        (w) => w is SliverPersistentHeader && w.delegate is PinnedStripHeader,
      ),
      findsOneWidget,
    );

    await choose('Kossi Doe', l.inboxToolsMute);
    expect(tools().muted, {'wa:k'});
    await choose('Kossi Doe', l.inboxToolsMarkUnread);
    expect(tools().unread, {'wa:k'});
    expect(
      tester.widget<InboxConversationTile>(row('Kossi Doe')).isManuallyUnread,
      isTrue,
    );
    await choose('Kossi Doe', l.inboxToolsMarkRead);
    expect(tools().unread, isEmpty);

    await tester.drag(row('Kossi Doe'), const Offset(-330, 0));
    await tester.pumpAndSettle();
    expect(tools().archived, {'wa:k'});
    expect(find.text('Kossi Doe'), findsNothing);
    await tester.tap(find.text(l.inboxToolsUndo));
    await tester.pumpAndSettle();
    expect(find.text('Kossi Doe'), findsOneWidget);

    await choose('Kossi Doe', l.inboxToolsSelect);
    await tester.tap(find.text(l.inboxToolsSelectAll));
    await tester.pumpAndSettle();
    expect(find.text(l.inboxToolsSelection(2)), findsOneWidget);
    await tester.tap(find.byTooltip(l.cancel));
    await tester.pumpAndSettle();

    container.read(messageDraftProvider('wa:k').notifier).set('À finir');
    await tester.pumpAndSettle();
    expect(said('À finir'), findsOneWidget);

    await choose('Kossi Doe', l.inboxToolsRemove);
    await tester.tap(find.text(l.inboxToolsConfirmRemove));
    await tester.pumpAndSettle();
    expect(find.text('Kossi Doe'), findsNothing);
  });

  testWidgets('a number is found however it is spaced, in both searches', (
    tester,
  ) async {
    await open(tester, TwoCustomers(), const ConversationsScreen());
    await tester.enterText(find.byType(TextField), '90 11 22');
    await tester.pumpAndSettle();
    expect(find.text('Afi Mensah'), findsOneWidget);
    expect(find.text('Kossi Doe'), findsNothing);
    await tester.tap(find.byTooltip(l.inboxToolsSearch));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'ramettes');
    await tester.pumpAndSettle();
    expect(find.text('Avez-vous des ramettes ?'), findsWidgets);
    await tester.tap(find.widgetWithText(ListTile, 'Afi Mensah'));
    await tester.pumpAndSettle();
    expect(find.byType(WhatsAppThread), findsOneWidget);
  });
}
