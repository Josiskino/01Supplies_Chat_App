import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supplies_chat_app/core/providers/media/received_photo_saver.dart';
import 'package:supplies_chat_app/core/services/document_file_service.dart';
import 'package:supplies_chat_app/domain/entity/messaging/message_attachment_entity.dart';
import 'package:supplies_chat_app/domain/entity/messaging/message_entity.dart';

import '../services/document_file_service_test.dart' show FakeStorage;

MessageEntity picture(
  String id, {
  String sender = 'client',
  DateTime? sentAt,
}) => MessageEntity(
  id: id,
  conversationId: 'c1',
  senderId: sender,
  content: '',
  type: MessageType.image,
  delivery: MessageDelivery.sent,
  sentAt: sentAt ?? DateTime.utc(2026, 12, 22, 12),
  attachments: ['https://cdn.test/$id.jpg?sig=1'],
  attachmentDetails: [
    MessageAttachmentEntity(
      url: 'https://cdn.test/$id.jpg?sig=1',
      mediaId: 'media-$id',
      name: '$id.jpg',
      mimeType: 'image/jpeg',
    ),
  ],
);

void main() {
  late Directory root;
  late List<String> gallery;
  late FakeStorage storage;
  Object? galleryError;
  var enabled = true;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    root = await Directory.systemTemp.createTemp('received_photos');
    gallery = [];
    storage = FakeStorage();
    galleryError = null;
    enabled = true;
  });
  tearDown(() async => root.delete(recursive: true));

  ReceivedPhotoSaver saver({bool isDesktop = false}) => ReceivedPhotoSaver(
    files: DocumentFileService(
      isDesktop: isDesktop,
      dio: Dio()..httpClientAdapter = storage,
      cacheRoot: () async => root,
      gallery: (path, {isVideo = false}) async {
        if (galleryError case final error?) throw error;
        gallery.add(path.split(Platform.pathSeparator).last);
      },
    ),
    enabled: () => enabled,
    clock: () => DateTime.utc(2026, 12, 22, 10),
  );

  test('a received picture goes to the gallery once', () async {
    final photos = saver();
    await photos.consider([picture('a')], owner: 'me');
    await photos.consider([picture('a')], owner: 'me');
    expect(gallery, ['a.jpg']);

    // Remembered across launches.
    await saver().consider([picture('a')], owner: 'me');
    expect(gallery, ['a.jpg']);
  });

  test(
    'own pictures and history from before the feature are left alone',
    () async {
      await saver().consider([
        picture('mine', sender: 'me'),
        picture('old', sentAt: DateTime.utc(2026, 12, 1)),
      ], owner: 'me');
      expect(gallery, isEmpty);
      expect(storage.requested, isEmpty);
    },
  );

  test('a picture that could not be downloaded is tried again', () async {
    final refused = {'https://cdn.test/a.jpg?sig=1'};
    storage = FakeStorage(refused: refused);
    final photos = saver();
    await photos.consider([picture('a')], owner: 'me');
    expect(gallery, isEmpty);

    refused.clear();
    await photos.consider([picture('a')], owner: 'me');
    expect(gallery, ['a.jpg']);
  });

  test('a refused photo library stops the attempts', () async {
    galleryError = const DocumentFileException(
      DocumentFailureKind.galleryDenied,
    );
    final photos = saver();
    await photos.consider([picture('a'), picture('b')], owner: 'me');
    galleryError = null;
    await photos.consider([picture('c')], owner: 'me');
    expect(gallery, isEmpty);
  });

  test('nothing is saved when the setting is off or on desktop', () async {
    enabled = false;
    await saver().consider([picture('a')], owner: 'me');
    enabled = true;
    await saver(isDesktop: true).consider([picture('b')], owner: 'me');
    expect(gallery, isEmpty);
  });
}
