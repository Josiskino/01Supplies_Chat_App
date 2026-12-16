import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supplies_chat_app/core/l10n/generated/app_localizations.dart';
import 'package:supplies_chat_app/presentation/pages/conversation_detail/widgets/voice_note_bubble.dart';
import 'package:supplies_chat_app/presentation/shared/models/conversation_view_data.dart';

void main() {
  const channel = MethodChannel('com.zeroonesupplies.chat/voice-transcription');
  final messages = <MethodCall>[];
  var supported = true;
  var modelInstalled = false;
  setUp(() {
    messages.clear();
    modelInstalled = false;
    supported = true;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          messages.add(call);
          return switch (call.method) {
            'available' => supported,
            'installed' => modelInstalled,
            'download' => modelInstalled = true,
            _ => 'Rendez-vous au marché.',
          };
        });
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });
  Future<void> render(
    WidgetTester tester, {
    String path = '/tmp/recording.m4a',
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('fr'),
        home: Scaffold(
          body: VoiceNoteBubble(
            messageId: 'msg',
            voice: const VoiceNoteData(
              duration: Duration(seconds: 5),
              waveform: [.5],
              source: 'https://example.org/voice',
            ),
            foreground: Colors.black,
            accent: Colors.purple,
            resolveSource: (source) async => path,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'uses the resolved local file only after a tap',
    (tester) async {
      await render(tester);
      expect(messages.map((call) => call.method), ['available']);
      await tester.tap(find.text('Transcrire'));
      await tester.pumpAndSettle();
      expect(messages.last.method, 'transcribe');
      expect(messages.last.arguments['path'], '/tmp/recording.m4a');
      expect(find.text('Rendez-vous au marché.'), findsOneWidget);
      await tester.tap(find.text('Masquer'));
      await tester.pumpAndSettle();
      expect(find.text('Rendez-vous au marché.'), findsNothing);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );
  testWidgets(
    'unavailable local speech models hide the action',
    (tester) async {
      supported = false;
      await render(tester);
      expect(find.text('Transcrire'), findsNothing);
      expect(messages.map((call) => call.method), ['available']);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );
  testWidgets(
    'never passes signed remote URLs to the speech engine',
    (tester) async {
      await render(tester, path: 'https://example.org/private');
      await tester.tap(find.text('Transcrire'));
      await tester.pumpAndSettle();
      expect(messages.map((call) => call.method), ['available', 'available']);
      expect(find.text('Rendez-vous au marché.'), findsNothing);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'Android requires explicit consent before fetching a speech model',
    (tester) async {
      await render(tester);
      await tester.tap(find.text('Transcrire'));
      await tester.pumpAndSettle();
      expect(messages.map((m) => m.method), ['available', 'installed']);
      await tester.tap(find.text('Annuler'));
      await tester.pumpAndSettle();
      expect(modelInstalled, isFalse);
      await tester.tap(find.text('Transcrire'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Télécharger'));
      await tester.pumpAndSettle();
      expect(messages.map((m) => m.method), [
        'available',
        'installed',
        'installed',
        'download',
        'transcribe',
      ]);
      expect(
        messages
            .firstWhere((m) => m.method == 'download')
            .arguments
            .containsKey('path'),
        isFalse,
      );
      expect(find.text('Rendez-vous au marché.'), findsOneWidget);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );
  testWidgets(
    'Android reuses its offline model without requesting a download',
    (tester) async {
      modelInstalled = true;
      await render(tester);
      await tester.tap(find.text('Transcrire'));
      await tester.pumpAndSettle();
      expect(messages.map((m) => m.method), [
        'available',
        'installed',
        'transcribe',
      ]);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );
}
