import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../domain/entity/messaging/message_attachment_entity.dart';
import '../../../domain/entity/messaging/message_entity.dart';
import '../../services/document_file_service.dart';
import '../../utils/preferences.dart';
import 'media_provider.dart';

part 'received_photo_saver.g.dart';

/// Whether pictures received in a thread go to the photo library by
/// themselves. On by default, like other messengers; the setting is per
/// device.
@Riverpod(keepAlive: true)
class AutoSaveReceivedPhotos extends _$AutoSaveReceivedPhotos {
  static const storageKey = 'received_photos_auto_save';

  @override
  bool build() {
    unawaited(_restore());
    return true;
  }

  Future<void> _restore() async {
    final stored = await SharedPreferencesHelper.getBoolValue(storageKey);
    if (ref.mounted && stored != null) state = stored;
  }

  Future<void> set(bool value) async {
    state = value;
    await SharedPreferencesHelper.setBoolValue(storageKey, value);
  }
}

/// Saves received pictures to the photo library once each, as they are seen
/// in a thread.
///
/// Only pictures received after this device first used the feature are
/// saved: opening an old conversation must not pour its whole history into
/// the reader's gallery. A picture that could not be downloaded (no network)
/// is retried the next time it is shown; a refused photo library access stops
/// the attempts until the app restarts, so the system is not asked again for
/// every picture.
class ReceivedPhotoSaver {
  ReceivedPhotoSaver({
    required DocumentFileService files,
    required bool Function() enabled,
    DateTime Function()? clock,
  }) : _files = files,
       _enabled = enabled,
       _clock = clock ?? DateTime.now;

  static const sinceKey = 'received_photos_since';
  static const savedKey = 'received_photos_saved';

  /// Keys of saved pictures kept on disk; older ones are forgotten first.
  static const maxRemembered = 500;

  final DocumentFileService _files;
  final bool Function() _enabled;
  final DateTime Function() _clock;
  final _inFlight = <String>{};
  Future<({DateTime since, List<String> saved})>? _state;
  bool _denied = false;

  /// Stable identity of a picture: its media id when known, else its URL
  /// path (the signature query string changes on every renewal).
  @visibleForTesting
  static String keyOf(String owner, MessageAttachmentEntity picture) {
    final id = picture.mediaId;
    if (id != null && id.isNotEmpty) return '$owner|$id';
    return '$owner|${Uri.tryParse(picture.url)?.path ?? picture.url}';
  }

  /// Received pictures of [message], with or without server metadata.
  static List<MessageAttachmentEntity> picturesOf(MessageEntity message) {
    final known = message.attachmentDetails.map((file) => file.url).toSet();
    return [
      ...message.attachmentDetails,
      for (final url in message.attachments)
        if (!known.contains(url)) MessageAttachmentEntity(url: url),
    ].where((file) {
      return file.kind == AttachmentKind.image &&
          !file.unavailable &&
          file.url.isNotEmpty &&
          !DocumentFileService.isLocal(file.url);
    }).toList();
  }

  Future<({DateTime since, List<String> saved})> _load() =>
      _state ??= () async {
        final stored = DateTime.tryParse(
          await SharedPreferencesHelper.getValue(sinceKey),
        );
        final since = stored ?? _clock().toUtc();
        if (stored == null) {
          await SharedPreferencesHelper.setValue(
            sinceKey,
            since.toIso8601String(),
          );
        }
        final raw = await SharedPreferencesHelper.getValue(savedKey);
        return (
          since: since,
          saved: raw.isEmpty ? <String>[] : raw.split('\n'),
        );
      }();

  /// Saves the new received pictures among [messages].
  ///
  /// [renewUrl] provides a fresh signed URL for a media id whose link has
  /// expired.
  Future<void> consider(
    Iterable<MessageEntity> messages, {
    required String owner,
    Future<String?> Function(String mediaId)? renewUrl,
  }) async {
    if (_files.isDesktop || _denied || !_enabled()) return;
    final candidates = messages
        .where(
          (m) =>
              m.senderId != owner &&
              !m.isPending &&
              !m.isFailed &&
              !m.isDeleted,
        )
        .toList();
    if (candidates.every((m) => picturesOf(m).isEmpty)) return;
    final state = await _load();
    for (final message in candidates) {
      if (message.sentAt.isBefore(state.since)) continue;
      for (final picture in picturesOf(message)) {
        final key = keyOf(owner, picture);
        if (state.saved.contains(key) || !_inFlight.add(key)) continue;
        try {
          if (_denied || !_enabled()) return;
          await _save(picture, renewUrl);
          state.saved.add(key);
          if (state.saved.length > maxRemembered) {
            state.saved.removeRange(0, state.saved.length - maxRemembered);
          }
          await SharedPreferencesHelper.setValue(
            savedKey,
            state.saved.join('\n'),
          );
        } on DocumentFileException catch (e) {
          if (e.kind == DocumentFailureKind.galleryDenied) _denied = true;
          // Other failures (offline, expired link) retry on the next view.
        } catch (_) {
          // Same: a missed save is retried, never reported mid-reading.
        } finally {
          _inFlight.remove(key);
        }
      }
    }
  }

  Future<void> _save(
    MessageAttachmentEntity picture,
    Future<String?> Function(String mediaId)? renewUrl,
  ) async {
    final mediaId = picture.mediaId;
    final name = _withImageExtension(picture.displayName);
    final file = await _files.obtain(
      source: picture.url,
      fileName: name,
      mediaId: mediaId,
      expectedSize: picture.size,
      renewUrl: mediaId == null || renewUrl == null
          ? null
          : () => renewUrl(mediaId),
    );
    await _files.keep(
      file,
      name: name,
      mimeType: picture.mimeType ?? 'image/jpeg',
    );
  }

  /// The photo library recognises a format by its extension.
  static String _withImageExtension(String name) =>
      RegExp(
        r'\.(jpe?g|png|gif|webp|heic|heif)$',
        caseSensitive: false,
      ).hasMatch(name)
      ? name
      : '$name.jpg';
}

@Riverpod(keepAlive: true)
ReceivedPhotoSaver receivedPhotoSaver(Ref ref) => ReceivedPhotoSaver(
  files: ref.watch(documentFileServiceProvider),
  enabled: () => ref.read(autoSaveReceivedPhotosProvider),
);
