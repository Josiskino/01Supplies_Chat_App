import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supplies_chat_app/config/theme/theme.dart';
import 'package:supplies_chat_app/core/utils/localization_helper.dart';
import 'package:supplies_chat_app/presentation/pages/conversation_detail/widgets/chat_bubble.dart';
import 'package:supplies_chat_app/presentation/pages/conversation_detail/widgets/sticky_date_list.dart';
import 'package:supplies_chat_app/presentation/shared/models/conversation_view_data.dart';

void main() {
  String lines(int count) => List.generate(count, (i) => 'Ligne $i').join('\n');

  Future<void> pumpThread(
    WidgetTester tester,
    String text, {
    bool mine = true,
    double width = 390,
    double scale = 1,
    String id = 'm1',
    String time = '12:35',
    bool withHistory = false,
    bool isPreview = false,
    bool dark = false,
    bool reduceMotion = false,
    double trailingHeight = 0,
  }) async {
    final now = DateTime(2026, 1, 1);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => Theme(
          data: dark
              ? TAppTheme.darkThemeData(context)
              : TAppTheme.lightThemeData(context),
          child: child!,
        ),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('fr'),
        home: Scaffold(
          body: MediaQuery(
            data: MediaQueryData(
              size: Size(width, 600),
              disableAnimations: reduceMotion,
              textScaler: TextScaler.linear(scale),
            ),
            child: SizedBox(
              width: width,
              child: StickyDateList(
                now: now,
                messages: [
                  if (withHistory)
                    DatedMessage(
                      sentAt: now,
                      child: const SizedBox(height: 700),
                    ),
                  DatedMessage(
                    sentAt: now,
                    child: ChatBubble(
                      isPreview: isPreview,
                      message: ChatMessageData(
                        id: id,
                        text: text,
                        timeLabel: time,
                        isMine: mine,
                      ),
                      isFirstOfGroup: true,
                      isLastOfGroup: true,
                    ),
                  ),
                  if (trailingHeight > 0)
                    DatedMessage(
                      sentAt: now,
                      child: SizedBox(height: trailingHeight),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  for (final dark in [false, true]) {
    testWidgets(
      'texte orange sans fond en thème ${dark ? "sombre" : "clair"}',
      (tester) async {
        for (final mine in [true, false]) {
          await pumpThread(tester, lines(8), dark: dark, mine: mine);
          for (final label in ['Voir plus', 'Voir moins']) {
            final context = tester.element(find.text(label));
            final color = DefaultTextStyle.of(context).style.color!;
            final orange = Theme.of(context).colorScheme.secondary;
            expect(color.r, greaterThan(color.g));
            expect(color.g, greaterThan(color.b));
            expect(color.r - color.b, lessThan(orange.r - orange.b));
            final material = context.findAncestorWidgetOfExactType<Material>()!;
            expect(material.color?.a ?? 0, 0);
            expect(
              tester.getTopLeft(find.text(label)).dx,
              tester.getTopLeft(find.text(lines(8))).dx,
            );
            await tester.tap(find.text(label));
            await tester.pumpAndSettle();
          }
        }
      },
    );
  }

  testWidgets('six lignes tiennent sans bouton et gardent leur heure', (
    tester,
  ) async {
    await pumpThread(tester, lines(6));
    expect(find.text('Voir plus'), findsNothing);
    expect(find.text('Voir moins'), findsNothing);
    expect(find.text('12:35'), findsOneWidget);
  });

  testWidgets('un long message se déplie et se replie dans le fil', (
    tester,
  ) async {
    final text = lines(40);
    await pumpThread(tester, text, withHistory: true);
    final body = find.text(text);
    expect(find.text('Voir plus'), findsOneWidget);
    expect(tester.widget<Text>(body).maxLines, 6);
    expect(tester.widget<Text>(body).overflow, TextOverflow.ellipsis);
    final preview = tester.getRect(body);

    await tester.tap(find.text('Voir plus'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.getRect(body).top, closeTo(preview.top, 1));
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(body).maxLines, isNull);
    expect(tester.getRect(body).height, greaterThan(preview.height));
    expect(tester.getRect(body).top, closeTo(preview.top, 1));
    expect(find.text('12:35'), findsOneWidget);

    await tester.ensureVisible(find.text('Voir moins'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Voir moins'));
    await tester.pumpAndSettle();
    expect(tester.getRect(body).height, preview.height);
    expect(find.text('Voir plus'), findsOneWidget);
  });

  testWidgets(
    'the bubble opens and closes progressively, even if interrupted',
    (tester) async {
      final text = lines(10);
      await pumpThread(tester, text);
      double height() => tester.getSize(find.byType(ChatBubble)).height;
      final folded = height();
      await tester.tap(find.text('Voir plus'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      final opening = height();
      await tester.pumpAndSettle();
      final open = height();
      expect(opening, greaterThan(folded));
      expect(opening, lessThan(open));
      await tester.tap(find.text('Voir moins'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 110));
      final closing = height();
      expect(closing, greaterThan(folded));
      expect(closing, lessThan(open));
      expect(tester.widget<Text>(find.text(text)).maxLines, isNull);
      await tester.tap(find.text('Voir plus'));
      await tester.pump();
      expect(height(), closeTo(closing, 1));
      await tester.pumpAndSettle();
      expect(height(), open);
    },
  );

  testWidgets('reduced motion applies the final size immediately', (
    tester,
  ) async {
    final text = lines(10);
    await pumpThread(tester, text, reduceMotion: true);
    await tester.tap(find.text('Voir plus'));
    await tester.pump();
    final height = tester.getSize(find.byType(ChatBubble)).height;
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(ChatBubble)).height, height);
    expect(tester.widget<Text>(find.text(text)).maxLines, isNull);
  });

  testWidgets(
    'a visible first line stays still when folding in a reversed thread',
    (tester) async {
      final text = lines(10);
      await pumpThread(tester, text, withHistory: true, trailingHeight: 170);
      final body = find.text(text);
      final top = tester.getTopLeft(body).dy;
      await tester.tap(find.text('Voir plus'));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(body).dy, closeTo(top, 1));
      await tester.tap(find.text('Voir moins'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 110));
      expect(tester.getTopLeft(body).dy, closeTo(top, 1));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(body).dy, closeTo(top, 1));
    },
  );

  testWidgets('le début du premier message du fil reste visible', (
    tester,
  ) async {
    final text = lines(40);
    await pumpThread(tester, text);
    await tester.tap(find.text('Voir plus'));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text(text)).dy, inInclusiveRange(0, 600));
    final scroll = tester.state<ScrollableState>(find.byType(Scrollable));
    expect(scroll.position.pixels, scroll.position.maxScrollExtent);
  });

  testWidgets('le menu contextuel garde un aperçu sans bouton inactif', (
    tester,
  ) async {
    final text = lines(7);
    await pumpThread(tester, text, isPreview: true);
    expect(tester.widget<Text>(find.text(text)).maxLines, 6);
    expect(find.text('Voir plus'), findsNothing);
    expect(find.text('12:35'), findsOneWidget);
  });

  testWidgets('le repli dépend de la largeur et de la taille du texte reçu', (
    tester,
  ) async {
    final text = 'Bonjour ' * 10;
    await pumpThread(tester, text, mine: false, width: 780);
    expect(find.text('Voir plus'), findsNothing);
    await pumpThread(tester, text, mine: false, width: 320, scale: 1.8);
    expect(find.text('Voir plus'), findsOneWidget);
    expect(
      tester
          .getRect(find.text('Voir plus'))
          .overlaps(tester.getRect(find.text('12:35'))),
      isFalse,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('le dépliage reste propre au message, même sans heure', (
    tester,
  ) async {
    await pumpThread(tester, lines(8), time: '');
    await tester.tap(find.text('Voir plus'));
    await tester.pumpAndSettle();
    expect(find.text('Voir moins'), findsOneWidget);
    await pumpThread(tester, lines(8), time: '', id: 'm2');
    expect(find.text('Voir plus'), findsOneWidget);
  });
}
