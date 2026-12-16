import 'chat_location_message.dart';

/// The sender's exact label and the target shared by the preview and text.
class ChatLink {
  const ChatLink(this.start, this.label, this.uri);

  final int start;
  final String label;
  final Uri uri;

  static final _links = RegExp(
    r'''\b(?:https?://|www\.|maps\.app\.goo\.gl/|goo\.gl/maps/|(?:maps\.)?google\.com/maps/|maps\.google\.com/)[^\s<>"']+''',
    caseSensitive: false,
  );
  static final _end = RegExp(r'[.,!?;:\]\}…»]+$');

  static Iterable<ChatLink> extract(String text) sync* {
    for (final match in _links.allMatches(text)) {
      var label = match[0]!.replaceFirst(_end, '');
      if (label.endsWith(')')) {
        var extra = ')'.allMatches(label).length - '('.allMatches(label).length;
        while (extra-- > 0 && label.endsWith(')')) {
          label = label.substring(0, label.length - 1);
        }
        label = label.replaceFirst(_end, '');
      }
      final uri = Uri.tryParse(
        label.contains('://') ? label : 'https://$label',
      );
      if (uri != null &&
          uri.host.isNotEmpty &&
          uri.userInfo.isEmpty &&
          (uri.isScheme('http') || uri.isScheme('https'))) {
        yield ChatLink(match.start, label, uri);
      }
    }
  }
}

typedef MapPoint = (double, double);

class GoogleMapsLink {
  static final _google = RegExp(
    r'^(?:(maps|www)\.)?google\.(?:com|[a-z]{2}|(?:co|com)\.[a-z]{2})$',
  );
  static final _pin = RegExp(r'!3d(-?\d+(?:\.\d+)?)!4d(-?\d+(?:\.\d+)?)');
  static final _pair = RegExp(
    r'^(-?\d+(?:\.\d+)?),\s*(-?\d+(?:\.\d+)?)(?:$|,|\s|\()',
  );

  static bool matches(Uri uri) {
    if (uri.host == 'maps.app.goo.gl') return true;
    final mapsPath = uri.path == '/maps' || uri.path.startsWith('/maps/');
    if (uri.host == 'goo.gl') return mapsPath;
    final match = _google.firstMatch(uri.host);
    return match != null && (match[1] == 'maps' || mapsPath);
  }

  static MapPoint? _valid(RegExpMatch? match) {
    if (match == null) return null;
    final lat = double.tryParse(match[1]!);
    final lng = double.tryParse(match[2]!);
    if (lat == null || lng == null || !ChatLocation.isValid(lat, lng)) {
      return null;
    }
    return (lat, lng);
  }

  static String? placeName(Uri uri) {
    if (!matches(uri)) return null;
    try {
      final params = uri.queryParameters;
      var name =
          params['destination'] ??
          params['daddr'] ??
          params['query'] ??
          params['q'];
      final parts = uri.pathSegments;
      if (name == null &&
          parts.length >= 3 &&
          const ['place', 'search'].contains(parts[1])) {
        name = parts[2].replaceAll('+', ' ');
      }
      name = name?.trim();
      if (name == null ||
          name.isEmpty ||
          name.length > 200 ||
          name.startsWith('@') ||
          name.startsWith('data=') ||
          name.startsWith('place_id:') ||
          _pair.hasMatch(name)) {
        return null;
      }
      return name;
    } on FormatException {
      return null;
    }
  }

  static MapPoint? point(Uri uri) {
    if (!matches(uri)) return null;
    try {
      final segments = uri.pathSegments;
      final pin = _valid(_pin.firstMatch(segments.join('/')));
      if (pin != null) return pin;
      final params = uri.queryParameters;
      for (final key in [
        'destination',
        'daddr',
        'query',
        'q',
        'll',
        'center',
      ]) {
        final value =
            params[key]?.trim().replaceFirst(RegExp(r'^loc:'), '') ?? '';
        final pair = _valid(_pair.firstMatch(value));
        if (pair != null) return pair;
      }
      for (final part in segments.reversed) {
        final pair = _valid(_pair.firstMatch(part.replaceAll('+', ' ')));
        if (pair != null) return pair;
      }
      for (final part in segments) {
        if (part.startsWith('@')) {
          return _valid(_pair.firstMatch(part.substring(1)));
        }
      }
    } on FormatException {
      // Invalid percent-encoded data in a pasted URL.
    }
    return null;
  }

  // Google can return an unrelated default viewport for a plain ?q= link.
  // Only the metadata request uses this viewport. Taps keep the original URL.
  static Uri viewport(MapPoint point) =>
      Uri.https('www.google.com', '/maps/@${point.$1},${point.$2},16z');
}
