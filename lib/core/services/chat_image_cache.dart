import 'package:file/file.dart' as fs;
import 'package:file/local.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';

import '../storage/chat_storage.dart';

/// Received photos, kept on the device for good.
///
/// The default image cache lives in the temporary directory, keeps 200 files
/// for 30 days and is keyed by the full URL. Attachment URLs are signed and
/// change on every renewal, so the same photo was downloaded again whenever
/// its link was refreshed, and anything older than a month was gone. Here a
/// photo is keyed by its stored path and kept like the thread history.
class ChatImageCache {
  ChatImageCache._();

  static const _key = 'chat_images_v1';

  static final CacheManager instance = CacheManager(
    Config(
      _key,
      stalePeriod: const Duration(days: 3650),
      maxNrOfCacheObjects: 1000000,
      fileSystem: _PermanentFileSystem(_key),
      fileService: _LastingFileService(),
    ),
  );

  /// Query parameters that only sign a link: they change on renewal while
  /// the file stays the same.
  static const _signature = {
    'x-amz-signature',
    'x-amz-credential',
    'x-goog-signature',
    'signature',
    'sig',
    'expires',
    'token',
  };

  /// The cache key of [url]: its address without signature, so that a
  /// renewed link finds the photo already stored.
  static String keyFor(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null || !uri.hasQuery) return url;
    final signed = uri.queryParameters.keys.any(
      (name) => _signature.contains(name.toLowerCase()),
    );
    return signed ? url.substring(0, url.indexOf('?')) : url;
  }

  /// Downloads [url] ahead of display, unless it is already stored.
  static Future<void> keep(String url) async {
    final key = keyFor(url);
    if (await instance.getFileFromCache(key) != null) return;
    await instance.downloadFile(url, key: key);
  }
}

/// The default file system, moved from the temporary directory to the app's
/// permanent storage.
class _PermanentFileSystem implements FileSystem {
  _PermanentFileSystem(this._folder);

  final String _folder;
  Future<fs.Directory>? _directory;

  Future<fs.Directory> _resolve() async {
    final root = await chatStorageRoot();
    final directory = const LocalFileSystem().directory(
      '${root.path}/$_folder',
    );
    await directory.create(recursive: true);
    return directory;
  }

  @override
  Future<fs.File> createFile(String name) async {
    var directory = await (_directory ??= _resolve());
    if (!await directory.exists()) directory = await (_directory = _resolve());
    return directory.childFile(name);
  }
}

/// Downloads over HTTP, but never lets a stored photo expire: an attachment
/// does not change once sent, whatever the storage host's cache headers say.
class _LastingFileService extends FileService {
  final _http = HttpFileService();

  @override
  Future<FileServiceResponse> get(
    String url, {
    Map<String, String>? headers,
  }) async => _Lasting(await _http.get(url, headers: headers));
}

class _Lasting implements FileServiceResponse {
  _Lasting(this._response);

  final FileServiceResponse _response;

  @override
  Stream<List<int>> get content => _response.content;

  @override
  int? get contentLength => _response.contentLength;

  @override
  int get statusCode => _response.statusCode;

  @override
  DateTime get validTill => DateTime.now().add(const Duration(days: 3650));

  @override
  String? get eTag => _response.eTag;

  @override
  String get fileExtension => _response.fileExtension;
}
