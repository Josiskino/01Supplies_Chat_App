import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supplies_chat_app/core/services/whatsapp_updates.dart';
import 'package:supplies_chat_app/core/utils/api_types.dart';
import 'package:supplies_chat_app/flavors.dart';
import 'package:supplies_chat_app/presentation/pages/conversation_detail/widgets/message_composer.dart';
import 'package:supplies_chat_app/presentation/pages/whatsapp/whatsapp_inbox.dart';

import 'inbox_test.dart' show FakeClient, whatsAppHost;
import 'parity_test.dart' show signedIn;

/// The server decides who holds the conversation; the web changes it too.
class SharedConversation extends FakeClient {
  Map<String, dynamic> now = waiting;

  static const waiting = {
    'state': 'waiting_human',
    'mine': false,
    'can_reply': true,
    'holder': {'kind': 'waiting', 'name': null},
    'can_take_over': true,
    'can_resume': true,
  };
  static const assistant = {
    'state': 'bot',
    'mine': false,
    'can_reply': true,
    'holder': {'kind': 'assistant', 'name': null},
    'can_take_over': true,
    'can_resume': false,
  };
  static const mineNow = {
    'state': 'human',
    'mine': true,
    'can_reply': true,
    'holder': {'kind': 'me', 'name': null},
    'can_take_over': false,
    'can_resume': true,
  };
  static const web = {
    'state': 'human',
    'mine': false,
    'can_reply': false,
    'holder': {'kind': 'member', 'name': 'Rémi'},
    'can_take_over': true,
    'can_resume': false,
  };

  /// Holds the reading that follows an action, as a slow network does.
  Completer<void>? slow;

  @override
  Future<ApiResult<Map<String, dynamic>>> respond(
    String path,
    String method,
    dynamic data,
  ) async {
    if (method == 'POST' && data is Map) {
      if (data['operation'] == 'takeover') now = mineNow;
      if (data['operation'] == 'resume') now = assistant;
    }
    final result = await super.respond(path, method, data);
    if (method != 'GET' || !path.endsWith('/messages')) return result;
    if (slow case final slow?) await slow.future;
    return ApiSuccess(data: {...result.data!, ...now}, statusCode: 200);
  }
}

void main() {
  FlavorConfig.flavor = Flavor.development;
  setUp(() => SharedPreferences.setMockInitialValues({}));

  /// `--dart-define=SHOTS=folder` keeps a picture of what is tested.
  Future<void> shot(String name) async {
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
        final ttf = File('$fonts/$file.ttf');
        final path = ttf.existsSync() ? ttf.path : '$fonts/$file.otf';
        loader.addFont(
          File(path).readAsBytes().then((b) => ByteData.sublistView(b)),
        );
      }
      await loader.load();
    }
  });

  Future<ProviderContainer> open(
    WidgetTester tester,
    SharedConversation client,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final container = signedIn(client);
    await tester.pumpWidget(
      whatsAppHost(
        container,
        const WhatsAppThread(thread: 'a', name: 'Afi Mensah'),
      ),
    );
    await tester.pumpAndSettle();
    return container;
  }

  Future<void> announce(WidgetTester tester, ProviderContainer container) {
    container.read(whatsappUpdatesProvider).changes.add('*');
    return tester.pumpAndSettle(const Duration(milliseconds: 50));
  }

  testWidgets('a waiting conversation says that the AI is silent', (
    tester,
  ) async {
    final client = SharedConversation();
    await open(tester, client);
    expect(find.text('Attend l’équipe'), findsOneWidget);
    expect(find.textContaining('L’IA ne répond plus'), findsOneWidget);
    expect(find.text('Prendre la main'), findsNothing);
    expect(find.text('Répondre'), findsOneWidget);

    await shot('waiting');
    // Given back without taking it first.
    await tester.tap(find.text('Rendre à l’IA'));
    await tester.pumpAndSettle();
    expect(client.sent.single['operation'], 'resume');
    expect(find.text('L’IA répond'), findsOneWidget);
    expect(find.text('Prendre la main'), findsOneWidget);
    expect(find.text('Rendre à l’IA'), findsNothing);
    await shot('assistant');
  });

  testWidgets('what the web does shows here, and the other way round', (
    tester,
  ) async {
    final client = SharedConversation()..now = SharedConversation.mineNow;
    final container = await open(tester, client);
    expect(find.byType(MessageComposer), findsOneWidget);

    client.now = SharedConversation.web;
    await announce(tester, container);
    expect(find.byType(MessageComposer), findsNothing);
    expect(find.text('Rémi a la main'), findsOneWidget);
    expect(find.text('Rémi a la main sur Wattisend.'), findsOneWidget);

    await shot('member');
    // Somebody's place is only taken once confirmed.
    await tester.tap(find.text('Prendre la relève'));
    await tester.pumpAndSettle();
    expect(find.text('Prendre la relève ?'), findsOneWidget);
    expect(client.sent, isEmpty);
    await tester.tap(find.text('Prendre la relève').last);
    await tester.pumpAndSettle();
    expect(client.sent.single['operation'], 'takeover');
    expect(client.sent.single['replace'], isTrue);
    expect(find.byType(MessageComposer), findsOneWidget);
    expect(find.text('Vous avez la main'), findsWidgets);
    await shot('mine');
  });

  testWidgets('an accepted action shows before the next reading', (
    tester,
  ) async {
    final client = SharedConversation();
    await open(tester, client);
    client.slow = Completer();
    await tester.tap(find.text('Répondre'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.byType(MessageComposer), findsOneWidget);
    client.slow!.complete();
    await tester.pumpAndSettle();
    expect(find.byType(MessageComposer), findsOneWidget);
  });
}
