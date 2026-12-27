import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supplies_chat_app/core/l10n/generated/app_localizations.dart';
import 'package:supplies_chat_app/core/utils/chat_location_message.dart';
import 'package:supplies_chat_app/domain/entity/messaging/conversation_list_entry.dart';
import 'package:supplies_chat_app/presentation/pages/conversation_detail/widgets/chat_bubble.dart';
import 'package:supplies_chat_app/presentation/shared/models/conversation_view_data.dart';
import 'package:supplies_chat_app/presentation/widgets/chat/chat_location_widgets.dart';

const _location = ChatLocation(latitude: 4.051234, longitude: 9.767891);

Widget _host(ChatMessageData message, {ValueChanged<ChatLocation>? onOpen}) =>
    MaterialApp(
      locale: const Locale('fr'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: ChatBubble(
          message: message,
          isFirstOfGroup: true,
          isLastOfGroup: true,
          onOpenLocation: onOpen,
        ),
      ),
    );

void main() {
  testWidgets('a location message renders as a card, not as raw text', (
    tester,
  ) async {
    final opened = <ChatLocation>[];
    await tester.pumpWidget(
      _host(
        ChatMessageData(
          id: 'm1',
          text: _location.encode(),
          timeLabel: '10:42',
          isMine: false,
        ),
        onOpen: opened.add,
      ),
    );

    expect(find.byType(ChatLocationCard), findsOneWidget);
    expect(find.text('Position'), findsOneWidget);
    expect(find.text('4.051234, 9.767891'), findsOneWidget);
    expect(find.text('10:42'), findsOneWidget);
    expect(find.textContaining('maps.google.com'), findsNothing);

    await tester.tap(find.byType(ChatLocationCard));
    await tester.longPress(find.byType(ChatLocationCard));
    expect(opened, [_location, _location]);
  });

  testWidgets('an ordinary text message keeps its text', (tester) async {
    await tester.pumpWidget(
      _host(
        const ChatMessageData(
          id: 'm2',
          text: 'Bonjour',
          timeLabel: '10:42',
          isMine: true,
        ),
      ),
    );
    expect(find.byType(ChatLocationCard), findsNothing);
    expect(find.textContaining('Bonjour'), findsOneWidget);
  });

  test('the inbox preview shows the location label', () {
    expect(
      ConversationListEntry.formatPreview(_location.encode()),
      '📍 Position',
    );
    expect(
      ConversationListEntry.formatPreview(
        _location.encode(),
        me: 'u1',
        senderId: 'u1',
      ),
      'Vous : 📍 Position',
    );
  });
}
