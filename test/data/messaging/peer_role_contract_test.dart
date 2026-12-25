import 'package:flutter_test/flutter_test.dart';
import 'package:supplies_chat_app/data/models/auth/user_model.dart';
import 'package:supplies_chat_app/data/models/messaging/conversation_model.dart';
import 'package:supplies_chat_app/data/models/messaging/message_model.dart';
import 'package:supplies_chat_app/data/models/messaging/support_ticket_model.dart';
import 'package:supplies_chat_app/domain/entity/auth/user_role.dart';
import 'package:supplies_chat_app/domain/entity/messaging/conversation_list_entry.dart';

void main() {
  test('profile role arrays preserve the first account role', () {
    for (final role in UserRole.values) {
      final user = UserModel.fromJson({
        'id': 'peer',
        'role': [role.wireName],
      }).toEntity();
      expect(user.role, role);
    }
    expect(UserModel.fromJson({'role': <String>[]}).toEntity().role, isNull);
    expect(
      UserModel.fromJson({
        'role': ['auditor', 'admin'],
      }).toEntity().role,
      isNull,
    );
  });

  test('ticket and direct rows display account roles supplied as arrays', () {
    for (final role in ['client', 'delivery', 'vendor']) {
      final profile = {
        'id': 'peer',
        'firstName': 'Peer',
        'role': [role],
      };
      final ticket = SupportTicketModel.fromJson({
        'id': 'ticket',
        'conversationId': 'conversation',
        'user': profile,
      }).toEntity();
      final conversation = ConversationModel.fromJson({
        'id': 'conversation',
        'participants': [
          {'userId': 'peer', 'role': 'member', 'user': profile},
        ],
      }).toEntity();
      expect(
        ConversationListEntry.fromTicket(ticket).peerRole,
        UserRole.fromWire(role),
      );
      expect(
        ConversationListEntry.fromConversation(conversation, me: 'me').peerRole,
        UserRole.fromWire(role),
      );
    }
  });

  group('a client who became a driver', () {
    Map<String, dynamic> profile(List<String> roles) => {
      'id': 'peer',
      'firstName': 'Peer',
      'role': roles,
    };

    test('is shown as a driver in ticket and direct rows', () {
      final ticket = SupportTicketModel.fromJson({
        'id': 'ticket',
        'conversationId': 'conversation',
        'user': profile(['client', 'delivery']),
      }).toEntity();
      final conversation = ConversationModel.fromJson({
        'id': 'conversation',
        'participants': [
          {
            'userId': 'peer',
            'role': 'member',
            'user': profile(['client', 'delivery']),
          },
        ],
      }).toEntity();
      for (final entry in [
        ConversationListEntry.fromTicket(ticket),
        ConversationListEntry.fromConversation(conversation, me: 'me'),
      ]) {
        expect(entry.peerRole, UserRole.delivery);
        expect(entry.peerRoleLabel, 'Livreur');
      }
    });

    test('stays a driver when the message is read back from the cache', () {
      final message = MessageModel.fromJson({
        'id': 'message',
        'conversationId': 'conversation',
        'content': 'Bonjour',
        'createdAt': '2026-12-25T10:00:00.000Z',
        'sender': profile(['client', 'delivery']),
      }).toEntity();
      final cached = MessageModel.fromJson(
        MessageModel.toSnapshot(message),
      ).toEntity();
      expect(cached.sender?.contactRole, UserRole.delivery);
    });

    test('keeps the access rights of the primary role', () {
      final user = UserModel.fromJson(
        profile(['client', 'delivery']),
      ).toEntity();
      expect(user.role, UserRole.client);
      expect(user.canAccessWorkspace, isFalse);
    });

    test('other accounts keep their primary role', () {
      UserRole? shown(List<String> roles) =>
          UserModel.fromJson(profile(roles)).toEntity().contactRole;
      expect(shown(['client']), UserRole.client);
      expect(shown(['delivery', 'client']), UserRole.delivery);
      expect(shown(['client', 'delivery', 'support']), UserRole.client);
      expect(shown(['auditor', 'delivery']), isNull);
    });
  });
}
