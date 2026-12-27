import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supplies_chat_app/core/l10n/generated/app_localizations.dart';
import 'package:supplies_chat_app/core/providers/directory/directory_provider.dart';
import 'package:supplies_chat_app/core/providers/directory/shareable_contacts_provider.dart';
import 'package:supplies_chat_app/core/utils/chat_contact_message.dart';
import 'package:supplies_chat_app/domain/entity/directory/contact_directory.dart';
import 'package:supplies_chat_app/domain/entity/directory/directory_contact_entity.dart';
import 'package:supplies_chat_app/presentation/desktop/widgets/presence_avatar.dart';
import 'package:supplies_chat_app/presentation/pages/conversation_detail/widgets/chat_bubble.dart';
import 'package:supplies_chat_app/presentation/pages/conversation_detail/widgets/contact_picker.dart';
import 'package:supplies_chat_app/presentation/shared/models/conversation_view_data.dart';
import 'package:supplies_chat_app/presentation/widgets/chat/chat_contact_card.dart';
import 'package:supplies_chat_app/presentation/widgets/contacts/alphabet_index.dart';

class _Sources extends DirectorySources {
  @override
  DirectorySourcesState build() => DirectorySourcesState.empty;
  @override
  Future<void> refresh() async {}
}

class _Accounts extends DirectoryAccountsNotifier {
  @override
  Future<DirectoryAccounts> build() async => const DirectoryAccounts();
  @override
  void refreshIfStale() {}
}

final _contacts = ContactDirectory.alphabetical([
  for (final letter in 'ABCDEFGHIJKLM'.split(''))
    for (var i = 0; i < 4; i++)
      DirectoryContactEntity(
        key: '$letter$i',
        name: '$letter-contact $i',
        kinds: const {ContactKind.client},
        phones: ['9000${letter.codeUnitAt(0)}$i$i'],
      ),
  const DirectoryContactEntity(
    key: 'zita',
    name: 'Zita',
    kinds: {ContactKind.driver, ContactKind.wattisend},
    phones: ['90112233', '91112233'],
  ),
  const DirectoryContactEntity(
    key: 'nameless',
    name: '',
    kinds: {ContactKind.wattisend},
    phones: ['+22892112233'],
  ),
]);

Future<List<ChatContact?>> _open(WidgetTester tester) async {
  tester.view.physicalSize = const Size(390, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final picked = <ChatContact?>[];
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        directorySourcesProvider.overrideWith(_Sources.new),
        directoryAccountsProvider.overrideWith(_Accounts.new),
        shareableContactsProvider.overrideWithValue(
          ContactDirectoryView(contacts: _contacts),
        ),
      ],
      child: MaterialApp(
        locale: const Locale('fr'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async =>
                  picked.add(await showContactPicker(context)),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return picked;
}

void main() {
  testWidgets('one row per person: avatar, number and tag', (tester) async {
    await _open(tester);
    expect(find.byKey(const ValueKey('contact-section-A')), findsOneWidget);
    final row = find.ancestor(
      of: find.text('A-contact 0'),
      matching: find.byType(InkWell),
    );
    for (final part in [
      find.byType(PresenceAvatar),
      find.text(ChatContact.phoneLabel('90006500')),
      find.text('Client'),
    ]) {
      expect(find.descendant(of: row, matching: part), findsOneWidget);
    }
  });

  testWidgets('a letter leads to its section, an empty one to the next', (
    tester,
  ) async {
    await _open(tester);
    Finder letter(String value) => find.descendant(
      of: find.byType(AlphabetIndex),
      matching: find.text(value),
    );
    double top(String section) =>
        tester.getTopLeft(find.byKey(ValueKey('contact-section-$section'))).dy;
    final first = top('A');

    await tester.tap(letter('G'));
    await tester.pumpAndSettle();
    expect(top('G'), moreOrLessEquals(first, epsilon: 1));
    expect(find.text('G-contact 0'), findsOneWidget);
    expect(find.text('A-contact 0'), findsNothing);

    await tester.tap(letter('Q'));
    await tester.pumpAndSettle();
    expect(find.text('Zita'), findsOneWidget);
    // Someone without a name is last, under their number.
    expect(find.text('+228 92 11 22 33'), findsOneWidget);

    // Sliding over the letters follows the finger.
    final gesture = await tester.startGesture(tester.getCenter(letter('M')));
    await gesture.moveTo(tester.getCenter(letter('H')));
    await gesture.moveTo(tester.getCenter(letter('C')));
    await tester.pump();
    expect(find.text('C-contact 0'), findsOneWidget);
    await gesture.up();
    await tester.pumpAndSettle();
  });

  testWidgets('filters by source and searches', (tester) async {
    await _open(tester);
    await tester.tap(find.byKey(const ValueKey('contact-picker-driver')));
    await tester.pumpAndSettle();
    expect(find.text('Zita'), findsOneWidget);
    expect(find.text('A-contact 0'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('contact-picker-all')));
    await tester.enterText(find.byType(TextField), '9211');
    await tester.pumpAndSettle();
    expect(find.text('+228 92 11 22 33'), findsOneWidget);
    expect(find.text('Zita'), findsNothing);
    expect(find.byType(AlphabetIndex), findsNothing);
  });

  testWidgets('nothing leaves before the card was seen, with one number', (
    tester,
  ) async {
    final picked = await _open(tester);
    await tester.enterText(find.byType(TextField), 'zita');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Zita'));
    await tester.pumpAndSettle();
    expect(picked, isEmpty);
    await tester.tap(find.text('+228 91 11 22 33'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Envoyer'));
    await tester.pumpAndSettle();
    expect(picked, [
      const ChatContact(name: 'Zita', phones: ['+228 91 11 22 33']),
    ]);
    expect(find.byType(ContactPicker), findsNothing);
  });

  for (final mine in [true, false]) {
    testWidgets('a contact is a card in the thread (mine: $mine)', (
      tester,
    ) async {
      final actions = <(String, ChatContactAction)>[];
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('fr'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: ChatBubble(
              message: ChatMessageData(
                id: 'm',
                text: '👤 Afi Mensah\n+22890112233',
                timeLabel: '10:12',
                isMine: mine,
              ),
              isFirstOfGroup: true,
              isLastOfGroup: true,
              onContact: (contact, action) =>
                  actions.add((contact.name, action)),
            ),
          ),
        ),
      );
      expect(find.text('Afi Mensah'), findsOneWidget);
      expect(find.text('+228 90 11 22 33'), findsOneWidget);
      expect(find.textContaining('👤'), findsNothing);
      await tester.tap(find.text('Message'));
      await tester.tap(find.text('Appeler'));
      expect(actions, [
        ('Afi Mensah', ChatContactAction.message),
        ('Afi Mensah', ChatContactAction.call),
      ]);
    });
  }
}
