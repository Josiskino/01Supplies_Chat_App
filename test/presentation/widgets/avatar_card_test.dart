import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supplies_chat_app/core/l10n/generated/app_localizations.dart';
import 'package:supplies_chat_app/presentation/widgets/profile_photo/avatar_card.dart';

void main() {
  testWidgets('the avatar card shows the name and opens the conversation', (
    tester,
  ) async {
    var opened = 0;
    var info = 0;
    var called = 0;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('fr'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showAvatarCard(
              context,
              name: 'Eddyson Bali',
              heroTag: 'inbox-avatar:c1',
              onMessage: () => opened++,
              onCall: () => called++,
              onInfo: () => info++,
            ),
            child: const Text('avatar'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('avatar'));
    await tester.pumpAndSettle();
    expect(find.text('Eddyson Bali'), findsOneWidget);

    await tester.tap(find.byTooltip('Envoyer un message'));
    await tester.pumpAndSettle();
    expect(opened, 1);
    expect(find.text('Eddyson Bali'), findsNothing);

    await tester.tap(find.text('avatar'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Infos du contact'));
    await tester.pumpAndSettle();
    expect(info, 1);

    await tester.tap(find.text('avatar'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Appel'));
    await tester.pumpAndSettle();
    expect(called, 1);
    expect(find.text('Eddyson Bali'), findsNothing);

    // Tapping outside closes the card.
    await tester.tap(find.text('avatar'));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(5, 590));
    await tester.pumpAndSettle();
    expect(find.text('Eddyson Bali'), findsNothing);
  });

  testWidgets('the avatar card hides the call button without a call', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('fr'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showAvatarCard(
              context,
              name: 'Eddyson Bali',
              heroTag: 'inbox-avatar:c1',
              onMessage: () {},
            ),
            child: const Text('avatar'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('avatar'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Appel'), findsNothing);
    expect(find.byTooltip('Envoyer un message'), findsOneWidget);
  });
}
