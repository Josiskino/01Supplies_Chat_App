abstract final class VideoAttachmentPolicy {
  static const maxBytes = 100 * 1024 * 1024;
  static const mimeTypes = {
    'mp4': 'video/mp4',
    'mov': 'video/quicktime',
    'mpeg': 'video/mpeg',
    'mpg': 'video/mpeg',
    'avi': 'video/x-msvideo',
    'webm': 'video/webm',
    'mkv': 'video/x-matroska',
  };
}
