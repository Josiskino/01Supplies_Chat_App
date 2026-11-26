import 'package:flutter/foundation.dart';

/// A geographic position shared in a chat message.
///
/// The messaging backend only stores plain text messages (`type` is one of
/// `text`, `image`, `file`, `audio`, and `metadata` is not writable on
/// create), so a location travels as a regular `text` message whose content
/// follows a fixed, human readable format:
///
/// ```text
/// 📍 Position
/// Rue Joss, Douala            <- optional address line
/// https://maps.google.com/?q=4.051234,9.767890
/// ```
///
/// Older app versions, push notifications and the conversation lists show
/// that text as is: the link stays tappable and opens a map. Newer versions
/// recognise the format with [tryParse] and render a location card instead.
///
/// The same format is used by the client, driver and 01Chat apps: keep the
/// three copies of this file in sync.
@immutable
class ChatLocation {
  const ChatLocation({
    required this.latitude,
    required this.longitude,
    this.address,
  });

  final double latitude;
  final double longitude;

  /// Human readable address, when the sender could resolve one.
  final String? address;

  /// Marker opening the message. Language neutral on purpose: the text is
  /// stored once and read by users of every locale.
  static const String marker = '📍';

  /// Fixed label of the first line ("Position" reads the same in French and
  /// English).
  static const String label = 'Position';

  /// Decimal places kept on the wire: 6 decimals is about 11 cm.
  static const int fractionDigits = 6;

  /// Longest address kept on the wire.
  static const int maxAddressLength = 200;

  static const String _mapsUrlPrefix = 'https://maps.google.com/?q=';

  /// The link carrying the coordinates: strict, it is the source of truth.
  static final RegExp _urlPattern = RegExp(
    r'^https?://(?:www\.)?maps\.google\.com/\?q='
    r'(-?\d{1,3}(?:\.\d+)?),\s*(-?\d{1,3}(?:\.\d+)?)$',
  );

  /// Returns the location encoded in [content], or null when [content] is not
  /// a location message (or carries out of range coordinates).
  ///
  /// Tolerant on whitespace and on the first line wording (a future version
  /// may localise it), strict on the link. Also accepts the one line form
  /// `📍 Position https://maps.google.com/?q=lat,lng`.
  static ChatLocation? tryParse(String? content) {
    if (content == null) return null;
    final lines = [
      for (final l in content.trim().split('\n'))
        if (l.trim().isNotEmpty) l.trim(),
    ];
    if (lines.isEmpty || !lines.first.startsWith(marker)) return null;

    final String url;
    String? address;
    if (lines.length == 1) {
      final start = lines.first.indexOf('http');
      if (start < 0) return null;
      url = lines.first.substring(start).trim();
    } else {
      // Label, at most one address line, then the link.
      if (lines.length > 3) return null;
      url = lines.last;
      if (lines.length == 3) {
        address = lines[1];
        if (address.startsWith('http')) return null;
      }
    }

    final match = _urlPattern.firstMatch(url);
    if (match == null) return null;
    final lat = double.tryParse(match.group(1)!);
    final lng = double.tryParse(match.group(2)!);
    if (lat == null || lng == null) return null;
    if (!isValid(lat, lng)) return null;
    return ChatLocation(latitude: lat, longitude: lng, address: address);
  }

  /// Whether [content] is a location message.
  static bool isLocationMessage(String? content) => tryParse(content) != null;

  static bool isValid(double latitude, double longitude) =>
      latitude.isFinite &&
      longitude.isFinite &&
      latitude >= -90 &&
      latitude <= 90 &&
      longitude >= -180 &&
      longitude <= 180;

  String get latitudeText => latitude.toStringAsFixed(fractionDigits);

  String get longitudeText => longitude.toStringAsFixed(fractionDigits);

  /// "lat, lng", the form every map application accepts in its search field.
  String get coordinatesText => '$latitudeText, $longitudeText';

  /// Universal link, readable by any client.
  Uri get googleMapsUri =>
      Uri.parse('$_mapsUrlPrefix$latitudeText,$longitudeText');

  /// Single line, bounded version of [address]; null when blank.
  String? get normalizedAddress {
    final a = address?.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (a == null || a.isEmpty || a.startsWith('http')) return null;
    return a.length <= maxAddressLength
        ? a
        : a.substring(0, maxAddressLength).trimRight();
  }

  /// Message content to send.
  String encode() {
    final a = normalizedAddress;
    return ['$marker $label', ?a, googleMapsUri.toString()].join('\n');
  }

  /// Links to try in order to open the position in a map application on
  /// [platform]: the native scheme first, the universal web link last.
  List<Uri> mapsLaunchUris(TargetPlatform platform) {
    final ll = '$latitudeText,$longitudeText';
    return switch (platform) {
      TargetPlatform.android => [
        Uri.parse('geo:$ll?q=$ll(${Uri.encodeComponent(label)})'),
        googleMapsUri,
      ],
      TargetPlatform.iOS || TargetPlatform.macOS => [
        Uri.parse(
          'https://maps.apple.com/?ll=$ll&q=${Uri.encodeComponent(label)}',
        ),
        googleMapsUri,
      ],
      _ => [googleMapsUri],
    };
  }

  @override
  bool operator ==(Object other) =>
      other is ChatLocation &&
      other.latitude == latitude &&
      other.longitude == longitude &&
      other.address == address;

  @override
  int get hashCode => Object.hash(latitude, longitude, address);

  @override
  String toString() => 'ChatLocation($coordinatesText)';
}
