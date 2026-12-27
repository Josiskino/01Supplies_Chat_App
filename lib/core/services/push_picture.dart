import 'dart:async';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The Wattisend server this installation is registered with. The isolate that
/// shows notifications does not know the flavor of the application.
const _originKey = 'chat_push_picture_origin';
const _limit = 10 * 1024 * 1024;

Future<void> rememberPushPictureOrigin(String origin) async =>
    (await SharedPreferences.getInstance()).setString(_originKey, origin);

/// Downloads the picture of a notification to a temporary file. [path] is
/// signed by Wattisend: a closed application has no session to show.
Future<File?> downloadPushPicture(
  String path, {
  Duration timeout = const Duration(seconds: 12),
}) async {
  final preferences = await SharedPreferences.getInstance();
  await preferences.reload();
  final origin = preferences.getString(_originKey);
  if (origin == null || !path.startsWith('/api/v1/connect/alerts/')) {
    return null;
  }
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 6);
  File? file;
  try {
    return await () async {
      final request = await client.getUrl(Uri.parse('$origin$path'));
      request.followRedirects = false;
      final response = await request.close();
      if (response.statusCode != 200 ||
          response.headers.contentType?.primaryType != 'image') {
        return null;
      }
      final target = file = File(
        '${(await getTemporaryDirectory()).path}/push_${DateTime.now().microsecondsSinceEpoch}',
      );
      var size = 0;
      final sink = target.openWrite();
      try {
        await sink.addStream(
          response.map((chunk) {
            size += chunk.length;
            if (size > _limit) throw const FileSystemException('Too large');
            return chunk;
          }),
        );
      } finally {
        await sink.close();
      }
      return target;
    }().timeout(timeout);
  } catch (_) {
    // Offline, refused or too slow: the notification keeps its text.
    try {
      await file?.delete();
    } on FileSystemException {
      // Never written.
    }
    return null;
  } finally {
    client.close(force: true);
  }
}
