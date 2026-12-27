import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supplies_chat_app/domain/entity/messaging/message_attachment_entity.dart';
import 'package:supplies_chat_app/domain/entity/messaging/message_entity.dart';
import 'package:supplies_chat_app/presentation/pages/conversation_detail/thread_media.dart';
import 'package:supplies_chat_app/presentation/pages/conversation_detail/widgets/widest_column.dart';

MessageEntity _message(
  String id,
  String content, {
  MessageType type = MessageType.text,
  List<MessageAttachmentEntity> details = const [],
}) => MessageEntity(
  id: id,
  conversationId: 'c1',
  senderId: 'peer',
  content: content,
  type: type,
  delivery: MessageDelivery.sent,
  sentAt: DateTime.utc(2026, 12, 1),
  attachmentDetails: details,
);

void main() {
  test('shared media are collected newest first, by kind', () {
    final items = collectThreadMedia([
      _message('old', 'Voir https://example.com/catalogue'),
      _message(
        'photo',
        '',
        type: MessageType.image,
        details: const [
          MessageAttachmentEntity(
            url: 'https://cdn.example.com/a.jpg',
            mimeType: 'image/jpeg',
          ),
        ],
      ),
      _message(
        'doc',
        '',
        type: MessageType.file,
        details: const [
          MessageAttachmentEntity(
            url: 'https://cdn.example.com/facture.pdf',
            name: 'facture.pdf',
            mimeType: 'application/pdf',
          ),
        ],
      ),
      _message('plain', 'Bonjour'),
    ]);
    expect(items.map((i) => (i.message.id, i.kind)), [
      ('doc', ThreadMediaKind.document),
      ('photo', ThreadMediaKind.photo),
      ('old', ThreadMediaKind.link),
    ]);
    expect(items.first.label, 'facture.pdf');
    expect(items.last.url, 'https://example.com/catalogue');
  });

  testWidgets('a short line is stretched to the widest one', (tester) async {
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: WidestColumn(
            children: [
              SizedBox(key: Key('wide'), width: 240, height: 20),
              Align(
                alignment: Alignment.centerRight,
                widthFactor: 1,
                child: SizedBox(key: Key('time'), width: 40, height: 12),
              ),
            ],
          ),
        ),
      ),
    );
    final wide = tester.getRect(find.byKey(const Key('wide')));
    final time = tester.getRect(find.byKey(const Key('time')));
    expect(tester.getSize(find.byType(WidestColumn)), const Size(240, 32));
    expect(time.right, wide.right);
    expect(time.top, wide.bottom);
  });
}
