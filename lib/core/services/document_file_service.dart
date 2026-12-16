import 'dart:io';

import 'package:dio/dio.dart';
import 'package:file_selector/file_selector.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../utils/app_logger.dart';

/// Why a document could not be downloaded, opened or saved.
enum DocumentFailureKind {
  /// Network error or server refusal while downloading.
  download,

  /// The signed link expired and no fresh one could be obtained.
  expired,

  /// No installed application can display this file type.
  noViewer,

  /// The file could not be written locally.
  storage,
}

class DocumentFileException implements Exception {
  const DocumentFileException(this.kind, [this.cause]);
  final DocumentFailureKind kind;
  final Object? cause;

  @override
  String toString() => 'DocumentFileException($kind, $cause)';
}

/// Downloads chat documents and hands them to the operating system.
///
/// Attachment URLs are short-lived signed links to private storage. Handing
/// them to a browser worked poorly: the link could already be expired, and
/// mobile browsers download a PDF instead of showing it. The file is
/// therefore downloaded into the app's temporary directory (no extra storage
/// permission or sandbox entitlement needed), then:
/// - mobile: opened with the system viewer (`open_filex`, FileProvider on
///   Android, document interaction controller on iOS);
/// - desktop: opened with the default application through a `file:` URL, and
///   optionally copied where the user chooses with a native save dialog
///   (covered by the existing `files.user-selected.read-write` entitlement on
///   macOS).
class DocumentFileService {
  DocumentFileService({
    required this.isDesktop,
    Dio? dio,
    Future<Directory> Function()? cacheRoot,
  }) : _dio =
           dio ?? Dio(BaseOptions(connectTimeout: const Duration(seconds: 15))),
       _cacheRoot = cacheRoot ?? getTemporaryDirectory;

  final bool isDesktop;

  /// A bare client: signed URLs carry their own authorization, and sending
  /// the API bearer token to the storage host would leak it.
  final Dio _dio;
  final Future<Directory> Function() _cacheRoot;
  final _logger = AppLogger();
  final _playbackDownloads = <String, Future<File>>{};

  /// Whether [source] is a local file (an outgoing upload) rather than a URL.
  static bool isLocal(String source) {
    final uri = Uri.tryParse(source);
    return uri == null || !(uri.scheme == 'http' || uri.scheme == 'https');
  }

  /// File name safe on every supported file system.
  static String safeFileName(String name) {
    final cleaned = name
        .replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1F]'), '_')
        .trim();
    if (cleaned.isEmpty || cleaned == '.' || cleaned == '..') return 'document';
    return cleaned.length > 120
        ? cleaned.substring(cleaned.length - 120)
        : cleaned;
  }

  /// Stable cache folder for a document: its media id, else its URL path
  /// (the signature query string changes on every renewal).
  static String cacheKeyOf({required String url, String? mediaId}) {
    if (mediaId != null && mediaId.isNotEmpty) return safeFileName(mediaId);
    final path = Uri.tryParse(url)?.path ?? url;
    return path.hashCode.toUnsigned(32).toRadixString(16);
  }

  /// Returns a local copy of the document, downloading it if needed.
  ///
  /// [renewUrl] provides a fresh signed URL when the first attempt is refused
  /// (expired link); it is called at most once.
  Future<File> obtain({
    required String source,
    required String fileName,
    String? mediaId,
    int? expectedSize,
    Future<String?> Function()? renewUrl,
    void Function(double progress)? onProgress,
    CancelToken? cancelToken,
    String? playbackScope,
  }) async {
    if (isLocal(source)) {
      final local = File(
        source.startsWith('file:') ? Uri.parse(source).toFilePath() : source,
      );
      if (await local.exists()) return local;
      throw const DocumentFileException(DocumentFailureKind.storage);
    }

    final Directory folder;
    try {
      final root = await _cacheRoot();
      final namespace = playbackScope == null
          ? 'chat_documents'
          : 'chat_playback/${safeFileName(playbackScope)}';
      folder = Directory(
        '${root.path}${Platform.pathSeparator}$namespace'
        '${Platform.pathSeparator}${cacheKeyOf(url: source, mediaId: mediaId)}',
      );
      await folder.create(recursive: true);
    } catch (e) {
      throw DocumentFileException(DocumentFailureKind.storage, e);
    }
    final target = File(
      '${folder.path}${Platform.pathSeparator}${safeFileName(fileName)}',
    );
    if (await target.exists()) {
      final length = await target.length();
      if (length > 0 &&
          (expectedSize == null ||
              expectedSize <= 0 ||
              length == expectedSize)) {
        if (playbackScope != null) {
          try {
            await target.setLastModified(DateTime.now());
          } on FileSystemException {
            // The cache remains usable without a recent-use timestamp.
          }
        }
        onProgress?.call(1);
        return target;
      }
    }

    if (playbackScope == null) {
      return _download(
        target,
        source,
        expectedSize: expectedSize,
        renewUrl: renewUrl,
        onProgress: onProgress,
        cancelToken: cancelToken,
      );
    }
    final key = target.path;
    final active = _playbackDownloads[key];
    if (active != null) {
      try {
        final file = await active;
        onProgress?.call(1);
        return file;
      } on DocumentFileException {
        if (renewUrl == null) rethrow;
      }
    }
    final download = _download(
      target,
      source,
      expectedSize: expectedSize,
      renewUrl: renewUrl,
      onProgress: onProgress,
      cancelToken: cancelToken,
      cacheForPlayback: true,
    );
    _playbackDownloads[key] = download;
    try {
      return await download;
    } finally {
      if (identical(_playbackDownloads[key], download)) {
        _playbackDownloads.remove(key);
      }
    }
  }

  Future<File> _download(
    File target,
    String source, {
    required int? expectedSize,
    required Future<String?> Function()? renewUrl,
    required void Function(double)? onProgress,
    required CancelToken? cancelToken,
    bool cacheForPlayback = false,
  }) async {
    final partial = File(
      '${target.path}.${DateTime.now().microsecondsSinceEpoch}.part',
    );
    Future<void> fetch(String url) => _dio.download(
      url,
      partial.path,
      options: cacheForPlayback
          ? Options(receiveTimeout: const Duration(seconds: 30))
          : null,
      cancelToken: cancelToken,
      deleteOnError: true,
      onReceiveProgress: (received, total) {
        final size = total > 0 ? total : (expectedSize ?? 0);
        if (size > 0) onProgress?.call((received / size).clamp(0, 1));
      },
    );

    try {
      try {
        await fetch(source);
      } on DioException catch (e) {
        if (CancelToken.isCancel(e)) rethrow;
        final status = e.response?.statusCode;
        final refused =
            status == 401 || status == 403 || status == 404 || status == 410;
        if (!refused || renewUrl == null) rethrow;
        final fresh = await renewUrl();
        if (fresh == null || fresh.isEmpty) {
          throw DocumentFileException(DocumentFailureKind.expired, e);
        }
        await fetch(fresh);
      }
      await partial.rename(target.path);
      if (cacheForPlayback) await _prunePlayback(target);
      return target;
    } on DocumentFileException {
      rethrow;
    } on DioException catch (e) {
      _logger.warning(
        'Document download failed',
        feature: 'Documents',
        data: {'status': e.response?.statusCode, 'type': e.type.name},
      );
      throw DocumentFileException(DocumentFailureKind.download, e);
    } on FileSystemException catch (e) {
      throw DocumentFileException(DocumentFailureKind.storage, e);
    } finally {
      try {
        if (await partial.exists()) await partial.delete();
      } on FileSystemException {
        // The platform may already have reclaimed the temporary directory.
      }
    }
  }

  Future<void> _prunePlayback(File newest) async {
    const maxBytes = 250 * 1024 * 1024;
    try {
      final root = newest.parent.parent.parent;
      final files = <(File, FileStat)>[];
      await for (final item in root.list(recursive: true, followLinks: false)) {
        if (item is File &&
            item.path != newest.path &&
            !item.path.endsWith('.part')) {
          files.add((item, await item.stat()));
        }
      }
      files.sort((a, b) => b.$2.modified.compareTo(a.$2.modified));
      var bytes = await newest.length();
      for (final (file, stat) in files) {
        if (bytes + stat.size <= maxBytes) {
          bytes += stat.size;
        } else {
          await file.delete();
        }
      }
    } on FileSystemException {
      // Another reader or the platform may have removed an entry.
    }
  }

  /// Opens [file] with the platform's default application.
  Future<void> open(File file, {String? mimeType}) async {
    if (isDesktop) {
      final opened = await launchUrl(Uri.file(file.path));
      if (!opened) {
        throw const DocumentFileException(DocumentFailureKind.noViewer);
      }
      return;
    }
    final result = await OpenFilex.open(file.path, type: mimeType);
    switch (result.type) {
      case ResultType.done:
        return;
      case ResultType.noAppToOpen:
      case ResultType.fileNotFound:
        throw DocumentFileException(
          DocumentFailureKind.noViewer,
          result.message,
        );
      case ResultType.permissionDenied:
      case ResultType.error:
        throw DocumentFileException(
          DocumentFailureKind.storage,
          result.message,
        );
    }
  }

  /// Desktop only: asks where to save a copy of [file].
  ///
  /// Returns the chosen path, or `null` when the user cancels.
  Future<String?> saveCopy(File file, {required String suggestedName}) async {
    final location = await getSaveLocation(
      suggestedName: safeFileName(suggestedName),
    );
    if (location == null) return null;
    try {
      await file.copy(location.path);
      return location.path;
    } on FileSystemException catch (e) {
      throw DocumentFileException(DocumentFailureKind.storage, e);
    }
  }
}
