import 'package:flutter_test/flutter_test.dart';
import 'package:supplies_chat_app/domain/entity/auth/user_entity.dart';
import 'package:supplies_chat_app/domain/entity/auth/user_role.dart';
import 'package:supplies_chat_app/domain/entity/messaging/conversation_list_entry.dart';
import 'package:supplies_chat_app/domain/entity/messaging/message_entity.dart';
import 'package:supplies_chat_app/presentation/pages/conversation_detail/thread_header_name.dart';

ConversationListEntry _entry(String title) => ConversationListEntry(
  conversationId: 'c',
  title: title,
  preview: '',
  date: DateTime.utc(2026),
);

MessageEntity _message(String sender, String first, {MessageType? type}) =>
    MessageEntity(
      id: 'm-$sender',
      conversationId: 'c',
      senderId: sender,
      content: 'Je suis en route pour votre commande',
      type: type ?? MessageType.text,
      delivery: MessageDelivery.values.first,
      sentAt: DateTime.utc(2026),
      sender: UserEntity(
        id: sender,
        email: '',
        firstName: first,
        lastName: '',
        role: UserRole.delivery,
      ),
    );

void main() {
  test('a pushed thread (contactName "Conversation") takes the inbox name', () {
    expect(
      resolveThreadHeaderName(
        contactName: 'Conversation',
        entry: _entry('Kossi Livreur'),
      ),
      'Kossi Livreur',
    );
  });

  test('a real name from the opening screen is kept', () {
    expect(resolveThreadHeaderName(contactName: 'Awa Client'), 'Awa Client');
    expect(
      resolveThreadHeaderName(contactName: 'Afi', entry: _entry('Afi Mensah')),
      'Afi',
    );
  });

  test('a generic name falls back to the incoming message author', () {
    expect(
      resolveThreadHeaderName(
        contactName: 'Conversation',
        entry: _entry('Conversation'),
        messages: [
          _message('agent', 'Moi'),
          _message('system', 'Système', type: MessageType.system),
          _message('driver', 'Kossi'),
        ],
        me: 'agent',
      ),
      'Kossi',
    );
  });

  test('nothing known: the generic label stays', () {
    expect(resolveThreadHeaderName(), 'Conversation');
    expect(
      resolveThreadHeaderName(entry: _entry('Demande de support')),
      'Demande de support',
    );
    expect(
      resolveThreadHeaderName(
        contactName: 'Conversation',
        entry: _entry('Demande de support'),
      ),
      'Conversation',
    );
  });
}
