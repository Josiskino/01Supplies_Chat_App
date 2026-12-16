import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:supplies_chat_app/core/services/chat_link_preview_service.dart';
import 'package:supplies_chat_app/core/services/public_preview_client.dart';
import 'package:supplies_chat_app/core/utils/chat_link.dart';

PreviewResponse html(String text) =>
    PreviewResponse(bytes: Uint8List.fromList(utf8.encode(text)));

void main() {
  test('link labels preserve balanced parentheses and exclude punctuation', () {
    final links = ChatLink.extract(
      'See (www.example.org/Topic_(1)), then maps.app.goo.gl/ABC!',
    ).toList();
    expect(links.first.label, 'www.example.org/Topic_(1)');
    expect(links.first.uri.toString(), 'https://www.example.org/Topic_(1)');
    expect(links.last.uri.toString(), 'https://maps.app.goo.gl/ABC');
    expect(ChatLink.extract('hello or https://').isEmpty, isTrue);
  });

  test('Maps recognizes coordinates, preferring the pin over the viewport', () {
    for (final url in [
      'https://www.google.com/maps/place/X/@5,0,12z/data=!3d6.13!4d1.22',
      'https://maps.google.com/?q=6.13%2C%201.22',
      'https://www.google.fr/maps/search/?api=1&query=6.13,1.22',
      'https://www.google.com/maps/dir/?api=1&destination=6.13,1.22',
      'https://google.com/maps/place/6.13,1.22',
      'https://www.google.com/maps/@6.13,1.22,16z',
    ]) {
      final uri = Uri.parse(url);
      expect(GoogleMapsLink.matches(uri), isTrue, reason: url);
      expect(GoogleMapsLink.point(uri), (6.13, 1.22), reason: url);
    }
    expect(
      GoogleMapsLink.point(Uri.parse('https://maps.google.com/?q=91,0')),
      isNull,
    );
    for (final host in [
      'google.com.evil.org',
      'maps.google.com.evil.org',
      'example.org',
    ]) {
      expect(GoogleMapsLink.matches(Uri.parse('https://$host/maps')), isFalse);
    }
  });

  test(
    'one request supplies both composer and bubble, including relative OG image',
    () async {
      final requests = <Uri>[];
      final service = ChatLinkPreviewService(
        fetch: (uri, {required image}) async {
          requests.add(uri);
          if (image) {
            return PreviewResponse(bytes: Uint8List.fromList([1, 2, 3]));
          }
          if (uri.path == '/a') {
            return PreviewResponse(redirect: uri.resolve('/news/index.html'));
          }
          return html('''<head><title>Fallback</title>
        <meta property="og:title" content="A &amp; B">
        <meta name="description" content="The   article">
        <meta property="og:image" content="card.jpg"></head>''');
        },
      );
      final uri = Uri.parse('https://example.org/a');
      final results = await Future.wait([service.load(uri), service.load(uri)]);
      final result = results.first!;
      expect(result.title, 'A & B');
      expect(result.description, 'The article');
      expect(result.image, [1, 2, 3]);
      expect(results.last, same(result));
      expect(await service.load(uri), same(result));
      expect(requests.map((r) => r.path), [
        '/a',
        '/news/index.html',
        '/news/card.jpg',
      ]);
    },
  );

  test('a short Maps link resolves to a centered map image', () async {
    final service = ChatLinkPreviewService(
      fetch: (uri, {required image}) async {
        if (uri.host == 'maps.app.goo.gl') {
          return PreviewResponse(
            redirect: Uri.parse(
              'https://www.google.com/maps/place/Test/@5,0,12z/data=!3d6.13!4d1.22',
            ),
          );
        }
        if (image) return PreviewResponse(bytes: Uint8List.fromList([4, 5]));
        expect(uri.path, '/maps/@6.13,1.22,16z');
        return html(
          '<meta property="og:image" content="https://maps.google.com/maps/api/staticmap?center=6.13%2C1.22">',
        );
      },
    );
    final result = await service.load(Uri.parse('https://maps.app.goo.gl/ABC'));
    expect(result!.isMap, isTrue);
    expect(
      result.mapUri.toString(),
      'https://www.google.com/maps/place/Test/@5,0,12z/data=!3d6.13!4d1.22',
    );
    expect(result.image, [4, 5]);
    expect(result.point, (6.13, 1.22));
  });

  test(
    'no metadata or network failure leaves the original link alone',
    () async {
      final service = ChatLinkPreviewService(
        fetch: (uri, {required image}) async {
          if (uri.path == '/empty') return html('<html></html>');
          throw const SocketException('offline');
        },
      );
      expect(
        await service.load(Uri.parse('https://example.org/empty')),
        isNull,
      );
      expect(
        await service.load(Uri.parse('https://example.org/offline')),
        isNull,
      );
      expect(
        (await service.load(Uri.parse('https://maps.app.goo.gl/123')))?.isMap,
        isTrue,
      );
    },
  );

  test(
    'private hosts, credentials and nonstandard ports never get fetched',
    () async {
      final requests = <Uri>[];
      final service = ChatLinkPreviewService(
        fetch: (uri, {required image}) async {
          requests.add(uri);
          return PreviewResponse(
            redirect: Uri.parse('https://127.0.0.1/private'),
          );
        },
      );
      for (final url in [
        'http://localhost/a',
        'https://user:x@host.org/',
        'https://10.2.1.1',
        'https://[::1]/',
        'https://intranet.local/',
        'https://example.org:9443/',
        'file:///a',
      ]) {
        expect(await service.load(Uri.parse(url)), isNull);
      }
      expect(await service.load(Uri.parse('https://example.org/')), isNull);
      expect(requests.single.host, 'example.org');
      for (final address in [
        '127.0.0.1',
        '169.254.169.254',
        '172.16.1.1',
        '192.168.1.1',
        '100.64.0.1',
        'fd00::1',
        'fe80::1',
        '::ffff:192.168.1.1',
      ]) {
        expect(PublicPreviewClient.isPublic(InternetAddress(address)), isFalse);
      }
      expect(PublicPreviewClient.isPublic(InternetAddress('8.8.8.8')), isTrue);
    },
  );

  test(
    'a named Maps place uses a unique location, never the default viewport',
    () async {
      final service = ChatLinkPreviewService(
        locate: (place) async =>
            place == 'Eiffel Tower' ? (48.8584, 2.2945) : null,
        fetch: (uri, {required image}) async {
          expect(uri.path, '/maps/@48.8584,2.2945,16z');
          return html('<title>Google Maps</title>');
        },
      );
      final named = await service.load(
        Uri.parse('https://www.google.com/maps/place/Eiffel+Tower/'),
      );
      expect(named?.point, (48.8584, 2.2945));
      expect(named?.title, 'Eiffel Tower');
      final unknown = await service.load(
        Uri.parse('https://maps.google.com/?q=Unresolved'),
      );
      expect(unknown?.image, isNull);
      expect(unknown?.point, isNull);
    },
  );

  test('a failed or private thumbnail preserves the title', () async {
    final service = ChatLinkPreviewService(
      fetch: (uri, {required image}) async {
        if (image) throw const SocketException('offline');
        return html(
          '<title>Title</title><meta property="og:image" content="https://images.example.org/a.png">',
        );
      },
    );
    expect(
      (await service.load(Uri.parse('https://example.org')))?.title,
      'Title',
    );
  });

  test(
    'a cross-site redirect resolves alternative images against the page base',
    () async {
      final requests = <String>[];
      final service = ChatLinkPreviewService(
        fetch: (uri, {required image}) async {
          requests.add(uri.toString());
          if (uri.host == 'short.example.org') {
            return PreviewResponse(
              redirect: Uri.parse('https://news.example.org/posts/42'),
            );
          }
          if (!image) {
            return html('''<head><base href="/assets/"><title>Story</title>
          <meta property="og:image" content="bad.jpg">
          <meta property="og:image" content="bad.jpg">
          <meta name="twitter:image" content="cover.jpg"></head>''');
          }
          if (uri.path.endsWith('bad.jpg')) {
            throw const SocketException('not found');
          }
          if (uri.path == '/assets/cover.jpg') {
            return PreviewResponse(
              redirect: Uri.parse('https://cdn.example.org/actual.jpg'),
            );
          }
          return PreviewResponse(bytes: Uint8List.fromList([42]));
        },
      );
      final result = await service.load(
        Uri.parse('https://short.example.org/abc'),
      );
      expect(result?.image, [42]);
      expect(requests, [
        'https://short.example.org/abc',
        'https://news.example.org/posts/42',
        'https://news.example.org/assets/bad.jpg',
        'https://news.example.org/assets/cover.jpg',
        'https://cdn.example.org/actual.jpg',
      ]);
    },
  );

  test(
    'collects the main illustration when a page omits Open Graph tags',
    () async {
      for (final markup in [
        '<link rel="image_src" href="cover.jpg">',
        '<meta itemprop="image" content="cover.jpg">',
        '<script type="application/ld+json">{"@type":"Article","image":{"url":"cover.jpg"}}</script>',
        '<body><header><img src="logo.png"></header><article><img width="1" height="1" src="pixel.jpg"><img data-src="cover.jpg"></article></body>',
      ]) {
        final service = ChatLinkPreviewService(
          fetch: (uri, {required image}) async {
            if (!image) {
              return html(
                '<html><head><title>Story</title></head>$markup</html>',
              );
            }
            expect(
              uri.toString(),
              'https://example.org/posts/cover.jpg',
              reason: markup,
            );
            return PreviewResponse(bytes: Uint8List.fromList([7]));
          },
        );
        final result = await service.load(
          Uri.parse('https://example.org/posts/post.html'),
        );
        expect(result?.image, [7], reason: markup);
      }
    },
  );

  test(
    'unsafe image redirects never prevent a safe alternative from loading',
    () async {
      final service = ChatLinkPreviewService(
        fetch: (uri, {required image}) async {
          if (!image) {
            return html('''<meta property="og:image" content="/blocked">
          <meta property="og:image" content="https://127.0.0.1/private">
          <meta property="og:image" content="/good">''');
          }
          expect(uri.host, 'example.org');
          if (uri.path == '/blocked') {
            return PreviewResponse(redirect: Uri.parse('http://192.168.0.1/'));
          }
          return PreviewResponse(bytes: Uint8List.fromList([8]));
        },
      );
      expect((await service.load(Uri.parse('https://example.org/')))?.image, [
        8,
      ]);
    },
  );

  test(
    'the recruitment page falls back to its brand image, after any article illustration',
    () async {
      for (final article in [false, true]) {
        final service = ChatLinkPreviewService(
          fetch: (uri, {required image}) async {
            if (image) {
              expect(uri.path, article ? '/cover.jpg' : '/logo_sm.png');
              return PreviewResponse(bytes: Uint8List.fromList([9]));
            }
            return html('''<head><title>Recrutement Livreurs</title></head>
          <body><header><div class="logo-mark">
            <img src="/logo_sm.png" width="46" height="46" loading="lazy">
          </div></header><main>
          ${article ? '<img src="/cover.jpg">' : ''}</main></body>''');
          },
        );
        final result = await service.load(
          Uri.parse('https://go.01supplies.com/recrutement-livreurs'),
        );
        expect(result?.image, [9]);
        expect(result?.isLogo, !article);
      }
    },
  );

  test('a direct image redirect reuses the downloaded bytes', () async {
    final service = ChatLinkPreviewService(
      fetch: (uri, {required image}) async {
        if (uri.path == '/share') {
          return PreviewResponse(redirect: uri.resolve('/cover.png'));
        }
        expect(image, isFalse);
        return PreviewResponse(bytes: Uint8List.fromList([4]), isImage: true);
      },
    );
    final data = await service.load(Uri.parse('https://example.org/share'));
    expect(data?.image, [4]);
  });

  test('an unavailable map never shows a site logo under the pin', () async {
    final service = ChatLinkPreviewService(
      fetch: (uri, {required image}) async {
        if (image) return PreviewResponse(bytes: Uint8List.fromList([4]));
        return html(
          '<title>Google Maps</title><body><img src="/logo.png"></body>',
        );
      },
    );
    final data = await service.load(
      Uri.parse('https://maps.google.com/?q=6.13,1.22'),
    );
    expect(data?.isMap, isTrue);
    expect(data?.image, isNull);
  });
}
