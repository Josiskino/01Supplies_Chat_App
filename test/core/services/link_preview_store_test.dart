import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:supplies_chat_app/core/services/chat_link_preview_service.dart';
import 'package:supplies_chat_app/core/services/link_preview_store.dart';
import 'package:supplies_chat_app/core/services/public_preview_client.dart';

void main() {
  late Directory root;
  setUp(() async => root = await Directory.systemTemp.createTemp('previews'));
  tearDown(() async => root.delete(recursive: true));

  final page = Uri.parse('https://example.org/article');

  test(
    'a preview survives in the store with its image and map point',
    () async {
      final store = LinkPreviewStore(root: () async => root);
      await store.write(
        page,
        ChatPreviewData(
          title: 'Title',
          description: 'Summary',
          image: Uint8List.fromList([1, 2, 3]),
          isLogo: true,
          mapUri: Uri.parse('https://maps.google.com/?q=6.13,1.22'),
          point: (6.13, 1.22),
        ),
      );
      final read = await LinkPreviewStore(root: () async => root).read(page);
      expect(read!.title, 'Title');
      expect(read.description, 'Summary');
      expect(read.image, [1, 2, 3]);
      expect(read.isLogo, isTrue);
      expect(read.mapUri.toString(), 'https://maps.google.com/?q=6.13,1.22');
      expect(read.point, (6.13, 1.22));
      expect(await store.read(Uri.parse('https://example.org/other')), isNull);
    },
  );

  test('an expired entry is ignored and removed', () async {
    var now = DateTime.utc(2026, 12, 22);
    final store = LinkPreviewStore(
      root: () async => root,
      ttl: const Duration(days: 1),
      clock: () => now,
    );
    await store.write(page, const ChatPreviewData(title: 'Old'));
    now = now.add(const Duration(days: 2));
    expect(await store.read(page), isNull);
    final folder = Directory('${root.path}/link_previews_v1');
    expect(folder.listSync(), isEmpty);
  });

  test('the key of a URL is stable across launches', () {
    expect(LinkPreviewStore.keyOf(page), LinkPreviewStore.keyOf(page));
    expect(
      LinkPreviewStore.keyOf(page),
      isNot(LinkPreviewStore.keyOf(Uri.parse('https://example.org/b'))),
    );
  });

  test('a preview loaded once is not fetched again after a restart', () async {
    var fetches = 0;
    Future<PreviewResponse> fetch(Uri uri, {required bool image}) async {
      fetches++;
      return PreviewResponse(
        bytes: Uint8List.fromList(
          utf8.encode(
            '<title>Stored page</title><meta name="description" '
            'content="Kept">',
          ),
        ),
      );
    }

    final first = ChatLinkPreviewService(
      fetch: fetch,
      store: LinkPreviewStore(root: () async => root),
    );
    expect((await first.load(page))!.title, 'Stored page');
    expect(fetches, 1);
    // Wait for the background write.
    await Future<void>.delayed(const Duration(milliseconds: 50));

    final restarted = ChatLinkPreviewService(
      fetch: fetch,
      store: LinkPreviewStore(root: () async => root),
    );
    expect(restarted.peek(page).isCached, isFalse);
    expect((await restarted.load(page))!.title, 'Stored page');
    expect(fetches, 1);
    // Now in memory: a bubble reads it synchronously on its first frame.
    expect(restarted.peek(page).data!.title, 'Stored page');
  });
}
