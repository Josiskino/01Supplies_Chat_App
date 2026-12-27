import 'dart:convert';
import 'dart:typed_data';

import 'package:html/dom.dart';
import 'package:html/parser.dart' as html;

typedef PreviewImageSource = ({Uri uri, bool logo});

/// Resolves a page's illustrations relative to the final URL after redirects.
class ChatLinkMetadata {
  const ChatLinkMetadata._(this.title, this.description, this.images);

  final String? title;
  final String? description;
  final Iterable<PreviewImageSource> images;

  factory ChatLinkMetadata.parse(
    Uint8List bytes,
    Uri page, {
    required bool allowPageImages,
  }) {
    final source = utf8.decode(bytes, allowMalformed: true);
    final end = source.indexOf(RegExp(r'</head\s*>', caseSensitive: false));
    final head = html.parse(end < 0 ? source : source.substring(0, end));
    final fields = <String, List<String>>{};
    for (final tag in head.querySelectorAll('meta[content]')) {
      final name =
          tag.attributes['property'] ??
          tag.attributes['name'] ??
          tag.attributes['itemprop'];
      final value = tag.attributes['content']!.trim();
      if (name != null && value.isNotEmpty) {
        (fields[name.trim().toLowerCase()] ??= []).add(value);
      }
    }
    final base = head.querySelector('base[href]')?.attributes['href'];
    final root = base == null ? page : _resolve(page, base) ?? page;

    Iterable<PreviewImageSource> images() sync* {
      for (final key in const [
        'og:image:secure_url',
        'og:image',
        'og:image:url',
        'twitter:image',
        'twitter:image:src',
        'image',
        'thumbnailurl',
      ]) {
        for (final value in fields[key] ?? const <String>[]) {
          final url = _resolve(root, value);
          if (url != null) yield (uri: url, logo: false);
        }
      }
      // An unrelated image must never stand in for a map.
      if (!allowPageImages) return;
      // Only parse the body when the advertised images are missing or fail.
      final document = end < 0 ? head : html.parse(source);
      for (final value in _otherImages(document)) {
        final url = _resolve(root, value);
        if (url != null) yield (uri: url, logo: false);
      }
      // A site's brand mark is a last resort. Keep it square in the card.
      for (final img in document.querySelectorAll(
        'img, link[rel="apple-touch-icon"]',
      )) {
        final attrs = img.attributes;
        final value = attrs['data-src'] ?? attrs['src'] ?? attrs['href'];
        if (value == null) continue;
        if (img.localName != 'link' && !_isLogo(img, value)) continue;
        final url = _resolve(root, value);
        if (url != null) yield (uri: url, logo: true);
      }
    }

    return ChatLinkMetadata._(
      _clean(
        fields['og:title']?.first ??
            fields['twitter:title']?.first ??
            head.querySelector('title')?.text,
        200,
      ),
      _clean(
        fields['og:description']?.first ??
            fields['twitter:description']?.first ??
            fields['description']?.first,
        400,
      ),
      images(),
    );
  }

  static String? _clean(String? text, int max) {
    final value = text?.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (value == null || value.isEmpty) return null;
    return value.length > max ? value.substring(0, max) : value;
  }

  static Uri? _resolve(Uri base, String value) {
    if (value.trim().isEmpty || value.length > 8192) return null;
    final uri = Uri.tryParse(value.trim());
    if (uri == null) return null;
    final target = base.resolveUri(uri);
    if (target.path.toLowerCase().endsWith('.svg')) return null;
    return target.isScheme('https') || target.isScheme('http') ? target : null;
  }

  static final _decoration = RegExp(
    r'avatar|favicon|spacer|pixel|tracking|placeholder',
    caseSensitive: false,
  );

  static bool _isLogo(Element img, String src) =>
      src.toLowerCase().contains('logo') ||
      img.className.toLowerCase().contains('logo') ||
      (img.attributes['alt'] ?? '').toLowerCase().contains('logo');

  static bool _inNavigation(Element img) {
    for (var parent = img.parent; parent != null; parent = parent.parent) {
      if (const {
        'header',
        'footer',
        'aside',
        'nav',
      }.contains(parent.localName)) {
        return true;
      }
    }
    return false;
  }

  static Iterable<String> _otherImages(Document document) sync* {
    for (final link in document.querySelectorAll('link[href]')) {
      if (link.attributes['rel'] == 'image_src' ||
          link.attributes['itemprop'] == 'image') {
        yield link.attributes['href']!;
      }
    }
    for (final tag in document.querySelectorAll(
      'meta[itemprop="image"][content]',
    )) {
      yield tag.attributes['content']!;
    }
    for (final script in document.querySelectorAll(
      'script[type="application/ld+json"]',
    )) {
      try {
        final data = jsonDecode(script.text);
        final items = data is List ? data : [data];
        for (final item in items.whereType<Map>()) {
          final graph = item['@graph'];
          for (final node in [
            item,
            if (graph is List) ...graph.whereType<Map>(),
          ]) {
            final image =
                node['image'] ??
                node['thumbnailUrl'] ??
                node['primaryImageOfPage'];
            for (final entry in image is List ? image : [image]) {
              final url = entry is Map
                  ? entry['url'] ?? entry['contentUrl']
                  : entry;
              if (url is String) yield url;
            }
          }
        }
      } on FormatException {
        // Some sites include incomplete structured data.
      }
    }
    final content =
        document.querySelector('article') ??
        document.querySelector('main') ??
        document.body;
    if (content == null) return;
    for (final img in content.querySelectorAll('img')) {
      final attrs = img.attributes;
      final width = int.tryParse(attrs['width'] ?? '');
      final height = int.tryParse(attrs['height'] ?? '');
      if ((width != null && width < 100) ||
          (height != null && height < 60) ||
          _inNavigation(img)) {
        continue;
      }
      for (final key in const ['data-src', 'data-original', 'src']) {
        final value = attrs[key];
        if (value == null ||
            _isLogo(img, value) ||
            _decoration.hasMatch(value)) {
          continue;
        }
        yield value;
      }
    }
  }
}
