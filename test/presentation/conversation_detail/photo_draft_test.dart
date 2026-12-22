import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:image/image.dart' as image;
import 'package:supplies_chat_app/presentation/pages/conversation_detail/photo_draft/photo_export.dart';
import 'package:supplies_chat_app/core/constants/app_ui_route.dart';
import 'package:supplies_chat_app/core/utils/localization_helper.dart';
import 'package:supplies_chat_app/presentation/pages/conversation_detail/photo_draft/photo_draft_screen.dart';
import 'package:supplies_chat_app/presentation/pages/conversation_detail/photo_draft/photo_markup.dart';

void main() {
  test(
    'data saver downsizes a noisy image and scan exports a one-page PDF',
    () async {
      final folder = await Directory.systemTemp.createTemp('chat-export-test-');
      addTearDown(() => folder.delete(recursive: true));
      final random = Random(2);
      final data = Uint8List.fromList(
        List.generate(1500 * 60 * 3, (_) => random.nextInt(256)),
      );
      final source = File('${folder.path}/source.png');
      await source.writeAsBytes(
        image.encodePng(
          image.Image.fromBytes(
            width: 1500,
            height: 60,
            bytes: data.buffer,
            numChannels: 3,
          ),
        ),
      );
      final originalSize = await source.length();
      final reducedPath = await saveMarkedPhoto(
        source.path,
        const [],
        folder,
        0,
        dataSaver: true,
      );
      expect(reducedPath, endsWith('.jpg'));
      expect(await File(reducedPath).length(), lessThan(originalSize));
      final reduced = await loadDraftImage(reducedPath);
      addTearDown(reduced.dispose);
      expect(reduced.width, 1280);
      final pdf = await createScanPdf(reduced, folder);
      expect(pdf.path, endsWith('.pdf'));
      final raw = String.fromCharCodes(await pdf.readAsBytes());
      expect(raw, startsWith('%PDF-'));
      expect(raw, contains('/Count 1'));
      expect(raw, contains('%%EOF'));
      expect(await source.length(), originalSize);
    },
  );

  test('confirmed markup is rendered into the exported image pixels', () async {
    final folder = await Directory.systemTemp.createTemp('photo-markup-test-');
    addTearDown(() => folder.delete(recursive: true));
    final source = await _whitePhoto(folder);
    final original = await source.readAsBytes();

    final result = await saveMarkedPhoto(
      source.path,
      const [
        PhotoStroke(
          tool: PhotoTool.pen,
          color: ui.Color(0xFFE02020),
          width: 0.1,
          points: [ui.Offset(0.2, 0.5), ui.Offset(0.8, 0.5)],
        ),
      ],
      folder,
      0,
    );
    expect(result, isNot(source.path));
    final exportedImage = await loadDraftImage(result);
    final pixels = (await exportedImage.toByteData())!.buffer.asUint8List();
    expect(pixels.sublist((80 * 40 + 40) * 4, (80 * 40 + 40) * 4 + 4), [
      0xE0,
      0x20,
      0x20,
      0xFF,
    ]);
    exportedImage.dispose();
    expect(await source.readAsBytes(), original);
  });

  testWidgets(
    'preview cancellation returns nothing and confirmation returns the original',
    (tester) async {
      final folder = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('chat-preview-test-'),
      ))!;
      addTearDown(() => folder.delete(recursive: true));
      final source = (await tester.runAsync(() => _whitePhoto(folder)))!;
      final results = <PhotoDraftResult?>[];
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (context, _) => Scaffold(
              body: TextButton(
                onPressed: () async => results.add(
                  await context.push<PhotoDraftResult>(
                    AppUiRoute.photoDraft,
                    extra: [source.path],
                  ),
                ),
                child: const Text('Open preview'),
              ),
            ),
          ),
          GoRoute(
            path: AppUiRoute.photoDraft,
            builder: (_, state) =>
                PhotoDraftScreen(paths: state.extra! as List<String>),
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        MaterialApp.router(
          routerConfig: router,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
        ),
      );

      Future<void> open() async {
        await tester.runAsync(() async {
          await tester.tap(find.text('Open preview'));
          final send = find.ancestor(
            of: find.byIcon(Icons.send_rounded),
            matching: find.byType(IconButton),
          );
          for (var i = 0; i < 100; i++) {
            await tester.pump(const Duration(milliseconds: 50));
            if (send.evaluate().isNotEmpty &&
                tester.widget<IconButton>(send).onPressed != null) {
              return;
            }
            await Future<void>.delayed(const Duration(milliseconds: 10));
          }
          fail('Photo preview did not load.');
        });
        await tester.pumpAndSettle();
      }

      Future<void> close(Finder action) async {
        await tester.runAsync(() async {
          await tester.tap(action);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 400));
          await Future<void>.delayed(Duration.zero);
        });
        await tester.pumpAndSettle();
      }

      await open();
      expect(find.byTooltip('Photo quality'), findsOneWidget);
      expect(results, isEmpty);
      await close(find.byTooltip('Cancel'));
      expect(results, [null]);

      await open();
      // A text box can be deleted, and leaves the photo unmarked.
      await tester.tap(find.byTooltip('Edit photo'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Text'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Gate B');
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Delete text'));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNothing);
      await tester.tap(find.byTooltip('Apply edits'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Photo quality'));
      await tester.pumpAndSettle();
      expect(find.text('Data saver'), findsOneWidget);
      await tester.tap(find.text('High quality'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '  Receipt  ');
      await close(find.byTooltip('Send'));
      expect(results.last?.paths, [source.path]);
      expect(results.last?.caption, 'Receipt');
    },
  );
}

Future<File> _whitePhoto(Directory folder) async {
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder).drawColor(Colors.white, ui.BlendMode.src);
  final picture = recorder.endRecording();
  final image = await picture.toImage(80, 80);
  final png = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  picture.dispose();
  return File(
    '${folder.path}/original.png',
  ).writeAsBytes(png!.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes));
}
