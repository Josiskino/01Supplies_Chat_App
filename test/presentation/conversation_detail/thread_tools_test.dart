import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supplies_chat_app/core/l10n/generated/app_localizations.dart';
import 'package:supplies_chat_app/data/models/messaging/message_model.dart';
import 'package:supplies_chat_app/presentation/pages/conversation_detail/widgets/chat_bubble.dart';
import 'package:supplies_chat_app/presentation/shared/models/conversation_view_data.dart';

void main() {
  test('receipt dates survive a local snapshot and are never inferred', () {
    final message = MessageModel.fromJson({
      'id': 'a',
      'type': 'text',
      'content': 'hello',
      'receipts': [
        {
          'userId': 'peer',
          'deliveredAt': '2026-10-02T18:14:00Z',
          'readAt': 'bad',
        },
      ],
    }).toEntity();
    final restored = MessageModel.fromJson(
      MessageModel.toSnapshot(message),
    ).toEntity();
    expect(restored.receipts.single.userId, 'peer');
    expect(
      restored.receipts.single.deliveredAt?.toUtc(),
      DateTime.utc(2026, 10, 2, 18, 14),
    );
    expect(restored.receipts.single.readAt, isNull);
  });

  testWidgets(
    'every outgoing message shows its receipt, incoming messages do not',
    (tester) async {
      for (final status in [
        MessageStatus.sent,
        MessageStatus.delivered,
        MessageStatus.read,
      ]) {
        await tester.pumpWidget(
          MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: Column(
                children: [
                  for (final mine in [true, false])
                    ChatBubble(
                      message: ChatMessageData(
                        id: mine.toString(),
                        text: '*Hello* _there_ ~now~',
                        timeLabel: '17:42',
                        isMine: mine,
                        status: status,
                      ),
                      isFirstOfGroup: true,
                      isLastOfGroup: true,
                    ),
                ],
              ),
            ),
          ),
        );
        expect(
          find.byIcon(
            status == MessageStatus.sent ? Icons.done : Icons.done_all,
          ),
          findsOneWidget,
        );
        expect(
          find.textContaining('Hello there now', findRichText: true),
          findsNWidgets(2),
        );
      }
    },
  );
}
