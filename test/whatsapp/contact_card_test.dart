import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supplies_chat_app/core/utils/chat_contact_message.dart';
import 'package:supplies_chat_app/core/utils/api_types.dart';
import 'package:supplies_chat_app/flavors.dart';
import 'package:supplies_chat_app/presentation/pages/conversation_detail/widgets/message_composer.dart';
import 'package:supplies_chat_app/presentation/pages/whatsapp/whatsapp_inbox.dart';
import 'package:supplies_chat_app/presentation/widgets/chat/chat_contact_card.dart';

import 'inbox_test.dart';
import 'parity_test.dart' show TwoCustomers, signedIn;

/// Gives back the cards it was sent, as Wattisend does.
class _Cards extends TwoCustomers {
  @override
  Future<ApiResult<Map<String, dynamic>>> respond(
    String path,
    String method,
    dynamic data,
  ) async {
    final answer = await super.respond(path, method, data);
    if (method != 'GET' || !path.endsWith('/a/messages')) return answer;
    return ApiSuccess(
      statusCode: 200,
      data: {
        ...answer.data!,
        'items': [
          for (final write in sent)
            if (write['attachment'] case final Map<String, dynamic> card)
              {
                'id': write['request_id'],
                'direction': 'outbound',
                'type': 'contacts',
                'author': 'team',
                'status': 'sent',
                'at': '2026-12-20T12:30:00Z',
                'contacts': [
                  {
                    'name': card['name'],
                    'phones': [card['phone']],
                  },
                ],
              },
          ...answer.data!['items'] as List,
        ],
      },
    );
  }
}

void main() {
  FlavorConfig.flavor = Flavor.development;
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('a contact leaves as a WhatsApp card and shows as one', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final client = _Cards()..mine = true;
    final container = signedIn(client);
    await tester.pumpWidget(
      whatsAppHost(
        container,
        const WhatsAppThread(thread: 'a', name: 'Afi Mensah'),
      ),
    );
    await tester.pumpAndSettle();

    tester
        .widget<MessageComposer>(find.byType(MessageComposer))
        .onSendContacts!([
      const ChatContact(name: 'Kossi Doe', phones: ['+228 91 44 55 66']),
    ]);
    await tester.pumpAndSettle();
    expect(client.sent.last['operation'], 'send');
    expect(client.sent.last['attachment'], {
      'type': 'contact',
      'name': 'Kossi Doe',
      'phone': '+228 91 44 55 66',
    });
    final card = find.byType(ChatContactCards);
    expect(card, findsOneWidget);

    // Several leave one after another, as they were picked.
    tester
        .widget<MessageComposer>(find.byType(MessageComposer))
        .onSendContacts!([
      const ChatContact(name: 'Un', phones: ['+228 91 00 00 01']),
      const ChatContact(name: 'Deux', phones: ['+228 91 00 00 02']),
    ]);
    await tester.pumpAndSettle();
    expect(
      [
        for (final write in client.sent)
          if (write['attachment'] case final Map<String, dynamic> card)
            card['name'],
      ],
      ['Kossi Doe', 'Un', 'Deux'],
    );

    // He already writes to the team: « Message » opens that conversation.
    await tester.tap(
      find.descendant(
        of: find.ancestor(
          of: find.text('Kossi Doe'),
          matching: find.byType(ChatContactCards),
        ),
        matching: find.text('Message'),
      ),
    );
    // A second tap would have been a reaction.
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(
      tester.widget<WhatsAppThread>(find.byType(WhatsAppThread)).thread,
      'k',
    );
    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
  });
}
