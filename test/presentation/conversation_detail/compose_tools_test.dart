import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supplies_chat_app/core/providers/media/media_provider.dart';
import 'package:supplies_chat_app/core/services/document_file_service.dart';
import 'package:supplies_chat_app/core/l10n/generated/app_localizations.dart';
import 'package:supplies_chat_app/core/platform/app_platform.dart';
import 'package:supplies_chat_app/core/platform/platform_ui_provider.dart';
import 'package:supplies_chat_app/core/providers/directory/directory_provider.dart';
import 'package:supplies_chat_app/core/providers/directory/shareable_contacts_provider.dart';
import 'package:supplies_chat_app/domain/entity/directory/directory_contact_entity.dart';
import 'package:supplies_chat_app/domain/entity/messaging/message_attachment_entity.dart';
import 'package:supplies_chat_app/domain/entity/messaging/message_entity.dart';
import 'package:supplies_chat_app/presentation/pages/conversation_detail/forward_messages_screen.dart';
import 'package:supplies_chat_app/presentation/pages/conversation_detail/widgets/attachment_menu.dart';
import 'package:supplies_chat_app/presentation/pages/conversation_detail/widgets/message_composer.dart';

class _LocalViewer extends DocumentFileService {
  _LocalViewer() : super(isDesktop: false);
  final calls = <(String, String?)>[];

  @override
  Future<void> open(File file, {String? mimeType}) async {
    calls.add((file.path, mimeType));
  }
}

void main() {
  testWidgets('previewing a local PDF or video does not confirm its delivery', (
    tester,
  ) async {
    final viewer = _LocalViewer();
    final results = <bool?>[];
    await tester.pumpWidget(
      ProviderScope(
        overrides: [documentFileServiceProvider.overrideWithValue(viewer)],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Builder(
              builder: (context) => Column(
                children: [
                  for (final name in ['receipt.pdf', 'door.mp4', 'unsafe.exe'])
                    TextButton(
                      child: Text(name),
                      onPressed: () async {
                        results.add(
                          await showModalBottomSheet<bool>(
                            context: context,
                            builder: (_) => AttachmentConfirmation(
                              file: XFile('/local/$name'),
                              size: 512,
                              video: name.endsWith('.mp4'),
                            ),
                          ),
                        );
                      },
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    for (final name in ['receipt.pdf', 'door.mp4']) {
      await tester.tap(find.text(name));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Preview'));
      await tester.pumpAndSettle();
      expect(results.length, viewer.calls.length - 1);
      await tester.tap(find.text(name.endsWith('pdf') ? 'Cancel' : 'Send'));
      await tester.pumpAndSettle();
    }
    expect(viewer.calls, [
      ('/local/receipt.pdf', 'application/pdf'),
      ('/local/door.mp4', 'video/mp4'),
    ]);
    expect(results, [false, true]);
    await tester.tap(find.text('unsafe.exe'));
    await tester.pumpAndSettle();
    expect(find.text('Preview'), findsNothing);
    expect(find.text('Send'), findsNothing);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
  });

  Future<void> pump(WidgetTester tester, List<String> sent) async {
    // The emojis used last are read from there.
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(360, 660);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appPlatformProvider.overrideWithValue(AppPlatform.android),
          shareableContactsProvider.overrideWithValue(
            const ContactDirectoryView(
              contacts: [
                DirectoryContactEntity(
                  key: 'a',
                  name: 'Amélie',
                  phones: ['+228 90 11 11 11', '+228 90 22 22 22'],
                  email: 'other@example.test',
                ),
              ],
            ),
          ),
        ],
        child: MaterialApp(
          locale: const Locale('fr'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: MessageComposer(
                onSend: (text) async {
                  sent.add(text);
                  return true;
                },
                onSendContacts: (contacts) =>
                    sent.addAll(contacts.map((contact) => contact.encode())),
                onPickImages: (_) {},
                onPickVideo: (_) {},
                onPickDocument: (_) {},
                onShareLocation: () => sent.add('once'),
                onShareLiveLocation: () => sent.add('live'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('slash narrows localized replies and inserts an editable draft', (
    tester,
  ) async {
    final sent = <String>[];
    await pump(tester, sent);
    await tester.enterText(find.byType(TextField), '/co');
    await tester.pumpAndSettle();
    expect(find.text('/bonjour'), findsNothing);
    await tester.tap(find.text('/commande'));
    await tester.pumpAndSettle();
    expect(sent, isEmpty);
    final text = tester
        .widget<TextField>(find.byType(TextField))
        .controller!
        .text;
    expect(text, contains('numéro de commande'));
    await tester.enterText(find.byType(TextField), 'Bonjour. $text');
    await tester.tap(find.byTooltip('Envoyer'));
    await tester.pumpAndSettle();
    expect(sent, ['Bonjour. $text']);
  });
  testWidgets('formatting and emoji respect the insertion point', (
    tester,
  ) async {
    await pump(tester, []);
    await tester.enterText(find.byType(TextField), 'Avant après');
    final draft = tester.widget<TextField>(find.byType(TextField)).controller!;
    draft.selection = const TextSelection(baseOffset: 0, extentOffset: 5);
    await tester.tap(find.byTooltip('Émojis et mise en forme'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Gras'));
    await tester.pumpAndSettle();
    expect(draft.text, '*Avant* après');
    // Back to the keyboard, to go on writing.
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Gras'), findsNothing);
    draft.selection = const TextSelection.collapsed(offset: 7);
    await tester.tap(find.byTooltip('Émojis et mise en forme'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('😀'));
    await tester.pumpAndSettle();
    expect(draft.text, '*Avant*😀 après');
    // Several in a row: the panel stays.
    expect(find.byTooltip('Clavier'), findsOneWidget);
  });

  testWidgets('a contact leaves as a card and the draft stays', (tester) async {
    final sent = <String>[];
    await pump(tester, sent);
    await tester.enterText(find.byType(TextField), 'Contact : ');
    await tester.tap(find.byTooltip('Ajouter une pièce jointe'));
    await tester.pumpAndSettle();
    expect(find.text('Scanner en PDF'), findsOneWidget);
    expect(find.text('Position en direct'), findsOneWidget);
    await tester.tap(find.text('Contact'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Amélie'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('+228 90 22 22 22'));
    await tester.pumpAndSettle();
    expect(sent, isEmpty);
    await tester.tap(find.text('Envoyer'));
    await tester.pumpAndSettle();
    final draft = tester.widget<TextField>(find.byType(TextField)).controller!;
    expect(draft.text, 'Contact : ');
    expect(sent, ['👤 Amélie\n+228 90 22 22 22']);
    sent.clear();
    await tester.tap(find.byTooltip('Ajouter une pièce jointe'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Position en direct'));
    await tester.pumpAndSettle();
    expect(sent, ['live']);
  });

  test(
    'forwarding accepts available private documents, videos and voice notes only',
    () {
      bool canForward(
        MessageType type,
        String url, {
        bool unavailable = false,
        int? size,
      }) => MessageEntity(
        id: 'm',
        conversationId: 'source',
        senderId: 'author',
        content: '',
        type: type,
        delivery: MessageDelivery.sent,
        sentAt: DateTime(2026),
        attachmentDetails: [
          MessageAttachmentEntity(
            url: url,
            unavailable: unavailable,
            size: size,
          ),
        ],
      ).canForward;
      expect(
        canForward(MessageType.audio, 'https://media.example.test/voice.m4a'),
        isTrue,
      );
      expect(
        canForward(MessageType.file, 'https://media.example.test/clip.mp4'),
        isTrue,
      );
      expect(
        canForward(MessageType.file, 'https://media.example.test/receipt.pdf'),
        isTrue,
      );
      expect(canForward(MessageType.audio, '/local/voice.m4a'), isFalse);
      expect(
        canForward(
          MessageType.file,
          'https://media.example.test/clip.mp4',
          unavailable: true,
        ),
        isFalse,
      );
      expect(
        canForward(
          MessageType.file,
          'https://media.example.test/receipt.pdf',
          size: 60000000,
        ),
        isFalse,
      );
      expect(
        canForward(MessageType.file, 'https://media.example.test/script.exe'),
        isFalse,
      );
      expect(
        canForward(MessageType.audio, 'https://media.example.test/receipt.pdf'),
        isFalse,
      );
    },
  );
}
