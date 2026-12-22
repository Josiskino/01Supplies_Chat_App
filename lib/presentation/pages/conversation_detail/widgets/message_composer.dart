import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:file_selector/file_selector.dart' as files;
import 'package:image_picker/image_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:iconsax/iconsax.dart';
import 'package:path_provider/path_provider.dart';

import '../../../../config/theme/apple_type.dart';
import '../../../../config/theme/design_tokens.dart';
import '../../../../core/constants/app_ui_route.dart';
import '../../../../core/platform/platform_ui_provider.dart';
import '../../../../core/utils/chat_link.dart';
import '../../../../core/utils/document_attachment_policy.dart';
import '../../../../core/utils/localization_helper.dart';
import '../../../../core/utils/video_attachment_policy.dart';
import '../../../shared/models/conversation_view_data.dart';
import '../photo_draft/photo_draft_screen.dart';
import '../photo_draft/photo_export.dart';
import '../photo_draft/photo_markup.dart';
import 'attachment_menu.dart';
import 'chat_link_preview.dart';
import 'composer_tools.dart';
import 'voice_capture_gesture.dart';

/// Zone de saisie d'un message, présentation mobile.
///
/// Reprend la barre de Messages : un bouton rond `+` à gauche, un champ en pilule
/// bordé, et une action à droite qui bascule du micro au bouton d'envoi dès que
/// du texte est saisi.
class MessageComposer extends ConsumerStatefulWidget {
  const MessageComposer({
    super.key,
    this.onSend,
    this.placeholder,
    this.replyTo,
    this.onCancelReply,
    this.onRecordVoice,
    this.voiceGesture,
    this.onPickImages,
    this.onSendPhotos,
    this.onPickDocument,
    this.onPickVideo,
    this.onShareLocation,
    this.onShareLiveLocation,
    this.onTyping,
    this.initialText = '',
    this.onDraftChanged,
    this.restorationId,
  });

  final Future<bool> Function(String)? onSend;
  final ValueChanged<bool>? onTyping;
  final String initialText;
  final ValueChanged<String>? onDraftChanged;
  final String? restorationId;
  final String? placeholder;

  /// Message cité au-dessus du champ, quand une réponse est en cours.
  final ChatReplyPreview? replyTo;
  final VoidCallback? onCancelReply;

  /// Bascule vers la barre d'enregistrement. Sans callback, le micro reste un
  /// repère inerte.
  final VoidCallback? onRecordVoice;
  final VoiceCaptureGesture? voiceGesture;

  /// Sends selected photos after their preview is confirmed.
  final ValueChanged<List<String>>? onPickImages;
  final void Function(List<String> paths, String caption)? onSendPhotos;

  /// Sends a document (PDF, Office file…) chosen in the file picker.
  final ValueChanged<XFile>? onPickDocument;
  final ValueChanged<XFile>? onPickVideo;

  /// "Send my location" entry of the attachment sheet; null hides it (the
  /// platform cannot locate the device).
  final VoidCallback? onShareLocation;
  final VoidCallback? onShareLiveLocation;

  @override
  ConsumerState<MessageComposer> createState() => _MessageComposerState();
}

/// Hauteur partagée par le champ et les boutons ronds.
///
/// Sans hauteur commune, un bouton de 34 px à côté d'un champ de 38 px paraît
/// décalé même en alignant les bases : c'est l'écart entre les deux centres
/// optiques que l'œil remarque.
const double _controlHeight = 38;

class _MessageComposerState extends ConsumerState<MessageComposer>
    with RestorationMixin {
  final _controller = TextEditingController();
  late final RestorableString _restoredDraft;
  bool _draftRegistered = false;
  final _focusNode = FocusNode();
  bool _hasText = false;
  bool _sending = false;
  bool _scanning = false;

  @override
  void initState() {
    super.initState();
    _restoredDraft = RestorableString(widget.initialText);
    // Écouter le contrôleur plutôt que `onChanged` : la bascule micro/envoi doit
    // aussi suivre un collage ou un effacement programmatique.
    _controller.text = widget.initialText;
    _hasText = widget.initialText.trim().isNotEmpty;
    _controller.addListener(_onTextChanged);
  }

  void _onTextChanged() {
    if (_draftRegistered) _restoredDraft.value = _controller.text;
    final hasText = _controller.text.trim().isNotEmpty;
    widget.onTyping?.call(hasText);
    widget.onDraftChanged?.call(_controller.text);
    if (hasText != _hasText) {
      setState(() => _hasText = hasText);
    }
  }

  @override
  String? get restorationId => widget.restorationId;

  @override
  void restoreState(RestorationBucket? oldBucket, bool initialRestore) {
    registerForRestoration(_restoredDraft, 'draft');
    _draftRegistered = true;
    _controller.removeListener(_onTextChanged);
    _controller.text = _restoredDraft.value;
    _hasText = _controller.text.trim().isNotEmpty;
    _controller.addListener(_onTextChanged);
    final restoredText = _controller.text;
    if (restoredText != widget.initialText) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _controller.text == restoredText) {
          widget.onDraftChanged?.call(restoredText);
        }
      });
    }
  }

  @override
  void didUpdateWidget(covariant MessageComposer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialText != widget.initialText &&
        _controller.text != widget.initialText) {
      // External restoration is already represented in provider state. Do not
      // echo it back into Riverpod while this widget is being rebuilt.
      _controller.removeListener(_onTextChanged);
      _controller.value = TextEditingValue(
        text: widget.initialText,
        selection: TextSelection.collapsed(offset: widget.initialText.length),
      );
      _hasText = widget.initialText.trim().isNotEmpty;
      if (_draftRegistered) {
        _restoredDraft.value = widget.initialText;
      }
      _controller.addListener(_onTextChanged);
    }
  }

  @override
  void dispose() {
    widget.onTyping?.call(false);
    _controller.removeListener(_onTextChanged);
    _controller.dispose();
    _restoredDraft.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _applyDraft(TextEditingValue value) {
    _controller.value = value;
    _focusNode.requestFocus();
  }

  Widget _selectionMenu(BuildContext context, EditableTextState editable) {
    final l10n = AppLocalizations.of(context);
    final value = editable.textEditingValue;
    return AdaptiveTextSelectionToolbar.buttonItems(
      anchors: editable.contextMenuAnchors,
      buttonItems: [
        ...editable.contextMenuButtonItems,
        if (l10n != null && !value.selection.isCollapsed)
          for (final (label, marker) in [
            (l10n.composeToolsBold, '*'),
            (l10n.composeToolsItalic, '_'),
            (l10n.composeToolsStrike, '~'),
          ])
            ContextMenuButtonItem(
              label: label,
              onPressed: () {
                editable.hideToolbar();
                if (value.text != _controller.text) return;
                _applyDraft(insertDraft(value, marker, wrap: true));
              },
            ),
      ],
    );
  }

  Future<void> _openTools() async {
    final before = _controller.value;
    final tool = await showModalBottomSheet<DraftTool>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * .72,
      ),
      builder: (_) => const ComposerToolsSheet(),
    );
    if (!mounted || tool == null || before.text != _controller.text) return;
    if (tool.text == '/') {
      final next = before.text.isEmpty || before.text.endsWith('\n')
          ? '/'
          : '\n/';
      _applyDraft(
        insertDraft(
          before.copyWith(
            selection: TextSelection.collapsed(offset: before.text.length),
          ),
          next,
        ),
      );
      return;
    }
    _applyDraft(insertDraft(before, tool.text, wrap: tool.wrap));
  }

  Future<void> _pickContact() async {
    final before = _controller.value;
    final contact = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * .88,
      ),
      builder: (_) => const ComposerContactSheet(),
    );
    if (!mounted || contact == null || before.text != _controller.text) return;
    _applyDraft(insertDraft(before, contact));
  }

  Future<void> _openAttachments(BuildContext context) async {
    if (_scanning) return;
    final platform = ref.read(platformUiProvider).platform;
    final l10n = LocalizationHelper.of(context);
    final mobile = platform.isMobile;
    final canSendPhotos =
        widget.onPickImages != null || widget.onSendPhotos != null;
    final choices = <AttachmentChoice>[
      if (canSendPhotos)
        (
          label: mobile
              ? l10n.chatAttachPhotoLibrary
              : l10n.chatAttachChooseImages,
          icon: platform.isApple
              ? CupertinoIcons.photo_fill_on_rectangle_fill
              : Icons.photo_library_rounded,
          color: AttachmentColors.gallery,
          action: () => _pickImages(camera: false),
        ),
      if (mobile && canSendPhotos)
        (
          label: l10n.chatAttachCamera,
          icon: platform.isApple
              ? CupertinoIcons.camera_fill
              : Icons.photo_camera_rounded,
          color: AttachmentColors.camera,
          action: () => _pickImages(camera: true),
        ),
      if (widget.onPickDocument != null)
        (
          label: mobile
              ? l10n.chatAttachDocument
              : l10n.chatAttachChooseDocument,
          icon: platform.isApple
              ? CupertinoIcons.doc_text_fill
              : Icons.description_rounded,
          color: AttachmentColors.document,
          action: () => _pickDocument(context),
        ),
      if (widget.onPickVideo != null)
        (
          label: l10n.chatAttachVideo,
          icon: platform.isApple
              ? CupertinoIcons.video_camera_solid
              : Icons.videocam_rounded,
          color: AttachmentColors.video,
          action: () => _pickVideo(context, isMobile: mobile),
        ),
      if (widget.onShareLocation case final share?)
        (
          label: l10n.chatShareLocation,
          icon: platform.isApple
              ? CupertinoIcons.location_solid
              : Icons.location_on_rounded,
          color: AttachmentColors.location,
          action: share,
        ),
      if (widget.onShareLiveLocation case final share?)
        (
          label: l10n.composeToolsLive,
          icon: Icons.share_location_rounded,
          color: AttachmentColors.liveLocation,
          action: share,
        ),
      if (widget.onSend != null)
        (
          label: l10n.composeToolsContact,
          icon: Icons.person_rounded,
          color: AttachmentColors.contact,
          action: _pickContact,
        ),
      if (mobile && widget.onPickDocument != null)
        (
          label: l10n.composeToolsScan,
          icon: Icons.document_scanner_rounded,
          color: AttachmentColors.scan,
          action: _scanDocument,
        ),
    ];
    if (choices.isEmpty) return;
    final action = await showModalBottomSheet<VoidCallback>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * .80,
      ),
      builder: (_) => AttachmentMenu(choices: choices),
    );
    if (mounted) action?.call();
  }

  Future<bool> _confirmFile(XFile file, {bool video = false}) async {
    final size = await file.length();
    if (!mounted) return false;
    final accepted = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) =>
          AttachmentConfirmation(file: file, size: size, video: video),
    );
    return mounted && accepted == true;
  }

  Future<void> _scanDocument() async {
    if (_scanning) return;
    Directory? folder;
    var submitted = false;
    try {
      final source = await ImagePicker().pickImage(
        source: ImageSource.camera,
        maxWidth: 2200,
        maxHeight: 2200,
      );
      if (!mounted || source == null) return;
      setState(() => _scanning = true);
      folder = await (await getTemporaryDirectory()).createTemp('chat-scan-');
      final image = await loadDraftImage(source.path, maxSide: 2048);
      final File pdf;
      try {
        pdf = await createScanPdf(image, folder);
      } finally {
        image.dispose();
      }
      if (!mounted) return;
      setState(() => _scanning = false);
      final file = XFile(pdf.path, mimeType: 'application/pdf');
      if (await _confirmFile(file) && widget.onPickDocument != null) {
        submitted = true;
        widget.onPickDocument!(file);
      }
    } catch (_) {
      if (mounted) {
        ref
            .read(platformUiProvider)
            .overlays
            .notify(
              context: context,
              message: LocalizationHelper.of(context).composeToolsScanFailed,
              isError: true,
            );
      }
    } finally {
      if (mounted && _scanning) setState(() => _scanning = false);
      if (folder != null && !submitted) {
        try {
          await folder.delete(recursive: true);
        } on FileSystemException {
          // The OS will reclaim the unused scan from its temporary folder.
        }
      }
    }
  }

  Future<void> _pickImages({required bool camera}) async {
    final overlays = ref.read(platformUiProvider).overlays;
    final l10n = LocalizationHelper.of(context);
    try {
      final picker = ImagePicker();
      final files = camera
          ? <XFile>[?await picker.pickImage(source: ImageSource.camera)]
          : await picker.pickMultiImage(limit: 10);
      if (!mounted || files.isEmpty) return;
      if (files.length > 10) {
        overlays.notify(
          context: context,
          message: l10n.chatPhotoTooMany,
          isError: true,
        );
        return;
      }
      final confirmed = await context.push<PhotoDraftResult>(
        AppUiRoute.photoDraft,
        extra: files.map((file) => file.path).toList(growable: false),
      );
      if (!mounted || confirmed == null) return;
      if (widget.onSendPhotos case final send?) {
        send(confirmed.paths, confirmed.caption);
      } else {
        widget.onPickImages?.call(confirmed.paths);
      }
    } catch (_) {
      if (!mounted) return;
      overlays.notify(
        context: context,
        message: l10n.chatPhotoOpenFailed,
        isError: true,
      );
    }
  }

  Future<void> _pickVideo(
    BuildContext context, {
    required bool isMobile,
  }) async {
    final overlays = ref.read(platformUiProvider).overlays;
    final l10n = LocalizationHelper.of(context);
    try {
      final file = isMobile
          ? await ImagePicker().pickVideo(source: ImageSource.gallery)
          : await files.openFile(
              acceptedTypeGroups: [
                files.XTypeGroup(
                  label: l10n.chatAttachVideo,
                  extensions: VideoAttachmentPolicy.mimeTypes.keys.toList(),
                  mimeTypes: VideoAttachmentPolicy.mimeTypes.values.toList(),
                  uniformTypeIdentifiers: const ['public.movie'],
                ),
              ],
            );
      if (mounted && file != null && await _confirmFile(file, video: true)) {
        widget.onPickVideo?.call(file);
      }
    } catch (_) {
      if (!context.mounted) return;
      overlays.notify(
        context: context,
        message: l10n.chatDocumentPickFailed,
        isError: true,
      );
    }
  }

  /// Opens the system file picker restricted to the formats the media
  /// service accepts.
  Future<void> _pickDocument(BuildContext context) async {
    final overlays = ref.read(platformUiProvider).overlays;
    final l10n = LocalizationHelper.of(context);
    try {
      final file = await files.openFile(
        acceptedTypeGroups: [
          files.XTypeGroup(
            label: l10n.chatDocumentTypeGroup,
            extensions: DocumentAttachmentPolicy.extensions,
            mimeTypes: DocumentAttachmentPolicy.mimeTypes.values.toList(),
            uniformTypeIdentifiers:
                DocumentAttachmentPolicy.uniformTypeIdentifiers,
          ),
        ],
      );
      if (mounted && file != null && await _confirmFile(file)) {
        widget.onPickDocument?.call(file);
      }
    } catch (_) {
      if (!context.mounted) return;
      overlays.notify(
        context: context,
        message: l10n.chatDocumentPickFailed,
        isError: true,
      );
    }
  }

  Future<void> _send() async {
    final text = _controller.text.trim();
    final send = widget.onSend;
    if (text.isEmpty || _sending || send == null) return;
    final submitted = _controller.text;
    setState(() => _sending = true);
    try {
      final accepted = await send(text);
      if (!mounted) return;
      // A draft edited while this send was pending belongs to the next message.
      if (accepted && _controller.text == submitted) _controller.clear();
      _focusNode.requestFocus();
    } catch (_) {
      // The originating screen reports failures; retain the draft here.
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isApple = ref.watch(platformUiProvider).platform.isApple;
    final l10n = AppLocalizations.of(context);

    // Aplat opaque, et non un fond transparent : le fil défile juste au-dessus,
    // et un composer translucide laissait le motif de fond traverser le champ.
    // Le thème sombre le masquait presque, le clair le rendait illisible.
    return Material(
      color: theme.scaffoldBackgroundColor,
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_scanning)
              LinearProgressIndicator(
                semanticsLabel: l10n?.composeToolsScanning,
              ),
            if (widget.replyTo != null)
              _ReplyBanner(
                reply: widget.replyTo!,
                onCancel: widget.onCancelReply,
              ),
            ValueListenableBuilder<TextEditingValue>(
              valueListenable: _controller,
              builder: (context, value, _) {
                if (l10n != null &&
                    value.text
                        .substring(value.text.lastIndexOf('\n') + 1)
                        .startsWith('/')) {
                  return ComposerSuggestions(value: value, onPick: _applyDraft);
                }
                final link = ChatLink.extract(value.text).firstOrNull;
                return link == null
                    ? const SizedBox.shrink()
                    : ChatLinkPreview(uri: link.uri, compact: true);
              },
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                DesignTokens.spaceS,
                DesignTokens.spaceS,
                DesignTokens.spaceS,
                DesignTokens.spaceS,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  // Le bouton reste disponible pendant un téléversement :
                  // l'attente se voit sur la bulle concernée, et rien
                  // n'empêche de préparer l'envoi suivant.
                  _RoundButton(
                    icon: isApple ? CupertinoIcons.plus : Iconsax.add,
                    onTap: () => _openAttachments(context),
                    tooltip: 'Ajouter une pièce jointe',
                  ),
                  const SizedBox(width: DesignTokens.spaceS),
                  Expanded(
                    child: Container(
                      constraints: const BoxConstraints(
                        minHeight: _controlHeight,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(_controlHeight / 2),
                        border: Border.all(
                          color: DesignTokens.getBorderColor(
                            isDark,
                            opacity: 0.20,
                          ),
                        ),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: DesignTokens.spaceM,
                        vertical: 2,
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _controller,
                              focusNode: _focusNode,
                              contextMenuBuilder: _selectionMenu,
                              minLines: 1,
                              // Le champ grandit avec le texte, jusqu'à cinq lignes.
                              maxLines: 5,
                              textCapitalization: TextCapitalization.sentences,
                              style: theme.textTheme.bodyMedium?.merge(
                                AppleType.body,
                              ),
                              decoration: InputDecoration(
                                isDense: true,
                                hintText: widget.placeholder ?? 'Message',
                                hintStyle: theme.textTheme.bodyMedium
                                    ?.merge(AppleType.body)
                                    .copyWith(
                                      color:
                                          DesignTokens.getTextColorWithOpacity(
                                            context,
                                            0.4,
                                          ),
                                    ),
                                border: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none,
                                contentPadding: const EdgeInsets.symmetric(
                                  vertical: 10,
                                ),
                              ),
                            ),
                          ),
                          if (l10n != null)
                            IconButton(
                              tooltip: l10n.composeToolsMenu,
                              visualDensity: VisualDensity.compact,
                              constraints: const BoxConstraints.tightFor(
                                width: 34,
                                height: 36,
                              ),
                              padding: EdgeInsets.zero,
                              onPressed: _openTools,
                              icon: Icon(
                                Icons.sentiment_satisfied_alt_outlined,
                                size: 21,
                                color: DesignTokens.getTextColorWithOpacity(
                                  context,
                                  .55,
                                ),
                              ),
                            ),
                          if (!_hasText)
                            VoiceMicGesture(
                              gesture: widget.voiceGesture,
                              onRecordVoice: widget.onRecordVoice,
                              child: Padding(
                                padding: const EdgeInsets.only(
                                  bottom: 8,
                                  left: 4,
                                ),
                                child: Icon(
                                  isApple
                                      ? CupertinoIcons.mic
                                      : Iconsax.microphone_2,
                                  size: DesignTokens.iconS,
                                  color: DesignTokens.getTextColorWithOpacity(
                                    context,
                                    0.45,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  // Le bouton d'envoi n'apparaît qu'avec du texte : c'est ce qui évite
                  // une action grisée en permanence dans le champ de vision.
                  AnimatedSize(
                    duration: DesignTokens.durationFast,
                    curve: DesignTokens.curveDecelerate,
                    child: _hasText
                        ? Padding(
                            padding: const EdgeInsets.only(
                              left: DesignTokens.spaceS,
                            ),
                            child: _RoundButton(
                              icon: isApple
                                  ? CupertinoIcons.arrow_up
                                  : Iconsax.send_1,
                              onTap: _send,
                              tooltip: 'Envoyer',
                              isPrimary: true,
                            ),
                          )
                        : const SizedBox.shrink(),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({
    required this.icon,
    required this.onTap,
    required this.tooltip,
    this.isPrimary = false,
  });

  final IconData icon;
  final VoidCallback onTap;
  final String tooltip;
  final bool isPrimary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Tooltip(
      message: tooltip,
      child: Material(
        color: isPrimary
            ? theme.colorScheme.primary
            : (isDark
                  ? const Color(0xFF2C2C34)
                  : DesignTokens.getSubtleBackground(context, opacity: 0.06)),
        shape: const CircleBorder(),
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: SizedBox(
            width: _controlHeight,
            height: _controlHeight,
            child: Icon(
              icon,
              size: DesignTokens.iconS,
              color: isPrimary
                  ? theme.colorScheme.onPrimary
                  : DesignTokens.getTextColorWithOpacity(context, 0.6),
            ),
          ),
        ),
      ),
    );
  }
}

/// Bandeau du message auquel on répond, au-dessus du champ de saisie.
///
/// Reprend la citation affichée dans la bulle, pour que l'utilisateur voie ce
/// qu'il cite avant d'envoyer — et puisse s'en défaire d'un geste.
class _ReplyBanner extends StatelessWidget {
  const _ReplyBanner({required this.reply, this.onCancel});

  final ChatReplyPreview reply;
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    // Bandeau **rectangulaire**, pleine largeur. Un conteneur arrondi force son
    // filet à épouser le rayon, ce qui lui donne des extrémités courbes ; le
    // repère de citation se lit mieux comme un trait franc.
    return Container(
      width: double.infinity,
      // Le voile se détache du composer, pas du motif : celui-ci ne passe plus
      // derrière. Un cran plus marqué qu'à l'origine, où 6 % disparaissaient sur
      // un fond clair.
      color: DesignTokens.getSubtleBackground(context, opacity: 0.09),
      child: Row(
        children: [
          // Filet posé comme un élément de la rangée, et non comme une bordure :
          // c'est ce qui le garde droit sur toute la hauteur.
          Container(width: 3, color: theme.colorScheme.primary),
          const SizedBox(width: DesignTokens.spaceM),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(
                vertical: DesignTokens.spaceS,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    reply.author,
                    style: theme.textTheme.labelSmall
                        ?.merge(AppleType.caption2)
                        .copyWith(
                          fontWeight: FontWeight.w600,
                          color: theme.colorScheme.primary,
                        ),
                  ),
                  const SizedBox(height: 1),
                  Row(
                    children: [
                      if (reply.isVoice) ...[
                        Icon(
                          CupertinoIcons.mic_fill,
                          size: 11,
                          color: DesignTokens.getTextColorWithOpacity(
                            context,
                            0.5,
                          ),
                        ),
                        const SizedBox(width: 3),
                      ],
                      Expanded(
                        child: Text(
                          reply.text,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall
                              ?.merge(AppleType.caption1)
                              .copyWith(
                                color: DesignTokens.getTextColorWithOpacity(
                                  context,
                                  0.6,
                                ),
                              ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          GestureDetector(
            onTap: onCancel,
            behavior: HitTestBehavior.opaque,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: DesignTokens.spaceM,
              ),
              child: Icon(
                CupertinoIcons.xmark,
                size: 16,
                color: DesignTokens.getTextColorWithOpacity(context, 0.5),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
