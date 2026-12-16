import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:supplies_chat_app/core/utils/chat_location_message.dart';
import 'package:supplies_chat_app/presentation/widgets/chat/chat_location_widgets.dart';

const _location = ChatLocation(
  latitude: 4.051234,
  longitude: 9.767891,
  address: 'Akwa, Douala',
);

const _strings = ChatLocationDetailsStrings(
  title: 'Shared location',
  latitude: 'Latitude',
  longitude: 'Longitude',
  copy: 'Copy',
  copied: 'Copied',
  copyCoordinates: 'Copy coordinates',
  openInMaps: 'Open in Maps',
  openFailed: 'No map application',
  moreActions: 'More actions',
);

Widget _host(Widget child) => MaterialApp(
  home: Scaffold(body: Center(child: child)),
);

void main() {
  late List<String> clipboard;

  setUp(() {
    clipboard = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') {
            clipboard.add((call.arguments as Map)['text'] as String);
          }
          return null;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
    chatLocationUriLauncher = (_) async => false;
  });

  group('ChatLocationCard', () {
    testWidgets('shows the title, address, coordinates and meta', (
      tester,
    ) async {
      var taps = 0;
      var longPresses = 0;
      await tester.pumpWidget(
        _host(
          ChatLocationCard(
            location: _location,
            title: 'Position',
            textColor: Colors.black,
            metaColor: Colors.grey,
            meta: const Text('10:42'),
            onTap: () => taps++,
            onLongPress: () => longPresses++,
          ),
        ),
      );

      expect(find.text('Position'), findsOneWidget);
      expect(find.text('Akwa, Douala'), findsOneWidget);
      expect(find.text('4.051234, 9.767891'), findsOneWidget);
      expect(find.text('10:42'), findsOneWidget);
      expect(find.byType(ChatLocationMapTile), findsOneWidget);

      await tester.tap(find.byType(ChatLocationCard));
      await tester.longPress(find.byType(ChatLocationCard));
      expect(taps, 1);
      expect(longPresses, 1);
    });

    testWidgets('renders in dark mode without an address', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: const Scaffold(
            body: ChatLocationCard(
              location: ChatLocation(latitude: 1, longitude: 2),
              title: 'Position',
              textColor: Colors.white,
              metaColor: Colors.white70,
            ),
          ),
        ),
      );
      expect(find.text('1.000000, 2.000000'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('ChatLocationDetailsSheet', () {
    Future<void> openSheet(WidgetTester tester, {VoidCallback? more}) async {
      // Phone sized surface.
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        _host(
          Builder(
            builder: (context) => TextButton(
              onPressed: () => showChatLocationDetailsSheet(
                context,
                location: _location,
                strings: _strings,
                onMoreActions: more,
              ),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    testWidgets('shows latitude and longitude and copies them', (tester) async {
      await openSheet(tester);

      expect(find.text('Shared location'), findsOneWidget);
      expect(find.text('Latitude'), findsOneWidget);
      expect(find.text('4.051234'), findsOneWidget);
      expect(find.text('Longitude'), findsOneWidget);
      expect(find.text('9.767891'), findsOneWidget);

      await tester.tap(
        find.descendant(
          of: find.byKey(const ValueKey('chat-location-lat')),
          matching: find.byType(IconButton),
        ),
      );
      await tester.pump();
      expect(clipboard, ['4.051234']);
      expect(find.byIcon(Icons.check_rounded), findsOneWidget);

      await tester.tap(
        find.descendant(
          of: find.byKey(const ValueKey('chat-location-lng')),
          matching: find.byType(IconButton),
        ),
      );
      await tester.tap(find.byKey(const ValueKey('chat-location-copy-both')));
      await tester.pump();
      expect(clipboard, ['4.051234', '9.767891', '4.051234, 9.767891']);

      // The copied feedback goes away.
      await tester.pump(const Duration(seconds: 3));
      expect(find.byIcon(Icons.check_rounded), findsNothing);
    });

    testWidgets('opens Maps, falling back to the next link', (tester) async {
      final launched = <Uri>[];
      chatLocationUriLauncher = (uri) async {
        launched.add(uri);
        return launched.length > 1;
      };
      await openSheet(tester);

      await tester.tap(find.byKey(const ValueKey('chat-location-open')));
      await tester.pumpAndSettle();
      expect(launched, hasLength(2));
      expect(launched.last, _location.googleMapsUri);
      expect(find.text('No map application'), findsNothing);
    });

    testWidgets('says so when no map application opens', (tester) async {
      chatLocationUriLauncher = (_) async => throw Exception('no handler');
      await openSheet(tester);

      await tester.tap(find.byKey(const ValueKey('chat-location-open')));
      await tester.pumpAndSettle();
      expect(find.text('No map application'), findsOneWidget);
    });

    testWidgets('more actions closes the sheet then calls back', (
      tester,
    ) async {
      var more = 0;
      await openSheet(tester, more: () => more++);

      await tester.tap(find.byKey(const ValueKey('chat-location-more')));
      await tester.pumpAndSettle();
      expect(more, 1);
      expect(find.text('Shared location'), findsNothing);
    });
  });
}
