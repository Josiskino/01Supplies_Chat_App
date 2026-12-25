import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supplies_chat_app/core/services/wattisend_session.dart';
import 'package:supplies_chat_app/core/services/whatsapp_updates.dart';
import 'package:supplies_chat_app/core/utils/api_types.dart';
import 'package:supplies_chat_app/core/whatsapp/whatsapp_repository.dart';
import 'package:supplies_chat_app/core/whatsapp/whatsapp_store.dart';
import 'package:supplies_chat_app/flavors.dart';
import 'package:supplies_chat_app/presentation/pages/conversation_detail/widgets/photo_stack.dart';
import 'package:supplies_chat_app/presentation/pages/conversation_detail/widgets/sticker_message.dart';
import 'package:supplies_chat_app/presentation/pages/whatsapp/whatsapp_inbox.dart';

import 'inbox_test.dart' show FakeClient, whatsAppHost;
import 'parity_test.dart' show signedIn;
import 'repository_test.dart' show FakeSession;

/// 512 × 512, orange then animated.
final _still = base64Decode(
  'UklGRi4AAABXRUJQVlA4TCEAAAAv/8F/AAfQ0vpH/wMCgWR/7xmK6H/Gf/7zn//85z//+T8A',
);
final _moving = base64Decode(
  'UklGRqgAAABXRUJQVlA4WAoAAAACAAAA/wEA/wEAQU5JTQYAAAD/////AABBTk1GOgAAAAAAAAAAAP8BAP8BAMgAAABWUDhMIQAAAC//wX8AB9DS+kf/AwKBZH/vGYrof8Z//vOf//znP//5PwBBTk1GOgAAAAAAAAAAAP8BAP8BAMgAAABWUDhMIQAAAC//wX8AB1DAKGD/AwKBZH/vGYrof8Z//vOf//znP//5PwA=',
);

ConnectJson _json(String id, List<int> bytes) => {
  'id': id,
  'hashes': ['$id-source', sha256.convert(bytes).toString()],
  'size': bytes.length,
};

/// A session whose agent already has one favourite.
class _Session extends FakeSession {
  List<ConnectJson> shelf = [_json('one', _still)];
  int? refuseSticker;

  Future<ApiResult<ConnectJson>> _answer(ConnectJson data) async => !online
      ? const ApiError(message: 'offline')
      : refuseSticker != null
      ? ApiError(
          message: 'refused',
          statusCode: refuseSticker,
          rawData: const {
            'errors': {'code': 'STICKER_LIMIT_REACHED'},
          },
        )
      : ApiSuccess(data: data, statusCode: 200);

  @override
  Future<ApiResult<ConnectJson>> stickers() => _answer({'items': shelf});

  @override
  Future<ApiResult<ConnectJson>> keepSticker(String thread, String message) {
    calls.add('keep:$thread:$message');
    return _answer(_json('two', _moving));
  }

  @override
  Future<ApiResult<ConnectJson>> removeSticker(String id) {
    calls.add('remove:$id');
    return _answer({'items': const <Object>[]});
  }

  @override
  Future<bool> downloadSticker(String id, String target) async {
    if (!online) return false;
    calls.add('sticker:$id');
    await File(target).writeAsBytes(id == 'one' ? _still : _moving);
    return true;
  }
}

/// A customer who sent a sticker, and the shelf of the agent.
class _Client extends FakeClient {
  _Client() {
    writable = mine = true;
  }

  final kept = <String>[];
  List<ConnectJson> shelf = [_json('one', _still)];

  @override
  Future<ApiResult<ConnectJson>> respond(
    String path,
    String method,
    dynamic data,
  ) async {
    if (path.contains('/stickers')) {
      if (method == 'POST') {
        kept.add(path.split('/').last);
        return ApiSuccess(data: _json('two', _moving), statusCode: 200);
      }
      if (method == 'DELETE') shelf = const [];
      return ApiSuccess(data: {'items': shelf}, statusCode: 200);
    }
    final answer = await super.respond(path, method, data);
    if (method != 'GET' || !path.endsWith('/messages')) return answer;
    ConnectJson sticker(String id, int minute, String direction) => {
      'id': id,
      'direction': direction,
      'type': 'sticker',
      'text': null,
      'status': 'read',
      'at': '2026-12-20T12:0$minute:00Z',
      'media': {'ready': true, 'mime_type': 'image/webp', 'size': 176},
    };
    return ApiSuccess(
      statusCode: 200,
      data: {
        ...answer.data!,
        'items': [
          sticker('mine', 2, 'outbound'),
          sticker('theirs', 1, 'inbound'),
          {
            'id': 'hello',
            'direction': 'inbound',
            'type': 'text',
            'text': 'Bien reçu, merci !',
            'at': '2026-12-20T12:00:00Z',
          },
        ],
      },
    );
  }
}

void main() {
  FlavorConfig.flavor = Flavor.development;
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    root = Directory.systemTemp.createTempSync('stickers');
  });
  tearDown(() => root.deleteSync(recursive: true));

  group('favourites', () {
    late _Session session;
    late WhatsAppUpdates updates;
    final open = <WhatsAppRepository>[];

    WhatsAppRepository start() {
      final repository = WhatsAppRepository(
        owner: 'agent',
        store: WhatsAppStore(root: () async => root),
        updates: updates,
        session: () => session,
        reconnect: () {},
      );
      open.add(repository);
      return repository;
    }

    Future<void> settle() =>
        Future<void>.delayed(const Duration(milliseconds: 300));

    setUp(() {
      session = _Session();
      updates = WhatsAppUpdates();
    });
    tearDown(() async {
      for (final repository in open) {
        repository.dispose();
      }
      open.clear();
      await settle();
      await updates.changes.close();
    });

    test('they follow the agent and open without a network', () async {
      final stickers = start().stickers;
      await stickers.load();
      expect(stickers.items.single.id, 'one');
      expect(
        File(stickers.file(stickers.items.single)!).readAsBytesSync(),
        _still,
      );
      expect(await stickers.keep('a', 'received'), isNull);
      await settle();
      expect(session.calls, contains('keep:a:received'));
      expect([for (final item in stickers.items) item.id], ['two', 'one']);

      // The sticker a customer sent is recognised by its file.
      final received = File('${root.path}/received.webp')
        ..writeAsBytesSync(_moving);
      expect((await stickers.find(received.path))?.id, 'two');

      session.online = false;
      final again = start().stickers;
      await again.load();
      expect([for (final item in again.items) item.id], ['two', 'one']);
      expect(again.failed, isTrue);
      expect(again.file(again.items.last), isNotNull);
      expect(await again.remove(again.items.first), contains('Connexion'));

      session.online = true;
      expect(await again.remove(again.items.first), isNull);
      expect(again.items.single.id, 'one');
      expect(await again.find(received.path), isNull);
    });

    test('a full shelf says so, and nothing stays without access', () async {
      final repository = start();
      final stickers = repository.stickers;
      await stickers.load();
      session.refuseSticker = 422;
      expect(await stickers.keep('a', 'received'), contains('200 stickers'));

      stickers.forget();
      expect(stickers.items, isEmpty);
    });

    test('a favourite leaves without being uploaded again', () async {
      final repository = start()
        ..accessChanged(const AsyncData({'read', 'send'}));
      await repository.stickers.load();
      await settle();
      final sticker = repository.stickers.items.single;
      await repository.send(
        'a',
        type: 'sticker',
        path: repository.stickers.file(sticker),
        filename: 'sticker.webp',
        assetId: sticker.id,
      );
      await settle();
      expect(session.calls.where((c) => c.startsWith('upload')), isEmpty);
      expect(session.sent.last['attachment'], {
        'type': 'sticker',
        'asset_id': 'one',
      });
      // The favourite is still there, the message has its own copy.
      expect(File(repository.stickers.file(sticker)!).existsSync(), isTrue);
    });
  });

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

  testWidgets('a received sticker is kept, and a favourite is sent', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);

    // Files already on the device.
    final folder =
        '${root.path}/whatsapp_v1/${base64Url.encode('agent'.codeUnits)}';
    for (final (path, bytes) in [
      ('media/theirs.webp', _moving),
      ('media/mine.webp', _still),
      ('stickers/one.webp', _still),
      ('stickers/index.json', utf8.encode(jsonEncode([_json('one', _still)]))),
    ]) {
      File('$folder/$path')
        ..createSync(recursive: true)
        ..writeAsBytesSync(bytes);
    }
    final client = _Client();
    final store = WhatsAppStore(root: () async => root);
    await tester.runAsync(() => store.load('agent'));
    final container = signedIn(client, store: store);

    // Files are read for real, outside of the test clock.
    Future<void> settle() async {
      for (var i = 0; i < 12; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await tester.pumpWidget(
      whatsAppHost(container, const WhatsAppThread(thread: 'a', name: 'Afi')),
    );
    await settle();
    await shot(tester, 'sticker_thread');
    expect(find.byType(StickerMessage), findsNWidgets(2));
    expect(find.byType(PhotoStack), findsNothing);

    await tester.tap(find.byType(StickerMessage).last);
    await tester.pump(const Duration(milliseconds: 400));
    await settle();
    await shot(tester, 'sticker_card');
    await tester.tap(find.text('Ajouter aux favoris'));
    await settle();
    expect(client.kept, ['theirs']);
    expect(find.text('Sticker ajouté aux favoris.'), findsOneWidget);

    // Its own sticker is recognised as a favourite.
    await tester.tap(find.byType(StickerMessage).first);
    await tester.pump(const Duration(milliseconds: 400));
    await settle();
    expect(find.text('Retirer des favoris'), findsOneWidget);
    await tester.tapAt(const Offset(200, 60));
    await settle();

    // The confirmation leaves the message field.
    await tester.pump(const Duration(seconds: 5));
    await settle();
    // The keyboard is up: the panel takes its place, and the field stays put.
    final field = find.byType(TextField);
    await tester.tap(field);
    tester.view.viewInsets = const FakeViewPadding(bottom: 320);
    await settle();
    final written = tester.getRect(field);
    expect(written.bottom, lessThan(915 - 320));
    await tester.tap(find.byTooltip('Emojis et stickers'));
    for (final left in [320.0, 200.0, 80.0, 0.0]) {
      tester.view.viewInsets = FakeViewPadding(bottom: left);
      await tester.pump(const Duration(milliseconds: 30));
      expect(tester.getRect(field).top, closeTo(written.top, 1));
    }
    await settle();
    await shot(tester, 'sticker_panel');
    expect(find.text('Créer un\nsticker'), findsOneWidget);
    await tester.tap(find.byTooltip('Emojis'));
    await settle();
    await shot(tester, 'emoji_panel');
    await tester.tap(find.byTooltip('Stickers'));
    await settle();
    await tester.tap(find.byKey(const ValueKey('one')));
    await settle();
    expect(client.uploads, isEmpty);
    expect(client.sent.last['attachment'], {
      'type': 'sticker',
      'asset_id': 'one',
    });

    // The panel stays for another one, until the keyboard comes back.
    expect(find.byKey(const ValueKey('one')), findsOneWidget);
    await tester.tap(find.byTooltip('Clavier'));
    for (final height in [90.0, 210.0, 320.0]) {
      tester.view.viewInsets = FakeViewPadding(bottom: height);
      await tester.pump(const Duration(milliseconds: 30));
      expect(tester.getRect(field).top, closeTo(written.top, 1));
    }
    await settle();
    expect(find.byTooltip('Emojis et stickers'), findsOneWidget);
    expect(find.byKey(const ValueKey('one')), findsNothing);

    // The back button closes the panel, not the conversation.
    tester.view.viewInsets = FakeViewPadding.zero;
    await tester.tap(find.byTooltip('Emojis et stickers'));
    await settle();
    expect(find.byKey(const ValueKey('one')), findsOneWidget);
    await tester.binding.handlePopRoute();
    await settle();
    expect(find.byKey(const ValueKey('one')), findsNothing);
    expect(field, findsOneWidget);
    container.dispose();
    await settle();
  });
}
