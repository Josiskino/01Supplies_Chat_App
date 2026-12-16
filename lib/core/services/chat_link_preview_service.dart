import 'dart:async';
import 'dart:typed_data';

import 'package:geocoding/geocoding.dart';

import '../utils/chat_link.dart';
import '../utils/chat_link_metadata.dart';
import '../utils/chat_location_message.dart';
import 'public_preview_client.dart';

class ChatPreviewData {
  const ChatPreviewData({
    this.title,
    this.description,
    this.image,
    this.isLogo = false,
    this.mapUri,
    this.point,
  });

  final String? title;
  final String? description;
  final Uint8List? image;
  final bool isLogo;

  /// The place or directions URL before centering the metadata request.
  /// Google Maps on Android cannot open a maps.app.goo.gl redirect directly.
  final Uri? mapUri;
  bool get isMap => mapUri != null;
  final MapPoint? point;
}

class ChatLinkPreviewService {
  ChatLinkPreviewService({
    PreviewFetch fetch = PublicPreviewClient.fetch,
    Future<MapPoint?> Function(String) locate = _locate,
  }) : _fetch = fetch,
       _locatePlace = locate;

  final Future<MapPoint?> Function(String) _locatePlace;

  static Future<MapPoint?> _locate(String place) async {
    final geocoder = GeocodingPlatform.instance;
    if (geocoder == null) return null;
    final matches = await geocoder
        .locationFromAddress(place)
        .timeout(const Duration(seconds: 3));
    if (matches.length != 1) return null;
    final location = matches.single;
    if (!ChatLocation.isValid(location.latitude, location.longitude)) {
      return null;
    }
    return (location.latitude, location.longitude);
  }

  final PreviewFetch _fetch;
  final _pending = <Uri, Future<ChatPreviewData?>>{};
  final _cache = <Uri, ({DateTime expiry, ChatPreviewData? data})>{};
  int _bytes = 0;

  /// The draft, the optimistic message and the delivered message share one
  /// request. No preview metadata is appended to message content or saved.
  Future<ChatPreviewData?> load(Uri uri) {
    final cached = _cache[uri];
    if (cached != null && cached.expiry.isAfter(DateTime.now())) {
      return Future.value(cached.data);
    }
    return _pending.putIfAbsent(
      uri,
      () => _load(uri).then((data) {
        _pending.remove(uri);
        _evict(uri);
        _bytes += data?.image?.length ?? 0;
        final ttl = data?.image == null
            ? const Duration(seconds: 30)
            : const Duration(minutes: 15);
        _cache[uri] = (expiry: DateTime.now().add(ttl), data: data);
        while (_cache.length > 48 || _bytes > 12 * 1024 * 1024) {
          _evict(_cache.keys.first);
        }
        return data;
      }),
    );
  }

  void _evict(Uri uri) {
    _bytes -= _cache.remove(uri)?.data?.image?.length ?? 0;
  }

  Future<ChatPreviewData?> _load(Uri original) async {
    var uri = original;
    Uri? mapUri = GoogleMapsLink.matches(uri) ? uri : null;
    MapPoint? point;
    String? place;
    try {
      for (var hop = 0; hop <= 4; hop++) {
        if (!PublicPreviewClient.allows(uri)) break;
        if (GoogleMapsLink.matches(uri) && point == null) {
          mapUri = uri;
          point = GoogleMapsLink.point(uri);
          place = GoogleMapsLink.placeName(uri);
          if (point == null && place != null) {
            point = await _locatePlace(place);
            if (point == null) break;
          }
          if (point != null) uri = GoogleMapsLink.viewport(point);
        }
        uri = uri.replace(scheme: 'https');
        final response = await _fetch(uri, image: false);
        if (response.redirect != null) {
          uri = response.redirect!;
          continue;
        }
        final bytes = response.bytes;
        if (bytes == null) break;
        if (response.isImage) {
          return ChatPreviewData(image: bytes, mapUri: mapUri, point: point);
        }
        final metadata = ChatLinkMetadata.parse(
          bytes,
          uri,
          allowPageImages: mapUri == null,
        );
        // An unresolved Google Maps page can publish the reader's city
        // as a default map, unrelated to the sender's destination.
        if (mapUri != null &&
            point == null &&
            (metadata.title == null || metadata.title == 'Google Maps')) {
          break;
        }
        final image = await _firstImage(metadata.images);
        if (mapUri == null &&
            metadata.title == null &&
            metadata.description == null &&
            image == null) {
          return null;
        }
        return ChatPreviewData(
          title: place ?? metadata.title,
          description: mapUri != null ? null : metadata.description,
          image: image?.bytes,
          isLogo: image?.logo ?? false,
          mapUri: mapUri,
          point: point,
        );
      }
    } on Exception {
      // A missing preview must never prevent sending or opening a link.
    }
    return mapUri != null
        ? ChatPreviewData(title: place, mapUri: mapUri, point: point)
        : null;
  }

  Future<({Uint8List bytes, bool logo})?> _firstImage(
    Iterable<PreviewImageSource> candidates,
  ) async {
    final attempted = <Uri>{};
    for (final candidate in candidates) {
      if (!PublicPreviewClient.allows(candidate.uri)) continue;
      final target = candidate.uri.replace(scheme: 'https').removeFragment();
      if (!attempted.add(target)) continue;
      final bytes = await _image(target);
      if (bytes != null && bytes.isNotEmpty) {
        return (bytes: bytes, logo: candidate.logo);
      }
      if (attempted.length == 3) break;
    }
    return null;
  }

  Future<Uint8List?> _image(Uri uri) async {
    try {
      for (var hop = 0; hop <= 3 && PublicPreviewClient.allows(uri); hop++) {
        final response = await _fetch(
          uri.replace(scheme: 'https'),
          image: true,
        );
        if (response.redirect == null) return response.bytes;
        uri = response.redirect!;
      }
    } on Exception {
      // Title and description are still useful without their illustration.
    }
    return null;
  }
}
