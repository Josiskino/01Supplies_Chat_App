import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:supplies_chat_app/core/services/chat_image_cache.dart';
import 'package:supplies_chat_app/core/storage/chat_storage.dart';

void main() {
  test('what earlier versions stored is moved to permanent storage', () async {
    final temp = await Directory.systemTemp.createTemp('legacy');
    final root = await Directory.systemTemp.createTemp('permanent');
    addTearDown(() async {
      await temp.delete(recursive: true);
      await root.delete(recursive: true);
    });
    final old = File('${temp.path}/chat_threads_v1/me/c1.json')
      ..createSync(recursive: true)
      ..writeAsStringSync('{}');

    await adoptLegacyFolder(
      root,
      'chat_threads_v1',
      legacyRoot: () async => temp,
    );

    expect(old.existsSync(), isFalse);
    expect(
      File('${root.path}/chat_threads_v1/me/c1.json').readAsStringSync(),
      '{}',
    );
    // Nothing left to move: a second call is harmless.
    await adoptLegacyFolder(
      root,
      'chat_threads_v1',
      legacyRoot: () async => temp,
    );
    expect(
      File('${root.path}/chat_threads_v1/me/c1.json').existsSync(),
      isTrue,
    );
  });

  test('a renewed photo link finds the photo already stored', () {
    const first =
        'https://cdn.example.com/media/a.jpg?X-Amz-Signature=1&X-Amz-Expires=60';
    const renewed =
        'https://cdn.example.com/media/a.jpg?X-Amz-Signature=2&X-Amz-Expires=60';
    expect(ChatImageCache.keyFor(first), ChatImageCache.keyFor(renewed));
    expect(ChatImageCache.keyFor(first), 'https://cdn.example.com/media/a.jpg');
    // A query that is not a signature still tells files apart.
    expect(
      ChatImageCache.keyFor('https://cdn.example.com/p?id=1'),
      isNot(ChatImageCache.keyFor('https://cdn.example.com/p?id=2')),
    );
  });
}
