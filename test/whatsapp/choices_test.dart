import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supplies_chat_app/core/utils/api_types.dart';
import 'package:supplies_chat_app/core/utils/chat_formatting.dart';
import 'package:supplies_chat_app/flavors.dart';
import 'package:supplies_chat_app/presentation/pages/conversation_detail/widgets/chat_link_preview.dart';
import 'package:supplies_chat_app/presentation/pages/conversation_detail/widgets/message_choices.dart';
import 'package:supplies_chat_app/presentation/pages/conversations/conversations_screen.dart';
import 'package:supplies_chat_app/presentation/pages/whatsapp/whatsapp_inbox.dart';
import 'package:supplies_chat_app/presentation/widgets/inbox/inbox_avatar.dart';
import 'package:supplies_chat_app/presentation/widgets/inbox/inbox_conversation_tile.dart';

import 'inbox_test.dart' show FakeClient, whatsAppHost;
import 'parity_test.dart' show signedIn;

Map<String, dynamic> _choices(
  String kind, {
  String? header,
  String? footer,
  String? button,
  String? url,
  List<String> buttons = const [],
  List<Map<String, dynamic>> sections = const [],
}) => {
  'kind': kind,
  'header': header,
  'footer': footer,
  'button': button,
  'url': url,
  'buttons': buttons,
  'sections': sections,
  'products': 0,
};

/// A delivery ordered from the assistant.
class Ordering extends FakeClient {
  Ordering() {
    writable = true;
  }

  @override
  Future<ApiResult<Map<String, dynamic>>> respond(
    String path,
    String method,
    dynamic data,
  ) async {
    final answer = await super.respond(path, method, data);
    if (method != 'GET' || answer.data == null) return answer;
    if (path.endsWith('/conversations')) {
      return ApiSuccess(
        statusCode: 200,
        data: {
          'items': [
            // Not const: the inbox writes in the rows it receives.
            Map<String, dynamic>.of({
              'id': 'a',
              'name': 'Afi Mensah',
              'unread': 0,
              'preview':
                  'Avec plaisir. Cette livraison concerne-t-elle *une seule '
                  'personne* ou *plusieurs destinataires* ?\nDites-nous.',
              'last_at': '2026-12-20T12:00:00Z',
            }),
            Map<String, dynamic>.of({
              'id': 'k',
              'name': 'Kossi Doe',
              'unread': 0,
              'preview': 'Bien sûr.',
              'last_at': '2026-12-20T11:00:00Z',
            }),
          ],
        },
      );
    }
    if (!path.endsWith('/messages')) return answer;
    Map<String, dynamic> row(
      String id,
      int minute,
      String text, {
      bool inbound = false,
      Map<String, dynamic>? interactive,
      String? to,
    }) => {
      'id': id,
      'direction': inbound ? 'inbound' : 'outbound',
      'type': interactive == null ? 'text' : 'interactive',
      'author': inbound ? 'customer' : 'ai',
      'text': text,
      'status': 'read',
      'reply_to': to,
      'interactive': ?interactive,
      'at': '2026-12-20T12:${minute.toString().padLeft(2, '0')}:00Z',
    };
    return ApiSuccess(
      statusCode: 200,
      data: {
        ...answer.data!,
        'items': [
          row(
            'track',
            6,
            'Votre livraison *01DEL-TEST* est en route.',
            interactive: _choices(
              'cta_url',
              button: 'Suivre le livreur',
              url: 'https://example.org/track',
            ),
          ),
          row(
            'zone',
            5,
            'Dans quel quartier ?',
            interactive: _choices(
              'list',
              header: 'Zones desservies',
              footer: 'Lomé et environs',
              button: 'Choisir un quartier',
              sections: [
                {
                  'title': 'Nord',
                  'rows': [
                    {'title': 'Agoè', 'description': 'Environ 30 min'},
                    {'title': 'Adidogomé', 'description': null},
                  ],
                },
              ],
            ),
          ),
          row(
            'where',
            4,
            'Où devons-nous récupérer le colis ?',
            interactive: _choices('location_request'),
          ),
          row('one', 3, 'Une personne', inbound: true, to: 'who'),
          row(
            'who',
            2,
            'Avec plaisir. Cette livraison concerne-t-elle *une seule '
                'personne* ou *plusieurs destinataires* ? Si nous devons '
                'récupérer des articles à plusieurs endroits, choisissez '
                '*Plusieurs retraits*.',
            interactive: _choices(
              'buttons',
              buttons: [
                'Une personne',
                'Plusieurs personnes',
                'Plusieurs retraits',
              ],
            ),
          ),
        ],
      },
    );
  }
}

void main() {
  FlavorConfig.flavor = Flavor.development;
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<ProviderContainer> open(
    WidgetTester tester,
    FakeClient client,
    Widget home,
  ) async {
    tester.view.physicalSize = const Size(412, 1180);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final container = signedIn(client);
    await tester.pumpWidget(whatsAppHost(container, home));
    await tester.pumpAndSettle();
    return container;
  }

  /// `--dart-define=SHOTS=folder` keeps a picture of what is tested.
  Future<void> shot(WidgetTester tester, String name) async {
    const folder = String.fromEnvironment('SHOTS');
    if (folder.isEmpty) return;
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('$folder/$name.png'),
    );
  }

  setUpAll(() async {
    const fonts = String.fromEnvironment('FONTS');
    if (fonts.isEmpty) return;
    for (final (family, files) in [
      ('Roboto', ['Roboto-Regular', 'Roboto-Medium', 'Roboto-Bold']),
      ('SFPro', ['Roboto-Regular', 'Roboto-Medium', 'Roboto-Bold']),
      ('MaterialIcons', ['MaterialIcons-Regular']),
    ]) {
      final loader = FontLoader(family);
      for (final file in files) {
        final path = File('$fonts/$file.ttf').existsSync()
            ? '$fonts/$file.ttf'
            : '$fonts/$file.otf';
        loader.addFont(
          File(path).readAsBytes().then((b) => ByteData.sublistView(b)),
        );
      }
      await loader.load();
    }
  });

  testWidgets('the team sees the buttons, link and list of the customer', (
    tester,
  ) async {
    Uri? opened;
    final launcher = chatLinkLauncher;
    chatLinkLauncher = (uri) async {
      opened = uri;
      return true;
    };
    addTearDown(() => chatLinkLauncher = launcher);
    await open(
      tester,
      Ordering(),
      const WhatsAppThread(thread: 'a', name: 'Afi Mensah'),
    );
    await shot(tester, 'choices');
    expect(find.byType(MessageChoices), findsNWidgets(4));
    expect(find.text('Plusieurs personnes'), findsOneWidget);
    expect(find.text('Envoyer la localisation'), findsOneWidget);
    expect(find.text('Zones desservies'), findsOneWidget);
    expect(find.text('Lomé et environs'), findsOneWidget);
    // The question is not cut above its buttons.
    expect(find.text('Voir plus'), findsNothing);

    await tester.tap(find.text('Suivre le livreur'));
    // A second tap could still make it a reaction.
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(opened, Uri.parse('https://example.org/track'));

    await tester.tap(find.text('Choisir un quartier'));
    // A second tap could still make it a reaction.
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    await shot(tester, 'list');
    expect(find.text('Agoè'), findsOneWidget);
    expect(find.text('Environ 30 min'), findsOneWidget);
  });

  testWidgets('a preview is one line, centred with the name on the avatar', (
    tester,
  ) async {
    await open(tester, Ordering(), const ConversationsScreen());
    await shot(tester, 'inbox');
    expect(find.textContaining('*'), findsNothing);
    final tiles = find.byType(InboxConversationTile);
    expect(tiles, findsNWidgets(2));
    expect(tester.getSize(tiles.at(0)), tester.getSize(tiles.at(1)));
    double middle(Finder finder) => tester.getCenter(finder).dy;
    final short = tiles.at(1);
    // However long the message, and whatever its line breaks.
    final long = find.textContaining('Avec plaisir.', findRichText: true);
    final little = find.text('Bien sûr.', findRichText: true);
    expect(tester.getSize(long).height, tester.getSize(little).height);
    expect(
      tester.getTopLeft(find.text('Afi Mensah')).dy -
          tester.getTopLeft(tiles.at(0)).dy,
      tester.getTopLeft(find.text('Kossi Doe')).dy -
          tester.getTopLeft(short).dy,
    );
    final block =
        (tester.getTopLeft(find.text('Kossi Doe')).dy +
            tester
                .getBottomLeft(find.text('Bien sûr.', findRichText: true))
                .dy) /
        2;
    final avatar = find.descendant(
      of: short,
      matching: find.byType(InboxAvatar),
    );
    expect(block, closeTo(middle(avatar), 3));
  });

  testWidgets('a closed window says why the files are grey', (tester) async {
    final client = Ordering()
      ..mine = true
      ..window = false;
    await open(
      tester,
      client,
      const WhatsAppThread(thread: 'a', name: 'Afi Mensah'),
    );
    await tester.tap(find.byTooltip('Ajouter une pièce jointe'));
    await tester.pumpAndSettle();
    await shot(tester, 'closed');
    expect(find.textContaining('modèle approuvé.'), findsWidgets);
    expect(find.text('Modèle'), findsOneWidget);
    expect(find.text('Position en direct'), findsNothing);
  });

  test('markers disappear where they cannot be styled', () {
    expect(
      ChatFormatting.plain('Ce sera *500 F CFA*, _merci_ 3*4*5'),
      'Ce sera 500 F CFA, merci 3*4*5',
    );
  });
}
