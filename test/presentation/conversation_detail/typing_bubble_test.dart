import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supplies_chat_app/core/l10n/generated/app_localizations.dart';
import 'package:supplies_chat_app/presentation/pages/conversation_detail/widgets/chat_bubble.dart';

void main() {
  testWidgets('the typing bubble shows bouncing dots and no text', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      const MaterialApp(
        locale: Locale('fr'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: TypingBubble()),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byType(TypingDots), findsOneWidget);
    expect(find.byType(ChatBubble), findsOneWidget);
    expect(find.textContaining('écrit'), findsNothing);
    expect(find.bySemanticsLabel(RegExp('En train d’écrire')), findsOneWidget);

    // The dots move: two frames of the cycle place them differently.
    Offset dot() => tester.getTopLeft(
      find
          .descendant(
            of: find.byType(TypingDots),
            matching: find.byType(Container),
          )
          .first,
    );
    final before = dot();
    await tester.pump(const Duration(milliseconds: 150));
    expect(dot(), isNot(before));
    semantics.dispose();
  });
}
