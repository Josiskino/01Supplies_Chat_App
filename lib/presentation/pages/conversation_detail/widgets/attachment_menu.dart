import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../config/theme/design_tokens.dart';
import '../../../../core/providers/media/media_provider.dart';
import '../../../../core/utils/document_attachment_policy.dart';
import '../../../../core/utils/localization_helper.dart';
import '../../../../core/utils/video_attachment_policy.dart';

typedef AttachmentChoice = ({String label, IconData icon, VoidCallback action});

/// A scrollable grid avoids pushing the last actions below the bottom-sheet
/// limit as the available attachment types grow.
class AttachmentMenu extends StatelessWidget {
  const AttachmentMenu({super.key, required this.choices});

  final List<AttachmentChoice> choices;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              LocalizationHelper.of(context).chatAttachTitle,
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: DesignTokens.spaceM),
            LayoutBuilder(
              builder: (context, constraints) {
                final scale = MediaQuery.textScalerOf(context).scale(13) / 13;
                final columns = (constraints.maxWidth / (98 * scale))
                    .floor()
                    .clamp(1, 4);
                return Wrap(
                  children: [
                    for (final choice in choices)
                      SizedBox(
                        width: constraints.maxWidth / columns,
                        child: InkWell(
                          onTap: () => Navigator.of(context).pop(choice.action),
                          borderRadius: BorderRadius.circular(12),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              vertical: 12,
                              horizontal: 4,
                            ),
                            child: Column(
                              children: [
                                Icon(
                                  choice.icon,
                                  size: 26,
                                  color: theme.colorScheme.primary,
                                ),
                                const SizedBox(height: DesignTokens.spaceS),
                                Text(
                                  choice.label,
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.labelMedium,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// Nothing leaves the device before the explicit confirmation. The preview
/// uses the system viewer, just like documents already present in a thread.
class AttachmentConfirmation extends ConsumerStatefulWidget {
  const AttachmentConfirmation({
    super.key,
    required this.file,
    required this.size,
    required this.video,
  });

  final XFile file;
  final int size;
  final bool video;

  @override
  ConsumerState<AttachmentConfirmation> createState() =>
      _AttachmentConfirmationState();
}

class _AttachmentConfirmationState
    extends ConsumerState<AttachmentConfirmation> {
  bool _opening = false;
  bool _failed = false;

  Future<void> _preview(String mime) async {
    setState(() {
      _opening = true;
      _failed = false;
    });
    try {
      await ref
          .read(documentFileServiceProvider)
          .open(File(widget.file.path), mimeType: mime);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationHelper.of(context);
    final theme = Theme.of(context);
    final extension = DocumentAttachmentPolicy.extensionOf(widget.file.name);
    final mime = (widget.video
        ? VideoAttachmentPolicy.mimeTypes
        : DocumentAttachmentPolicy.mimeTypes)[extension];
    final limit = widget.video
        ? VideoAttachmentPolicy.maxBytes
        : DocumentAttachmentPolicy.maxBytes;
    final error = widget.size <= 0
        ? l10n.chatDocumentEmpty
        : widget.size > limit
        ? l10n.chatDocumentTooLarge(limit ~/ (1024 * 1024))
        : mime == null
        ? (widget.video
              ? l10n.chatVideoUnsupported
              : l10n.chatDocumentUnsupported)
        : null;
    final size = DocumentAttachmentPolicy.readableSize(
      widget.size,
      localeName: l10n.localeName,
      units: (
        b: l10n.chatFileSizeBytes,
        kb: l10n.chatFileSizeKb,
        mb: l10n.chatFileSizeMb,
      ),
    );
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              widget.video
                  ? Icons.video_file_outlined
                  : Icons.insert_drive_file_outlined,
              color: theme.colorScheme.primary,
              size: 36,
            ),
            const SizedBox(height: DesignTokens.spaceM),
            Text(
              widget.file.name,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleSmall,
            ),
            Text(size, style: theme.textTheme.bodySmall),
            if (error != null || _failed)
              Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: DesignTokens.spaceM,
                ),
                child: Text(
                  error ?? l10n.chatDocumentNoViewer,
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ),
            if (error == null && mime != null)
              TextButton.icon(
                onPressed: _opening ? null : () => _preview(mime),
                icon: Icon(
                  widget.video
                      ? Icons.play_circle_outline
                      : Icons.visibility_outlined,
                ),
                label: Text(l10n.composeToolsPreview),
              ),
            Wrap(
              spacing: DesignTokens.spaceM,
              children: [
                OutlinedButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  child: Text(l10n.cancel),
                ),
                if (error == null)
                  FilledButton.icon(
                    onPressed: _opening
                        ? null
                        : () => Navigator.of(context).pop(true),
                    icon: const Icon(Icons.send_outlined),
                    label: Text(l10n.chatPhotoSend),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
