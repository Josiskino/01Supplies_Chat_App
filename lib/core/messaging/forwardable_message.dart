import '../../domain/entity/messaging/message_attachment_entity.dart';
import '../../domain/entity/messaging/message_entity.dart';
import '../services/document_file_service.dart';
import '../utils/document_attachment_policy.dart';
import '../utils/video_attachment_policy.dart';

/// The name a forwarded file is uploaded with: always with its extension.
String forwardFileName(MessageAttachmentEntity file) {
  final name = file.displayName;
  if (MessageAttachmentEntity(url: '', name: name).extension.isNotEmpty) {
    return name;
  }
  return '$name.${_forwardExtension(file)!}';
}

extension ForwardableMessage on MessageEntity {
  List<MessageAttachmentEntity> get forwardAttachments {
    final knownUrls = attachmentDetails.map((file) => file.url).toSet();
    return [
      ...attachmentDetails,
      for (final (index, url) in attachments.indexed)
        if (!knownUrls.contains(url))
          MessageAttachmentEntity(
            url: url,
            mediaId:
                attachmentDetails.isEmpty && index < attachmentMediaIds.length
                ? attachmentMediaIds[index]
                : null,
          ),
    ];
  }

  bool get canForward {
    if (isDeleted || isPending || isFailed || type == MessageType.system) {
      return false;
    }
    final files = forwardAttachments;
    if (files.isEmpty) {
      return type == MessageType.text &&
          attachmentMediaIds.isEmpty &&
          content.trim().isNotEmpty;
    }
    if (files.length > 10 ||
        files.length < attachmentMediaIds.length ||
        (type == MessageType.audio && files.length != 1)) {
      return false;
    }
    return files.every((file) {
      final uri = Uri.tryParse(file.url);
      if (file.unavailable ||
          uri == null ||
          uri.host.isEmpty ||
          uri.userInfo.isNotEmpty ||
          DocumentFileService.isLocal(file.url)) {
        return false;
      }
      final maxSize = switch (file.kind) {
        AttachmentKind.image => 10 * 1024 * 1024,
        AttachmentKind.audio => 25 * 1024 * 1024,
        AttachmentKind.video => VideoAttachmentPolicy.maxBytes,
        AttachmentKind.document => DocumentAttachmentPolicy.maxBytes,
      };
      if (file.size case final size? when size <= 0 || size > maxSize) {
        return false;
      }
      return switch (file.kind) {
            AttachmentKind.image =>
              type == MessageType.text || type == MessageType.image,
            AttachmentKind.audio =>
              type == MessageType.audio || type == MessageType.file,
            AttachmentKind.video ||
            AttachmentKind.document => type == MessageType.file,
          } &&
          _forwardExtension(file) != null;
    });
  }
}

// Resolve extensionless signed URLs from the media metadata. Never rename
// an unknown file type as a JPEG or send an unsupported local file.
String? _forwardExtension(MessageAttachmentEntity file) {
  final formats = switch (file.kind) {
    AttachmentKind.video => VideoAttachmentPolicy.mimeTypes,
    AttachmentKind.document => DocumentAttachmentPolicy.mimeTypes,
    AttachmentKind.audio => const {
      'm4a': 'audio/mp4',
      'aac': 'audio/aac',
      'mp3': 'audio/mpeg',
      'ogg': 'audio/ogg',
      'wav': 'audio/wav',
      'amr': 'audio/amr',
      'flac': 'audio/flac',
      'webm': 'audio/webm',
      '3gp': 'audio/3gpp',
    },
    AttachmentKind.image => const {
      'jpg': 'image/jpeg',
      'jpeg': 'image/jpeg',
      'png': 'image/png',
      'webp': 'image/webp',
      'avif': 'image/avif',
      'gif': 'image/gif',
      'bmp': 'image/bmp',
      'tiff': 'image/tiff',
      'svg': 'image/svg+xml',
    },
  };
  if (file.extension.isNotEmpty) {
    return formats.containsKey(file.extension) ? file.extension : null;
  }
  final mime = file.mimeType?.toLowerCase().split(';').first.trim();
  if (mime == null && file.kind == AttachmentKind.image) return 'jpg';
  return formats.entries.where((entry) => entry.value == mime).firstOrNull?.key;
}
