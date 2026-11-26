import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:supplies_chat_app/core/utils/chat_location_message.dart';

void main() {
  group('ChatLocation.encode', () {
    test('writes the label then the Google Maps link with 6 decimals', () {
      const location = ChatLocation(latitude: 4.0512345678, longitude: 9.7678);
      expect(
        location.encode(),
        '📍 Position\nhttps://maps.google.com/?q=4.051235,9.767800',
      );
    });

    test('inserts a normalised address line between label and link', () {
      const location = ChatLocation(
        latitude: -1.5,
        longitude: -70.25,
        address: '  Rue Joss,\n Douala  ',
      );
      expect(
        location.encode(),
        '📍 Position\nRue Joss, Douala\nhttps://maps.google.com/?q=-1.500000,-70.250000',
      );
    });

    test('drops a blank address and truncates a long one', () {
      expect(
        const ChatLocation(latitude: 1, longitude: 2, address: '  ').encode(),
        '📍 Position\nhttps://maps.google.com/?q=1.000000,2.000000',
      );
      final long = ChatLocation(latitude: 1, longitude: 2, address: 'a' * 500);
      expect(long.normalizedAddress!.length, ChatLocation.maxAddressLength);
    });
  });

  group('ChatLocation.tryParse', () {
    test('round-trips encode', () {
      const location = ChatLocation(
        latitude: 4.051234,
        longitude: 9.76789,
        address: 'Akwa, Douala',
      );
      expect(ChatLocation.tryParse(location.encode()), location);
      const bare = ChatLocation(latitude: -33.8688, longitude: 151.2093);
      expect(ChatLocation.tryParse(bare.encode()), bare);
    });

    test('accepts surrounding whitespace, the one line form and www', () {
      expect(
        ChatLocation.tryParse(
          '  📍 Position   https://www.maps.google.com/?q=4.05,9.76  ',
        ),
        const ChatLocation(latitude: 4.05, longitude: 9.76),
      );
      expect(
        ChatLocation.tryParse(
          '📍 Ma position\r\n\nhttps://maps.google.com/?q=4.05, 9.76\n',
        )?.latitude,
        4.05,
      );
    });

    test('rejects ordinary messages', () {
      for (final content in [
        null,
        '',
        'Hello',
        'https://maps.google.com/?q=4.05,9.76',
        '📍 Position',
        '📍 Position\nhttps://example.com/?q=4.05,9.76',
        '📍 Position\nhttps://maps.google.com/?q=Douala',
        '📍 Position\nhttps://maps.google.com/?q=4.05,9.76 and more',
        '📍 a\nb\nc\nhttps://maps.google.com/?q=4.05,9.76',
        'Look 📍 Position\nhttps://maps.google.com/?q=4.05,9.76',
      ]) {
        expect(ChatLocation.tryParse(content), isNull, reason: '$content');
        expect(ChatLocation.isLocationMessage(content), isFalse);
      }
    });

    test('rejects out of range coordinates', () {
      expect(
        ChatLocation.tryParse('📍 Position\nhttps://maps.google.com/?q=91,9'),
        isNull,
      );
      expect(
        ChatLocation.tryParse('📍 Position\nhttps://maps.google.com/?q=4,181'),
        isNull,
      );
    });
  });

  group('ChatLocation links', () {
    const location = ChatLocation(latitude: 4.05, longitude: 9.76);

    test('Android tries geo: first, then the web link', () {
      final uris = location.mapsLaunchUris(TargetPlatform.android);
      expect(uris.first.scheme, 'geo');
      expect(uris.first.toString(), startsWith('geo:4.050000,9.760000'));
      expect(uris.last, location.googleMapsUri);
    });

    test('Apple platforms try Apple Maps first', () {
      for (final p in [TargetPlatform.iOS, TargetPlatform.macOS]) {
        final uris = location.mapsLaunchUris(p);
        expect(uris.first.host, 'maps.apple.com');
        expect(uris.first.queryParameters['ll'], '4.050000,9.760000');
        expect(uris.last, location.googleMapsUri);
      }
    });

    test('other platforms use the web link', () {
      expect(location.mapsLaunchUris(TargetPlatform.windows), [
        location.googleMapsUri,
      ]);
      expect(location.coordinatesText, '4.050000, 9.760000');
    });
  });
}
