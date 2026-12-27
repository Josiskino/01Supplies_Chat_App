import 'package:flutter/material.dart';

import '../../../../config/theme/design_tokens.dart';
import '../../../widgets/photo/image_source.dart';

/// A sticker, animated or not, on its transparent background.
class StickerImage extends StatelessWidget {
  const StickerImage({super.key, required this.path, this.size});

  /// Null while the file is on its way.
  final String? path;
  final double? size;

  @override
  Widget build(BuildContext context) {
    final waiting = Center(
      child: Icon(
        Icons.sticky_note_2_outlined,
        size: 32,
        color: DesignTokens.getTextColorWithOpacity(context, .3),
      ),
    );
    final source = path;
    return SizedBox.square(
      dimension: size,
      child: source == null || source.startsWith('/whatsapp/')
          ? waiting
          : Image(
              image: imageProviderFor(source),
              gaplessPlayback: true,
              semanticLabel: 'Sticker',
              errorBuilder: (_, _, _) => waiting,
            ),
    );
  }
}

/// A sticker in a conversation, with its time in a small label under it.
class StickerMessage extends StatelessWidget {
  const StickerMessage({
    super.key,
    required this.path,
    required this.alignEnd,
    this.onTap,
    this.onMissing,
    this.meta,
  });

  final String path;
  final bool alignEnd;
  final VoidCallback? onTap;

  /// Touched while its file is not on the device.
  final VoidCallback? onMissing;
  final Widget? meta;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: alignEnd
        ? CrossAxisAlignment.end
        : CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: path.startsWith('/whatsapp/') ? onMissing : onTap,
        child: StickerImage(path: path, size: 150),
      ),
      if (meta case final label?)
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: .45),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              child: label,
            ),
          ),
        ),
    ],
  );
}
