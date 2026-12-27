import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// The permanent home of what the app keeps on the device: thread history and
/// received media.
///
/// Earlier versions used the temporary directory, which Android and iOS clear
/// on their own when storage runs low: a thread then had to be fetched again
/// from the rate-limited server. The application support directory is only
/// removed with the app's data.
Future<Directory> chatStorageRoot() async {
  // Only a resolved directory is kept: a failure is retried on the next call.
  final known = _root;
  if (known != null) return known;
  final root = await getApplicationSupportDirectory();
  await root.create(recursive: true);
  return _root = root;
}

Directory? _root;

/// Moves [folder] from the temporary directory, where earlier versions kept
/// it, into [root], so that an update does not lose what was already stored.
///
/// Best effort: a folder that cannot be moved is left behind and its content
/// is fetched again when needed.
Future<void> adoptLegacyFolder(
  Directory root,
  String folder, {
  Future<Directory> Function()? legacyRoot,
}) async {
  try {
    final legacy = Directory(
      '${(await (legacyRoot ?? getTemporaryDirectory)()).path}'
      '${Platform.pathSeparator}$folder',
    );
    if (!await legacy.exists()) return;
    final target = Directory('${root.path}${Platform.pathSeparator}$folder');
    if (await target.exists()) {
      await legacy.delete(recursive: true);
      return;
    }
    await legacy.rename(target.path);
  } on FileSystemException {
    // Left in place: the content is fetched again when needed.
  }
}
