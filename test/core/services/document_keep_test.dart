import 'dart:io';
import 'dart:ui' show Rect;

import 'package:flutter_test/flutter_test.dart';
import 'package:supplies_chat_app/core/services/document_file_service.dart';

void main() {
  late Directory root;
  late File file;
  setUp(() async {
    root = await Directory.systemTemp.createTemp('keep');
    file = await File('${root.path}/photo.jpg').writeAsBytes([1, 2, 3]);
  });
  tearDown(() async => root.delete(recursive: true));

  test('on mobile a picture or a video goes to the photo library', () async {
    final saved = <(String, bool)>[];
    final service = DocumentFileService(
      isDesktop: false,
      gallery: (path, {isVideo = false}) async => saved.add((path, isVideo)),
      share: (_, {required name, mimeType, origin}) async =>
          fail('pictures are not shared'),
    );
    expect(
      await service.keep(file, name: 'photo.jpg', mimeType: 'image/jpeg'),
      KeptFile.savedToGallery,
    );
    expect(
      await service.keep(file, name: 'clip.mp4', mimeType: 'video/mp4'),
      KeptFile.savedToGallery,
    );
    expect(saved, [(file.path, false), (file.path, true)]);
  });

  test('on mobile a document opens the share sheet', () async {
    final shared = <(String, String, Rect?)>[];
    var accept = true;
    final service = DocumentFileService(
      isDesktop: false,
      gallery: (_, {isVideo = false}) async => fail('not a picture'),
      share: (path, {required name, mimeType, origin}) async {
        shared.add((path, name, origin));
        return accept;
      },
    );
    const origin = Rect.fromLTWH(0, 0, 10, 10);
    expect(
      await service.keep(
        file,
        name: 'facture.pdf',
        mimeType: 'application/pdf',
        origin: origin,
      ),
      KeptFile.shared,
    );
    accept = false;
    expect(await service.keep(file, name: 'facture.pdf'), KeptFile.cancelled);
    expect(shared.first, (file.path, 'facture.pdf', origin));
  });

  test('a refused photo library access is reported as such', () async {
    final service = DocumentFileService(
      isDesktop: false,
      gallery: (_, {isVideo = false}) async =>
          throw const DocumentFileException(DocumentFailureKind.galleryDenied),
    );
    await expectLater(
      service.keep(file, name: 'photo.jpg', mimeType: 'image/jpeg'),
      throwsA(
        isA<DocumentFileException>().having(
          (e) => e.kind,
          'kind',
          DocumentFailureKind.galleryDenied,
        ),
      ),
    );
  });
}
