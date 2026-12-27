import 'package:flutter_test/flutter_test.dart';
import 'package:supplies_chat_app/core/utils/chat_contact_message.dart';
import 'package:supplies_chat_app/domain/entity/messaging/conversation_list_entry.dart';

void main() {
  test('a card survives the trip through a text message', () {
    const card = ChatContact(
      name: 'Afi Mensah',
      phones: ['+228 90 11 22 33', '+228 91 11 22 33'],
    );
    expect(card.encode(), '👤 Afi Mensah\n+228 90 11 22 33\n+228 91 11 22 33');
    expect(ChatContact.parse(card.encode()), [card]);
    expect(ChatContact.parse('\n${card.encode()}\n'), [card]);
  });

  test('several cards of WhatsApp stay apart, one without a name shows its '
      'number', () {
    final cards = ChatContact.parse('👤 Kossi\n+22890000001\n\n👤\n91000002');
    expect(cards.map((card) => card.name), ['Kossi', '91000002']);
  });

  test('an ordinary message is never taken for a card', () {
    for (final text in [
      null,
      '',
      '👤',
      '👤 Afi',
      '👤 Afi\nappelle-moi au 90112233',
      'Afi\n+228 90 11 22 33',
      '👤 Afi\n+228 90 11 22 33\n\nMerci !',
    ]) {
      expect(ChatContact.parse(text), isEmpty, reason: '$text');
    }
  });

  test('a name stays on one line and within what Wattisend accepts', () {
    final card = ChatContact(
      name: 'Afi\n+228 1  Mensah ${'é' * 200}',
      phones: const ['+228 90 11 22 33'],
    );
    final read = ChatContact.parse(card.encode()).single;
    expect(read.name, startsWith('Afi +228 1 Mensah'));
    expect(read.name.length, ChatContact.maxNameLength);
    expect(read.phones, card.phones);
  });

  test('a number is written with its country, whatever the account holds', () {
    for (final raw in [
      '90112233',
      '22890112233',
      '0022890112233',
      '+228 90-11-22-33',
    ]) {
      expect(ChatContact.phoneLabel(raw), '+228 90 11 22 33');
    }
    expect(ChatContact.phoneLabel('33612345678'), '+33612345678');
    expect(ChatContact.phoneLabel('12025550123'), '+1 202 555 0123');
    expect(
      ChatContact.phoneUri('+228 90 11 22 33').toString(),
      'tel:+22890112233',
    );
  });

  test('conversation lists name the card', () {
    const text = '👤 Afi Mensah\n+228 90 11 22 33';
    expect(chatCardLabel(text), '👤 Afi Mensah');
    expect(chatCardLabel('$text\n\n$text'), '👤 2 contacts');
    expect(chatCardLabel('Bonjour'), isNull);
    expect(
      chatCardLabel('📍 Position\nhttps://maps.google.com/?q=6.13,1.22'),
      '📍 Position',
    );
    expect(ConversationListEntry.formatPreview(text), '👤 Afi Mensah');
  });
}
