import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supplies_chat_app/core/services/chat_link_preview_service.dart';
import 'package:supplies_chat_app/core/services/public_preview_client.dart';
import 'package:supplies_chat_app/presentation/pages/conversation_detail/widgets/chat_bubble.dart';
import 'package:supplies_chat_app/presentation/pages/conversation_detail/widgets/chat_link_preview.dart';
import 'package:supplies_chat_app/presentation/pages/conversation_detail/widgets/message_composer.dart';
import 'package:supplies_chat_app/presentation/shared/models/conversation_view_data.dart';

PreviewResponse page(String title) => PreviewResponse(
  bytes: Uint8List.fromList(utf8.encode('<title>$title</title>')),
);

Widget app(Widget child) => ProviderScope(
  child: MaterialApp(
    home: Scaffold(
      body: Align(
        alignment: Alignment.bottomCenter,
        child: SizedBox(width: 320, child: child),
      ),
    ),
  ),
);

Widget bubble(String text, {bool mine = true, bool preview = false}) =>
    ChatBubble(
      message: ChatMessageData(
        id: '1',
        text: text,
        isMine: mine,
        timeLabel: '12:42',
      ),
      isFirstOfGroup: true,
      isLastOfGroup: true,
      isPreview: preview,
    );

void main() {
  final original = chatLinkPreviewService;
  final launcher = chatLinkLauncher;

  tearDown(() {
    chatLinkPreviewService = original;
    chatLinkLauncher = launcher;
  });

  testWidgets(
    'paste, send and display reuse the first preview and preserve text',
    (tester) async {
      const text = 'See https://example.org/photo, also www.example.org/other.';
      String? sent;
      final requests = <Uri>[];
      chatLinkPreviewService = ChatLinkPreviewService(
        fetch: (uri, {required image}) async {
          requests.add(uri);
          return page('The article');
        },
      );
      await tester.pumpWidget(
        app(
          MessageComposer(
            onSend: (value) async {
              sent = value;
              return true;
            },
          ),
        ),
      );
      await tester.enterText(find.byType(TextField), text);
      await tester.pump();
      expect(requests, isEmpty);
      await tester.pump(const Duration(milliseconds: 450));
      await tester.pumpAndSettle();
      expect(
        tester.getBottomLeft(find.text('The article')).dy,
        lessThan(tester.getTopLeft(find.byType(TextField)).dy),
      );
      await tester.tap(find.byTooltip('Envoyer'));
      await tester.pumpAndSettle();
      expect(sent, text);
      expect(find.text('The article'), findsNothing);
      await tester.pumpWidget(app(bubble(sent!)));
      await tester.pumpAndSettle();
      expect(find.text('The article'), findsOneWidget);
      expect(
        tester.getBottomLeft(find.text('The article')).dy,
        lessThan(
          tester
              .getTopLeft(find.textContaining('See https', findRichText: true))
              .dy,
        ),
      );
      expect(requests.single.path, '/photo');
    },
  );

  testWidgets('edits and deletions cannot display a stale response', (
    tester,
  ) async {
    final old = Completer<PreviewResponse>();
    chatLinkPreviewService = ChatLinkPreviewService(
      fetch: (uri, {required image}) async =>
          uri.path == '/old' ? old.future : page('New page'),
    );
    await tester.pumpWidget(
      app(const MessageComposer(initialText: 'https://example.org/old')),
    );
    await tester.pump(const Duration(milliseconds: 450));
    await tester.enterText(find.byType(TextField), 'https://example.org/new');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 450));
    old.complete(page('Old page'));
    await tester.pumpAndSettle();
    expect(find.text('Old page'), findsNothing);
    expect(find.text('New page'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'No link');
    await tester.pumpAndSettle();
    expect(find.text('New page'), findsNothing);
  });

  testWidgets(
    'map is visible in the draft and incoming bubble and opens the original URL',
    (tester) async {
      const url = 'https://maps.google.com/?q=6.13,1.22';
      Uri? tapped;
      chatLinkLauncher = (uri) async {
        tapped = uri;
        return true;
      };
      chatLinkPreviewService = ChatLinkPreviewService(
        fetch: (uri, {required image}) async {
          if (image) {
            return PreviewResponse(
              bytes: base64Decode(
                'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
              ),
            );
          }
          return PreviewResponse(
            bytes: Uint8List.fromList(
              utf8.encode(
                '<meta property="og:title" content="Google Maps"><meta property="og:image" content="https://maps.google.com/maps/api/staticmap?center=6.13%2C1.22">',
              ),
            ),
          );
        },
      );
      await tester.pumpWidget(app(const MessageComposer(initialText: url)));
      await tester.pump(const Duration(milliseconds: 450));
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsOneWidget);
      await tester.pumpWidget(app(bubble('Here $url', mine: false)));
      await tester.pumpAndSettle();
      expect(find.text('Google Maps'), findsOneWidget);
      expect(find.byType(Image), findsOneWidget);
      final image = tester.getRect(find.byType(Image));
      final background = find
          .ancestor(
            of: find.byType(ChatLinkPreview),
            matching: find.byType(Container),
          )
          .first;
      final bubbleRect = tester.getRect(background);
      expect(image.height, lessThan(image.width / 2));
      expect(image.left - bubbleRect.left, inInclusiveRange(0, 4));
      expect(bubbleRect.right - image.right, inInclusiveRange(0, 4));
      expect(
        tester.getSize(find.byType(ChatLinkPreview)).height,
        lessThan(185),
      );
      await tester.tap(find.byType(Image));
      await tester.pumpAndSettle();
      expect(tapped, Uri.parse(url));
    },
  );

  testWidgets('context menu and messages without links skip downloads', (
    tester,
  ) async {
    var calls = 0;
    chatLinkPreviewService = ChatLinkPreviewService(
      fetch: (uri, {required image}) async {
        calls++;
        return page('Page');
      },
    );
    await tester.pumpWidget(app(bubble('https://example.org', preview: true)));
    await tester.pumpWidget(app(bubble('Text only')));
    await tester.pumpAndSettle();
    expect(calls, 0);
    expect(find.byType(ChatLinkPreview), findsNothing);
  });

  testWidgets(
    'sending before the preview finishes never blocks or duplicates a fetch',
    (tester) async {
      final pending = Completer<PreviewResponse>();
      var calls = 0;
      chatLinkPreviewService = ChatLinkPreviewService(
        fetch: (uri, {required image}) async {
          calls++;
          return pending.future;
        },
      );
      const text = 'https://example.org/slow';
      String? sent;
      await tester.pumpWidget(
        app(
          MessageComposer(
            initialText: text,
            onSend: (value) async {
              sent = value;
              return true;
            },
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 450));
      await tester.tap(find.byTooltip('Envoyer'));
      await tester.pump();
      expect(sent, text);
      await tester.pumpWidget(app(bubble(text)));
      pending.complete(page('Loaded'));
      await tester.pumpAndSettle();
      expect(calls, 1);
      expect(find.text('Loaded'), findsOneWidget);
    },
  );

  testWidgets('Android asks Google Maps to open the original place directly', (
    tester,
  ) async {
    const channel = MethodChannel('com.zeroonesupplies.chat/maps');
    final messenger = tester.binding.defaultBinaryMessenger;
    MethodCall? launched;
    messenger.setMockMethodCallHandler(channel, (call) async {
      launched = call;
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final uri = Uri.parse(
      'https://www.google.com/maps/place/Test/@6.13,1.22,16z',
    );
    expect(await chatLinkLauncher(uri), isTrue);
    expect(launched?.method, 'openGoogleMaps');
    expect(launched?.arguments, uri.toString());
  });

  testWidgets(
    'web images fill the preview and keep narrow margins in draft and bubble',
    (tester) async {
      const url = 'https://short.example.org/story';
      chatLinkPreviewService = ChatLinkPreviewService(
        fetch: (uri, {required image}) async {
          if (image) {
            return PreviewResponse(
              bytes: base64Decode(
                'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
              ),
            );
          }
          if (uri.host == 'short.example.org') {
            return PreviewResponse(
              redirect: Uri.parse('https://example.org/story'),
            );
          }
          return PreviewResponse(
            bytes: utf8.encode(
              '<title>Story</title><meta property="og:image" content="cover.png">',
            ),
          );
        },
      );
      for (final draft in [true, false]) {
        await tester.pumpWidget(
          app(draft ? const MessageComposer(initialText: url) : bubble(url)),
        );
        await tester.pump(const Duration(milliseconds: 450));
        await tester.pumpAndSettle();
        final preview = find.byType(ChatLinkPreview);
        final card = find
            .descendant(of: preview, matching: find.byType(InkWell))
            .first;
        final cardRect = tester.getRect(card);
        final bounds = tester.getRect(
          draft
              ? find.byType(MessageComposer)
              : find
                    .ancestor(of: preview, matching: find.byType(Container))
                    .first,
        );
        expect(cardRect.left - bounds.left, inInclusiveRange(0, 4));
        expect(bounds.right - cardRect.right, inInclusiveRange(0, 4));
        final image = tester.getRect(find.byType(Image));
        expect(image.left, cardRect.left);
        if (!draft) expect(image.width, cardRect.width);
        expect(
          tester.getTopLeft(find.text('Story')).dx -
              (draft ? image.right : cardRect.left),
          lessThanOrEqualTo(8),
        );
      }
    },
  );

  testWidgets('the recruitment page logo stays uncropped next to the title', (
    tester,
  ) async {
    const url = 'https://go.01supplies.com/recrutement-livreurs';
    chatLinkPreviewService = ChatLinkPreviewService(
      fetch: (uri, {required image}) async {
        if (image) {
          return PreviewResponse(
            bytes: base64Decode(
              'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
            ),
          );
        }
        return PreviewResponse(
          bytes: utf8.encode(
            '<head><title>Recrutement Livreurs</title></head><header><img src="/logo_sm.png" width="46" height="46"></header>',
          ),
        );
      },
    );
    for (final draft in [true, false]) {
      await tester.pumpWidget(
        app(draft ? const MessageComposer(initialText: url) : bubble(url)),
      );
      await tester.pump(const Duration(milliseconds: 450));
      await tester.pumpAndSettle();
      final image = tester.getRect(find.byType(Image));
      expect(image.width, image.height);
      expect(tester.widget<Image>(find.byType(Image)).fit, BoxFit.contain);
      expect(
        image.right,
        lessThan(tester.getTopLeft(find.text('Recrutement Livreurs')).dx),
      );
    }
  });
}
