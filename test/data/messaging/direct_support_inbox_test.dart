import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supplies_chat_app/core/providers/auth/auth_provider.dart';
import 'package:supplies_chat_app/core/providers/messaging/inbox_snapshot_store.dart';
import 'package:supplies_chat_app/core/providers/messaging/message_provider.dart';
import 'package:supplies_chat_app/core/providers/messaging/support_provider.dart';
import 'package:supplies_chat_app/core/providers/realtime/push_provider.dart';
import 'package:supplies_chat_app/core/services/local_storage/shared_preferences_storage.dart';
import 'package:supplies_chat_app/data/models/messaging/support_ticket_model.dart';
import 'package:supplies_chat_app/domain/entity/auth/user_entity.dart';
import 'package:supplies_chat_app/domain/entity/auth/user_role.dart';
import 'package:supplies_chat_app/domain/entity/messaging/conversation_entity.dart';
import 'package:supplies_chat_app/domain/entity/messaging/conversation_list_entry.dart';
import 'package:supplies_chat_app/domain/entity/messaging/support_ticket_entity.dart';
import 'package:supplies_chat_app/presentation/shared/models/conversation_view_data.dart';

import '../../helpers/test_environment.dart';
import 'inbox_data_test.dart' as fixtures;

const _agent = UserEntity(
  id: 'agent',
  email: 'agent@01supplies.com',
  firstName: 'Ama',
  lastName: 'Agent',
  role: UserRole.support,
);

const _customer = UserEntity(
  id: 'customer',
  email: '',
  firstName: 'Kofi',
  lastName: 'Client',
  role: UserRole.client,
);

void main() {
  setUpAll(setUpTestEnvironment);

  test('a direct support ticket (no orderId) parses as general support', () {
    // `POST /messaging/support` from the client Messages tab, as listed by
    // `GET /messaging/support` on origin/develop.
    final ticket = SupportTicketModel.fromJson({
      'id': 't1',
      'userId': 'customer',
      'subject': 'Message direct client',
      'description': 'Le client écrit directement au support, hors commande.',
      'category': 'general',
      'priority': 'medium',
      'status': 'open',
      'conversationId': 'c1',
      'user': {'id': 'customer', 'firstName': 'Kofi', 'lastName': 'Client'},
      'updatedAt': '2026-11-26T10:00:00Z',
    }).toEntity();
    expect(ticket.orderId, isNull);
    final entry = ConversationListEntry.fromTicket(ticket, me: 'agent');
    expect(entry.isSupport, isTrue);
    expect(entry.isGeneralSupport, isTrue);
    expect(entry.isInSupportInbox, isFalse);
    expect(entry.title, 'Kofi Client');
    expect(
      ConversationListItemData.fromEntry(entry, timeLabel: '10:00').kindLabel,
      'Support · Hors commande',
    );
  });

  test('order tickets are not marked as general support', () {
    final ticket = SupportTicketModel.fromJson({
      'id': 't2',
      'subject': 'Commande 01-ORD 1',
      'description': 'Le client souhaite échanger au sujet de sa commande.',
      'status': 'open',
      'conversationId': 'c2',
      'orderId': '64a1b2c3d4e5f6a7b8c9d0e1',
      'updatedAt': '2026-11-26T10:00:00Z',
    }).toEntity();
    final entry = ConversationListEntry.fromTicket(ticket);
    expect(entry.isGeneralSupport, isFalse);
    expect(entry.isInSupportInbox, isTrue);
  });

  test(
    'the shared queue lists a direct support ticket once it has a message',
    () async {
      final repository = fixtures.FakeRepository()
        ..tickets = [
          SupportTicketEntity(
            id: 't1',
            conversationId: 'c1',
            subject: 'Message direct client',
            description: '',
            status: TicketStatus.open,
            priority: TicketPriority.medium,
            category: 'general',
            updatedAt: DateTime.utc(2026, 11, 26, 10),
            author: _customer,
            participantIds: const ['agent'],
            lastMessage: 'Bonjour, une question sur mon compte',
            lastMessageType: 'text',
          ),
        ]
        ..conversations = [
          ConversationEntity(
            id: 'c1',
            type: 'support',
            supportTicketId: 't1',
            updatedAt: DateTime.utc(2026, 11, 26, 10),
            lastMessage: 'Bonjour, une question sur mon compte',
            lastMessageType: 'text',
            lastSender: _customer,
            unreadCount: 1,
          ),
        ];
      final container = ProviderContainer(
        overrides: [
          supportRepositoryProvider.overrideWith((ref) => repository),
          messageRepositoryProvider.overrideWith(
            (ref) => fixtures.FakeMessages(),
          ),
        ],
      );
      addTearDown(container.dispose);
      container.read(currentUserProvider.notifier).set(_agent);
      final subscription = container.listen(supportQueueProvider, (_, _) {});
      addTearDown(subscription.close);

      final rows = await container.read(supportQueueProvider.future);
      expect(rows, hasLength(1));
      expect(rows.single.conversationId, 'c1');
      expect(rows.single.isGeneralSupport, isTrue);
      expect(rows.single.title, 'Kofi Client');
      expect(rows.single.preview, 'Bonjour, une question sur mon compte');
      expect(rows.single.unreadCount, 1);

      final store = PreferencesInboxSnapshotStore(SharedPreferencesStorage());
      await store.save('agent', rows);
      final saved = (await store.load('agent')).single;
      expect(saved.isSupport, isTrue);
      expect(saved.ticketId, 't1');
      expect(saved.isInSupportInbox, isFalse);

      final queue = container.read(supportQueueProvider.notifier);
      final published = <List<ConversationListEntry>>[];
      final reader = container.listen(supportQueueProvider, (_, value) {
        if (value.hasValue) published.add(value.requireValue);
      });
      addTearDown(reader.close);

      queue.markConversationRead('c1', through: rows.single.date);
      expect(published.single.single.unreadCount, 0);
      expect(published.single.single.isInSupportInbox, isFalse);

      queue.markConversationRead('c1', through: rows.single.date);
      expect(published, hasLength(1));
    },
  );

  test('its message push opens the thread', () {
    // `handleSupportMessageCreated` (notification-service, origin/develop).
    final route = PushRoute.fromData({
      'type': 'message.new',
      'conversationType': 'support',
      'conversationId': 'c1',
      'ticketId': 't1',
      'senderName': 'Kofi Client',
    });
    expect(route?.conversationId, 'c1');
    expect(route?.ticketId, 't1');
  });

  group('conversation title without a profile', () {
    ConversationEntity direct({
      List<UserEntity> participants = const [],
      UserEntity? lastSender,
    }) => ConversationEntity(
      id: 'c',
      updatedAt: DateTime.utc(2026),
      participants: participants,
      lastSender: lastSender,
      lastMessage: 'Je suis en route pour votre commande',
      lastMessageType: 'text',
    );

    const bare = UserEntity(
      id: 'driver',
      email: '',
      firstName: '',
      lastName: '',
      role: UserRole.delivery,
    );

    test('uses the last message author', () {
      expect(
        ConversationListEntry.conversationTitleFor(
          direct(
            participants: [bare],
            lastSender: bare.copyWith(firstName: 'Kossi'),
          ),
          me: 'agent',
        ),
        'Kossi',
      );
    });

    test('then the other person\'s role', () {
      expect(
        ConversationListEntry.conversationTitleFor(
          direct(participants: [bare]),
          me: 'agent',
        ),
        'Livreur',
      );
    });

    test('never the viewer', () {
      expect(
        ConversationListEntry.conversationTitleFor(
          direct(lastSender: _agent),
          me: 'agent',
        ),
        'Conversation',
      );
    });
  });

  test('a ticket author without any name reads "Client", not blank', () {
    final ticket = SupportTicketEntity(
      id: 't',
      conversationId: 'c',
      subject: '',
      description: '',
      status: TicketStatus.open,
      priority: TicketPriority.medium,
      category: 'general',
      updatedAt: DateTime.utc(2026),
      author: const UserEntity(
        id: 'customer',
        email: '',
        firstName: '',
        lastName: '',
        role: UserRole.client,
      ),
    );
    expect(ticket.authorName, 'Client');
  });
}
