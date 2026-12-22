import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

import 'chat_link_preview_service.dart';

/// Link previews kept on disk, so a preview loaded once is not fetched again
/// after the app restarts.
///
/// Previews come from public pages and hold no account data: one cache serves
/// every account on the device. Each entry is one JSON file named after a
/// hash of the URL, with its expiry; the oldest files are removed past
/// [maxEntries] or [maxBytes].
class LinkPreviewStore {
  LinkPreviewStore({
    Future<Directory> Function()? root,
    this.ttl = const Duration(days: 7),
    this.maxEntries = 300,
    this.maxBytes = 25 * 1024 * 1024,
    DateTime Function()? clock,
  }) : _root = root ?? getApplicationCacheDirectory,
       _clock = clock ?? DateTime.now;

  final Future<Directory> Function() _root;
  final Duration ttl;
  final int maxEntries;
  final int maxBytes;
  final DateTime Function() _clock;
  Future<Directory>? _folder;
  int _writes = 0;

  Future<Directory> _directory() => _folder ??= () async {
    final root = await _root();
    final folder = Directory(
      '${root.path}${Platform.pathSeparator}link_previews_v1',
    );
    await folder.create(recursive: true);
    return folder;
  }();

  /// Stable across launches, unlike [Object.hashCode] on strings.
  static String keyOf(Uri uri) {
    var hash = 0xcbf29ce484222325;
    for (final unit in utf8.encode(uri.toString())) {
      hash ^= unit;
      hash = (hash * 0x100000001b3) & 0xFFFFFFFFFFFFFFFF;
    }
    return hash.toUnsigned(64).toRadixString(16).padLeft(16, '0');
  }

  Future<File> _file(Uri uri) async {
    final folder = await _directory();
    return File('${folder.path}${Platform.pathSeparator}${keyOf(uri)}.json');
  }

  /// The stored preview of [uri], or `null` when absent, expired or unreadable.
  Future<ChatPreviewData?> read(Uri uri) async {
    try {
      final file = await _file(uri);
      if (!await file.exists()) return null;
      final json = jsonDecode(await file.readAsString());
      if (json is! Map<String, dynamic> || json['url'] != uri.toString()) {
        return null;
      }
      final expiry = DateTime.tryParse(json['expiresAt']?.toString() ?? '');
      if (expiry == null || !expiry.isAfter(_clock())) {
        await file.delete();
        return null;
      }
      return decode(json);
    } on Object {
      // A damaged entry is only a missed cache hit.
      return null;
    }
  }

  /// Stores a successful preview. Absent previews are not kept: a page that
  /// had no metadata may have one on the next try.
  Future<void> write(Uri uri, ChatPreviewData data) async {
    try {
      final file = await _file(uri);
      await file.writeAsString(
        jsonEncode({
          'url': uri.toString(),
          'expiresAt': _clock().add(ttl).toUtc().toIso8601String(),
          ...encode(data),
        }),
        flush: true,
      );
      if (++_writes % 20 == 1) await _prune();
    } on Object {
      // Previews stay available from memory and the network.
    }
  }

  Future<void> _prune() async {
    final folder = await _directory();
    final files = <(File, FileStat)>[];
    await for (final entity in folder.list()) {
      if (entity is File) files.add((entity, await entity.stat()));
    }
    files.sort((a, b) => b.$2.modified.compareTo(a.$2.modified));
    var bytes = 0;
    for (final (index, (file, stat)) in files.indexed) {
      bytes += stat.size;
      if (index >= maxEntries || bytes > maxBytes) {
        try {
          await file.delete();
        } on FileSystemException {
          // Another isolate or the platform may already have removed it.
        }
      }
    }
  }

  static Map<String, dynamic> encode(ChatPreviewData data) => {
    'title': ?data.title,
    'description': ?data.description,
    if (data.image case final image?) 'image': base64Encode(image),
    'isLogo': data.isLogo,
    if (data.mapUri case final uri?) 'mapUri': uri.toString(),
    if (data.point case final point?) 'point': [point.$1, point.$2],
  };

  static ChatPreviewData decode(Map<String, dynamic> json) {
    final point = json['point'];
    final image = json['image'];
    final mapUri = json['mapUri'];
    return ChatPreviewData(
      title: json['title'] as String?,
      description: json['description'] as String?,
      image: image is String ? Uint8List.fromList(base64Decode(image)) : null,
      isLogo: json['isLogo'] == true,
      mapUri: mapUri is String ? Uri.tryParse(mapUri) : null,
      point:
          point is List &&
              point.length == 2 &&
              point[0] is num &&
              point[1] is num
          ? ((point[0] as num).toDouble(), (point[1] as num).toDouble())
          : null,
    );
  }
}
