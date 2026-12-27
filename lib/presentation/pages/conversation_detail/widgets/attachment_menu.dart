import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../config/theme/design_tokens.dart';
import '../../../../core/providers/media/media_provider.dart';
import '../../../../core/utils/document_attachment_policy.dart';
import '../../../../core/utils/localization_helper.dart';
import '../../../../core/utils/video_attachment_policy.dart';

typedef AttachmentChoice = ({
  String label,
  IconData icon,
  Color color,
  VoidCallback? action,
});

/// One colour per kind of attachment, so that each action is found by its
/// colour as much as by its icon. A single brand colour on every icon made
/// the grid read as one block.
abstract final class AttachmentColors {
  static const gallery = Color(0xFF007BFC);
  static const camera = Color(0xFFFF2E74);
  static const document = Color(0xFF7F66FF);
  static const video = Color(0xFFE8505B);
  static const location = Color(0xFF1DAA61);
  static const liveLocation = Color(0xFF00A5A0);
  static const contact = Color(0xFF009DE2);
  static const scan = Color(0xFFFF8A00);
  static const template = Color(0xFF3547BF);
}

/// A scrollable grid avoids pushing the last actions below the bottom-sheet
/// limit as the available attachment types grow.
class AttachmentMenu extends StatelessWidget {
  const AttachmentMenu({super.key, required this.choices, this.notice});

  final List<AttachmentChoice> choices;

  /// Why some of the choices cannot be used now.
  final String? notice;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 20),
        child: Semantics(
          label: LocalizationHelper.of(context).chatAttachTitle,
          container: true,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final scale = MediaQuery.textScalerOf(context).scale(13) / 13;
              final columns = (constraints.maxWidth / (86 * scale))
                  .floor()
                  .clamp(1, 4);
              final grid = Wrap(
                runSpacing: 6,
                children: [
                  for (final choice in choices)
                    SizedBox(
                      width: constraints.maxWidth / columns,
                      child: InkWell(
                        onTap: choice.action == null
                            ? null
                            : () => Navigator.of(context).pop(choice.action),
                        borderRadius: BorderRadius.circular(16),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: 10,
                            horizontal: 4,
                          ),
                          child: Column(
                            children: [
                              Container(
                                width: 64,
                                height: 44,
                                decoration: BoxDecoration(
                                  color: dark
                                      ? Colors.white.withValues(alpha: .06)
                                      : Colors.white,
                                  borderRadius: BorderRadius.circular(22),
                                  border: Border.all(
                                    color: theme.colorScheme.onSurface
                                        .withValues(alpha: dark ? .14 : .1),
                                  ),
                                ),
                                child: Icon(
                                  choice.icon,
                                  size: 24,
                                  color: choice.action == null
                                      ? theme.disabledColor
                                      : choice.color,
                                ),
                              ),
                              const SizedBox(height: DesignTokens.spaceS),
                              Text(
                                choice.label,
                                textAlign: TextAlign.center,
                                maxLines: 2,
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: choice.action == null
                                      ? theme.disabledColor
                                      : DesignTokens.getTextColorWithOpacity(
                                          context,
                                          0.8,
                                        ),
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              );
              final notice = this.notice;
              if (notice == null) return grid;
              return Column(
                children: [
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.fromLTRB(4, 0, 4, 12),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.secondary.withValues(alpha: .12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.schedule_rounded,
                          size: 20,
                          color: theme.colorScheme.secondary,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            notice,
                            style: theme.textTheme.bodySmall?.copyWith(
                              height: 1.35,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  grid,
                ],
              );
            },
          ),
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
