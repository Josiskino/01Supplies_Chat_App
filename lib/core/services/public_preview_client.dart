import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

class PreviewResponse {
  const PreviewResponse({this.bytes, this.redirect, this.isImage = false});
  final Uint8List? bytes;
  final Uri? redirect;
  final bool isImage;
}

typedef PreviewFetch =
    Future<PreviewResponse> Function(Uri uri, {required bool image});

/// Anonymous, size-limited transport for untrusted message URLs. Deliberately
/// separate from the authenticated API client, including on redirects.
class PublicPreviewClient {
  static bool allows(Uri uri) {
    if ((!uri.isScheme('https') && !uri.isScheme('http')) ||
        uri.userInfo.isNotEmpty ||
        uri.hasPort ||
        uri.toString().length > 8192) {
      return false;
    }
    final host = uri.host;
    final address = InternetAddress.tryParse(host);
    if (address != null) return isPublic(address);
    return host.contains('.') &&
        RegExp(r'^[a-z0-9.-]+\.[a-z]{2,}$').hasMatch(host) &&
        !const [
          'local',
          'localhost',
          'internal',
          'test',
          'invalid',
          'lan',
          'home',
          'onion',
        ].contains(host.split('.').last);
  }

  static bool isPublic(InternetAddress address) {
    final b = address.rawAddress;
    if (address.type == InternetAddressType.IPv6) {
      // Global unicast only. Exclude transition and documentation prefixes.
      return b[0] & 0xe0 == 0x20 &&
          !(b[0] == 0x20 &&
              (b[1] == 2 ||
                  (b[1] == 1 && (b[2] == 0 || b[2] == 0x0d && b[3] == 0xb8))));
    }
    return b[0] != 0 &&
        b[0] != 10 &&
        b[0] != 127 &&
        b[0] < 224 &&
        !(b[0] == 100 && b[1] >= 64 && b[1] < 128) &&
        !(b[0] == 169 && b[1] == 254) &&
        !(b[0] == 172 && b[1] >= 16 && b[1] < 32) &&
        !(b[0] == 192 && (b[1] == 168 || b[1] == 0)) &&
        !(b[0] == 198 &&
            (b[1] == 18 || b[1] == 19 || b[1] == 51 && b[2] == 100)) &&
        !(b[0] == 203 && b[1] == 0 && b[2] == 113);
  }

  static Future<ConnectionTask<Socket>> _connect(
    Uri uri,
    String? proxy,
    int? port,
  ) async {
    final addresses = await InternetAddress.lookup(
      uri.host,
    ).timeout(const Duration(seconds: 3));
    if (addresses.isEmpty || !addresses.every(isPublic)) {
      throw const SocketException('Non-public preview host');
    }
    // Connect to the verified address without a second DNS lookup. Dart
    // retains the hostname from lookup for SNI and certificate verification.
    return SecureSocket.startConnect(addresses.first, uri.port);
  }

  static Future<PreviewResponse> fetch(Uri uri, {required bool image}) async {
    if (!allows(uri) || !uri.isScheme('https')) {
      throw const FormatException('Unsupported preview URL');
    }
    final client = HttpClient()
      ..userAgent = '01Chat-LinkPreview/1.0'
      ..findProxy = ((_) => 'DIRECT')
      ..connectionFactory = _connect
      ..connectionTimeout = const Duration(seconds: 4);
    try {
      return await _read(
        client,
        uri,
        image,
      ).timeout(const Duration(seconds: 7));
    } finally {
      client.close(force: true);
    }
  }

  static Future<PreviewResponse> _read(
    HttpClient client,
    Uri uri,
    bool image,
  ) async {
    final request = await client.getUrl(uri);
    request.followRedirects = false;
    request.headers.set(
      HttpHeaders.acceptHeader,
      image
          ? 'image/jpeg,image/png,image/webp,image/gif'
          : 'text/html,application/xhtml+xml',
    );
    final response = await request.close();
    if (response.isRedirect) {
      final target = response.headers.value(HttpHeaders.locationHeader);
      if (target != null) return PreviewResponse(redirect: uri.resolve(target));
    }
    final mime = response.headers.contentType?.mimeType;
    final isImage =
        const [
          'image/jpeg',
          'image/jpg',
          'image/png',
          'image/webp',
          'image/gif',
        ].contains(mime) ||
        (image && mime == 'application/octet-stream');
    final isPage =
        !image && const ['text/html', 'application/xhtml+xml'].contains(mime);
    if (response.statusCode != 200 || (!isImage && !isPage)) {
      throw const FormatException('Unsupported preview response');
    }
    final limit = isImage ? 4 * 1024 * 1024 : 256 * 1024;
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in response) {
      if (bytes.length + chunk.length > limit) {
        if (isImage) throw const FormatException('Oversized preview image');
        bytes.add(chunk.sublist(0, limit - bytes.length));
        break;
      }
      bytes.add(chunk);
    }
    final payload = bytes.takeBytes();
    if (isImage) await _checkImage(payload);
    return PreviewResponse(bytes: payload, isImage: isImage);
  }

  // Some CDNs serve error pages or tracking pixels with an image MIME type.
  // Check the header without decoding the full bitmap before trying a fallback.
  static Future<void> _checkImage(Uint8List bytes) async {
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    ui.ImageDescriptor? descriptor;
    try {
      descriptor = await ui.ImageDescriptor.encoded(buffer);
      if (descriptor.width < 2 || descriptor.height < 2) {
        throw const FormatException('Empty preview image');
      }
    } finally {
      descriptor?.dispose();
      buffer.dispose();
    }
  }
}
