import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:supplies_chat_app/core/l10n/generated/app_localizations.dart';
import 'package:supplies_chat_app/core/utils/chat_link.dart';
import 'package:supplies_chat_app/core/utils/chat_message_links.dart';
import 'package:supplies_chat_app/presentation/pages/conversation_detail/widgets/chat_bubble.dart';
import 'package:supplies_chat_app/presentation/pages/conversation_detail/widgets/chat_link_preview.dart';
import 'package:supplies_chat_app/presentation/shared/models/conversation_view_data.dart';

void main() {
  final opened = <String>[];
  final originalLauncher = chatLinkLauncher;
  setUp(() {
    opened.clear();
    chatLinkLauncher = (uri) async {
      opened.add(uri.toString());
      return true;
    };
  });
  tearDown(() => chatLinkLauncher = originalLauncher);

  Future<void> showMessage(
    WidgetTester tester,
    String text, {
    bool mine = false,
  }) async {
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) => Scaffold(
            body: Center(
              child: SizedBox(
                width: 350,
                child: ChatBubble(
                  message: ChatMessageData(
                    id: 'x',
                    text: text,
                    timeLabel: '12:35',
                    isMine: mine,
                  ),
                  isFirstOfGroup: true,
                  isLastOfGroup: true,
                ),
              ),
            ),
          ),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MaterialApp.router(
        routerConfig: router,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('fr'),
      ),
    );
    await tester.pumpAndSettle();
  }

  List<TextSpan> links(WidgetTester tester) {
    final spans = <TextSpan>[];
    for (final rich in tester.widgetList<RichText>(find.byType(RichText))) {
      rich.text.visitChildren((span) {
        if (span is TextSpan && span.recognizer is TapGestureRecognizer) {
          spans.add(span);
        }
        return true;
      });
    }
    return spans;
  }

  testWidgets(
    'international and national numbers keep their exact labels and link style',
    (tester) async {
      const numbers = [
        '+1 (415) 555-2671',
        '00 33 6 12 34 56 78',
        '90 12 34 56',
        '06.12.34.56.78',
        '08031234567',
        '(020) 7946 0958',
        '22890123456',
        '+225\u00a007\u202f12 34 56 78',
      ];
      await showMessage(tester, 'Contact : ${numbers.join(', ')}.');
      final spans = links(tester);
      expect(spans.map((s) => s.text), numbers);
      for (final span in spans) {
        expect(span.style?.decoration, TextDecoration.underline);
        expect(span.style?.color, const Color(0xFF375C98));
        expect(span.style?.decorationColor, span.style?.color);
      }
      expect(find.byType(ChatLinkPreview), findsNothing);
      expect(opened, isEmpty);
    },
  );

  testWidgets(
    'sent phone link opens a dismissible choice before any external action',
    (tester) async {
      const number = '+33 6 12 34 56 78';
      await showMessage(tester, number, mine: true);
      final span = links(tester).single;
      expect(span.style?.color, const Color(0xFFDCE5FF));
      Future<void> openSheet() async {
        await tester.tapAt(
          tester.getTopLeft(
                find
                    .byWidgetPredicate(
                      (w) =>
                          w is RichText &&
                          w.text.toPlainText().startsWith(number),
                    )
                    .first,
              ) +
              const Offset(10, 9),
        );
        await tester.pumpAndSettle();
        expect(find.text('WhatsApp'), findsOneWidget);
        expect(find.text('Téléphone'), findsOneWidget);
      }

      await openSheet();
      await tester.tapAt(const Offset(20, 20));
      await tester.pumpAndSettle();
      expect(opened, isEmpty);
      await openSheet();
      await tester.tap(find.text('WhatsApp'));
      await tester.pumpAndSettle();
      expect(opened, ['https://wa.me/33612345678']);
      await openSheet();
      await tester.tap(find.text('Téléphone'));
      await tester.pumpAndSettle();
      expect(opened.last, 'tel:+33612345678');
    },
  );

  testWidgets('each received number has its own dial target', (tester) async {
    await showMessage(tester, '00229 01 97 12 34 56 ou 06 12 34 56 78');
    final spans = links(tester);
    expect(spans, hasLength(2));
    for (final span in spans) {
      (span.recognizer! as TapGestureRecognizer).onTap!();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Téléphone'));
      await tester.pumpAndSettle();
    }
    expect(opened, ['tel:+2290197123456', 'tel:0612345678']);
  });

  testWidgets(
    'dates, coordinates, amounts and order numbers are not phone links',
    (tester) async {
      await showMessage(
        tester,
        '2026-12-16, 16.12.2026, 192.168.10.12, 6.1234567, '
        '1.2345678, #90123456, CMD-90123456, commande 90123456, 100 000 000 FCFA, 3456.',
      );
      expect(links(tester), isEmpty);
    },
  );

  testWidgets(
    'a bare 228 is international, while a local number never guesses a country',
    (tester) async {
      await showMessage(tester, '228 90 12 34 56 ou 90 12 34 56');
      final spans = links(tester);
      expect(spans, hasLength(2));
      (spans.first.recognizer! as TapGestureRecognizer).onTap!();
      await tester.pumpAndSettle();
      await tester.tap(find.text('WhatsApp'));
      await tester.pumpAndSettle();
      expect(opened, ['https://wa.me/22890123456']);
      (spans.last.recognizer! as TapGestureRecognizer).onTap!();
      await tester.pumpAndSettle();
      expect(find.text('WhatsApp'), findsNothing);
      await tester.tap(find.text('Téléphone'));
      await tester.pumpAndSettle();
      expect(opened.last, 'tel:90123456');
    },
  );

  testWidgets(
    'an unknown calling code or a partial international number stays plain',
    (tester) async {
      await showMessage(tester, 'Contact +999 12 345 678, +33 6 12 34.');
      expect(links(tester), isEmpty);
      expect(opened, isEmpty);
    },
  );

  test(
    'phone links never split a URL or an email and never create a web preview',
    () {
      const text =
          '90.12.34.56 puis https://wa.me/22890123456 ou '
          '1234567890@test.org et +44 (0)20 7946 0958.';
      final web = ChatLink.extract(text);
      expect(web.map((l) => l.label), ['https://wa.me/22890123456']);
      final inline = ChatMessageLinks.inline(text, web);
      expect(inline.map((l) => l.uri.toString()), [
        'tel:90123456',
        'https://wa.me/22890123456',
        'tel:+442079460958',
      ]);
      for (final link in inline) {
        expect(
          text.substring(link.start, link.start + link.label.length),
          link.label,
        );
      }
    },
  );

  testWidgets(
    'a phone at the end of a folded message is usable after expanding',
    (tester) async {
      await showMessage(tester, 'a\nb\nc\nd\ne\nf\ng\n+221 77 123 45 67');
      await tester.tap(find.text('Voir plus'));
      await tester.pumpAndSettle();
      (links(tester).single.recognizer! as TapGestureRecognizer).onTap!();
      await tester.pumpAndSettle();
      await tester.tap(find.text('WhatsApp'));
      await tester.pumpAndSettle();
      expect(opened, ['https://wa.me/221771234567']);
    },
  );

  testWidgets(
    'failed launches show localized feedback without calling a fallback',
    (tester) async {
      chatLinkLauncher = (uri) async {
        opened.add(uri.toString());
        return false;
      };
      await showMessage(tester, '+1 415 555 2671');
      (links(tester).single.recognizer! as TapGestureRecognizer).onTap!();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Téléphone'));
      await tester.pumpAndSettle();
      expect(find.byType(SnackBar), findsOneWidget);
      expect(opened, ['tel:+14155552671']);
    },
  );

  test(
    'adjacent numbers with spaces, a slash or a line break are separate targets',
    () {
      const text = '90123456 92456789\n(+228) 99 12 34 56/+33 6 12 34 56 78';
      final links = ChatMessageLinks.inline(text, ChatLink.extract(text));
      expect(links.map((l) => l.label), [
        '90123456',
        '92456789',
        '(+228) 99 12 34 56',
        '+33 6 12 34 56 78',
      ]);
      expect(links.map((l) => l.uri.toString()), [
        'tel:90123456',
        'tel:92456789',
        'tel:+22899123456',
        'tel:+33612345678',
      ]);
    },
  );
}
