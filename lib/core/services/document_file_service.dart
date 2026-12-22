import 'dart:io';

import 'dart:ui' show Rect;

import 'package:dio/dio.dart';
import 'package:file_selector/file_selector.dart';
import 'package:gal/gal.dart';
import 'package:open_filex/open_filex.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../storage/chat_storage.dart';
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

  /// The user refused access to the photo library.
  galleryDenied,
}

/// What became of a file the user asked to keep.
enum KeptFile {
  /// Copied where the user chose (desktop save dialog).
  saved,

  /// Added to the device's photo library.
  savedToGallery,

  /// Handed to the share sheet, where the user picks where it goes.
  shared,

  /// The user closed the dialog or the share sheet.
  cancelled,
}

/// Writes a picture or a video into the device's photo library.
typedef GalleryWriter = Future<void> Function(String path, {bool isVideo});

/// Opens the platform share sheet on a file, and reports whether the user
/// picked a destination.
typedef FileSharer =
    Future<bool> Function(
      String path, {
      required String name,
      String? mimeType,
      Rect? origin,
    });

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
/// therefore downloaded into the app's own storage and kept for good (no
/// extra storage permission or sandbox entitlement needed), then:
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
    GalleryWriter? gallery,
    FileSharer? share,
  }) : _dio =
           dio ?? Dio(BaseOptions(connectTimeout: const Duration(seconds: 15))),
       _cacheRoot = cacheRoot ?? _permanentRoot,
       _gallery = gallery ?? _writeToGallery,
       _share = share ?? _shareFile;

  final GalleryWriter _gallery;
  final FileSharer _share;

  final bool isDesktop;

  /// A bare client: signed URLs carry their own authorization, and sending
  /// the API bearer token to the storage host would leak it.
  final Dio _dio;
  final Future<Directory> Function() _cacheRoot;
  Future<Directory>? _resolvedRoot;

  /// Received files are kept for good, like the thread history: a file is
  /// downloaded once, then opened or played from the device.
  static Future<Directory> _permanentRoot() async {
    final root = await chatStorageRoot();
    await adoptLegacyFolder(root, 'chat_documents');
    await adoptLegacyFolder(root, 'chat_playback');
    return root;
  }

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
      final root = await (_resolvedRoot ??= _cacheRoot());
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
        // Another reader may already have removed the partial file.
      }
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

  /// Keeps a copy of a received file outside the app, the way each platform
  /// expects it:
  /// - desktop: a save dialog;
  /// - mobile, pictures and videos: the photo library, like other messengers;
  /// - mobile, other documents: the share sheet, which offers "Save to Files"
  ///   on iOS and the installed file managers and storage apps on Android.
  ///
  /// [origin] anchors the share sheet's popover on iPad.
  Future<KeptFile> keep(
    File file, {
    required String name,
    String? mimeType,
    Rect? origin,
  }) async {
    if (isDesktop) {
      return await saveCopy(file, suggestedName: name) == null
          ? KeptFile.cancelled
          : KeptFile.saved;
    }
    final type = (mimeType ?? '').toLowerCase();
    final isVideo = type.startsWith('video/');
    if (type.startsWith('image/') || isVideo) {
      try {
        await _gallery(file.path, isVideo: isVideo);
        return KeptFile.savedToGallery;
      } on DocumentFileException {
        rethrow;
      } catch (e) {
        throw DocumentFileException(DocumentFailureKind.storage, e);
      }
    }
    try {
      final shared = await _share(
        file.path,
        name: safeFileName(name),
        mimeType: mimeType,
        origin: origin,
      );
      return shared ? KeptFile.shared : KeptFile.cancelled;
    } catch (e) {
      throw DocumentFileException(DocumentFailureKind.storage, e);
    }
  }

  static Future<void> _writeToGallery(
    String path, {
    bool isVideo = false,
  }) async {
    if (!await Gal.hasPermission() && !await Gal.requestPermission()) {
      throw const DocumentFileException(DocumentFailureKind.galleryDenied);
    }
    try {
      isVideo ? await Gal.putVideo(path) : await Gal.putImage(path);
    } on GalException catch (e) {
      throw DocumentFileException(
        e.type == GalExceptionType.permissionDenied
            ? DocumentFailureKind.galleryDenied
            : DocumentFailureKind.storage,
        e,
      );
    }
  }

  static Future<bool> _shareFile(
    String path, {
    required String name,
    String? mimeType,
    Rect? origin,
  }) async {
    final result = await SharePlus.instance.share(
      ShareParams(
        files: [XFile(path, name: name, mimeType: mimeType)],
        sharePositionOrigin: origin,
      ),
    );
    return result.status != ShareResultStatus.dismissed;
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
