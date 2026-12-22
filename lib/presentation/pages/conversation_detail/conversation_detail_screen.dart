import '../call/widgets/support_callback_button.dart';
import 'dart:async';
import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:iconsax/iconsax.dart';
import 'package:image_picker/image_picker.dart' show XFile;
import 'package:path_provider/path_provider.dart';

import '../../../config/theme/apple_type.dart';
import '../../../config/theme/design_tokens.dart';
import '../../../core/constants/app_images.dart';
import '../../../core/constants/app_ui_route.dart';
import '../../../core/providers/location/location_provider.dart';
import '../../../core/providers/media/media_provider.dart';
import '../../../core/providers/messaging/message_provider.dart';
import '../../../core/services/current_location_service.dart';
import '../../../core/services/document_file_service.dart';
import '../../../core/utils/chat_location_message.dart';
import '../../../core/utils/document_attachment_policy.dart';
import '../../../core/utils/localization_helper.dart';
import '../../../core/utils/video_attachment_policy.dart';
import '../../../core/utils/refresh_gate.dart';
import '../../../domain/entity/messaging/message_attachment_entity.dart';
import '../../../core/providers/media/received_photo_saver.dart';
import '../../../core/providers/messaging/draft_provider.dart';
import '../../../core/providers/auth/auth_provider.dart';
import '../../../core/services/message_events_service.dart';
import '../../../core/providers/realtime/realtime_provider.dart';
import '../../../core/providers/messaging/support_provider.dart';
import '../../../domain/entity/messaging/message_entity.dart';
import '../../../core/platform/platform_ui.dart';
import '../../../core/platform/platform_ui_provider.dart';
import '../../../core/utils/chat_date_formatter.dart';
import '../../desktop/widgets/presence_avatar.dart';
import '../../widgets/profile_photo/tappable_avatar.dart';
import '../../widgets/inbox/conversation_title.dart';
import '../../widgets/section_app_bar_title.dart';
import '../../shared/fixtures/conversation_fixtures.dart';
import '../../shared/models/conversation_view_data.dart';
import 'forward_messages_screen.dart';
import 'contact_info_screen.dart';
import 'message_info_screen.dart';
import 'thread_media.dart';
import 'thread_header_name.dart';
import 'widgets/chat_bubble.dart';
import 'widgets/conversation_online_status.dart';
import '../../widgets/chat/chat_location_widgets.dart';
import '../../widgets/common/context_actions_panel.dart';
import '../../widgets/common/platform_refresh.dart';
import 'widgets/message_composer.dart';
import 'widgets/sticky_date_list.dart';
import 'widgets/swipe_to_reply.dart';
import 'widgets/voice_recorder_bar.dart';
import 'widgets/voice_capture_gesture.dart';
import 'widgets/voice_playback_host.dart';
import '../search/search_screen.dart';
import '../../../core/providers/messaging/thread_marks_provider.dart';
import '../../../core/providers/messaging/inbox_tools_provider.dart';
import '../../../core/services/live_position_session.dart';
import '../../../domain/entity/messaging/conversation_list_entry.dart';
import 'widgets/private_note_sheet.dart';
import 'widgets/thread_reminder.dart';
import 'widgets/support_ticket_sheet.dart';

part 'thread_navigation.dart';

/// Fil de discussion, présentation mobile.
///
/// ⚠️ Les messages viennent de [ConversationFixtures] : la présentation est
/// réelle, le contenu est une maquette. La feature messagerie remplacera la
/// source par un provider sans toucher aux widgets.
class ConversationDetailScreen extends ConsumerStatefulWidget {
  const ConversationDetailScreen({
    super.key,
    required this.conversationId,
    this.contactName,
    this.initialMessageId,
    this.embedded = false,
    this.onBack,
    this.onOpenConversation,
  });

  final String conversationId;
  final bool embedded;
  final VoidCallback? onBack;

  /// Opens another conversation in place of this one, for a host that does
  /// not navigate through routes (the desktop workspace). When `null`, the
  /// screen replaces its own route.
  final void Function(String conversationId, String name)? onOpenConversation;

  /// Passé par la liste pour afficher le bon nom dès le premier frame, sans
  /// attendre une résolution asynchrone.
  final String? contactName;
  final String? initialMessageId;

  @override
  ConsumerState<ConversationDetailScreen> createState() =>
      _ConversationDetailScreenState();
}

/// Sentinelle de paramètre non fourni.
///
/// `null` est une valeur *légitime* pour une réaction — c'est même ainsi qu'on
/// la retire. Un défaut à `null` ne permettrait donc pas de distinguer « ne
/// change pas » de « efface ».
const Object _unset = Object();

class _ConversationDetailScreenState
    extends ConsumerState<ConversationDetailScreen>
    with WidgetsBindingObserver, _ThreadNavigation {
  final _voiceGesture = VoiceCaptureGesture();
  late final MessageEventsService _events;
  late final VisibleConversation _visibleConversation;

  @override
  void initState() {
    super.initState();
    _events = ref.read(messageEventsProvider);
    _visibleConversation = ref.read(visibleConversationProvider.notifier);
    WidgetsBinding.instance.addObserver(this);
    // Déclare le fil affiché : un message arrivé sous les yeux de
    // l'utilisateur ne doit pas déclencher de notification.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(visibleConversationProvider.notifier).set(widget.conversationId);
    });
  }

  @override
  void dispose() {
    // `ref` reste lisible pendant `dispose` pour un ConsumerState, mais le
    // provider peut déjà être détruit à la fermeture de l'application.
    try {
      _visibleConversation.set(null);
    } catch (_) {}
    WidgetsBinding.instance.removeObserver(this);
    _stopLive(notify: false);
    _disposeNavigation();
    _voiceGesture.dispose();
    _editController.dispose();
    super.dispose();
  }

  bool _readScheduled = false;
  final _refreshGate = RefreshGate();

  /// Pull-to-refresh: refetches the latest messages through the same
  /// catch-up path as realtime resume (`Thread.refresh`), which merges into
  /// the loaded history, so older pages already shown are kept.
  Future<void> _refreshThread() => _refreshGate.run(() async {
    final provider = threadProvider(widget.conversationId);
    try {
      await ref.read(provider.notifier).refresh();
    } catch (_) {
      if (mounted) _notify(LocalizationHelper.of(context).refreshFailed);
      return;
    }
    if (!mounted) return;
    final thread = ref.read(provider).value;
    if (thread is ThreadMessages && thread.syncError != null) {
      _notify(LocalizationHelper.of(context).refreshFailed);
    }
  });

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      _stopLive();
    }
    if (state == AppLifecycleState.resumed) _scheduleRead();
  }

  void _scheduleRead() {
    if (_readScheduled) return;
    _readScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _readScheduled = false;
      if (!mounted) return;
      if (WidgetsBinding.instance.lifecycleState != null &&
          WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
        return;
      }
      if (!_initialPositionSet ||
          _seeking ||
          ModalRoute.of(context)?.isCurrent == false) {
        return;
      }
      if (_scroll.hasClients &&
          _scroll.position.pixels - _scroll.position.minScrollExtent > 80) {
        return;
      }
      _reachedLatest = true;
      unawaited(
        ref.read(threadProvider(widget.conversationId).notifier).markRead(),
      );
    });
  }

  String? _autoSaveFingerprint;

  /// Hands the thread's received pictures to the gallery saver, once per
  /// change of the loaded messages.
  void _scheduleAutoSave(List<MessageEntity> source, String owner) {
    final fingerprint =
        '$owner:${source.length}:${source.lastOrNull?.id}:'
        '${source.firstOrNull?.id}';
    if (fingerprint == _autoSaveFingerprint) return;
    _autoSaveFingerprint = fingerprint;
    final thread = ref.read(threadProvider(widget.conversationId).notifier);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || ref.read(currentUserIdProvider) != owner) return;
      unawaited(
        ref
            .read(receivedPhotoSaverProvider)
            .consider(
              source,
              owner: owner,
              renewUrl: thread.refreshAttachmentUrl,
            ),
      );
    });
  }

  /// Message auquel la saisie en cours répond, le cas échéant.
  ChatReplyPreview? _replyTo;

  /// Bascule le composer vers la barre d'enregistrement.
  bool _recording = false;
  ChatMessageData? _editing;
  final _selectedMessageIds = <String>{};
  final TextEditingController _editController = TextEditingController();

  /// En-tête du fil.
  ///
  /// The name comes from the screen that pushed it, then from the inbox
  /// entry of this thread, then from an incoming message author (see
  /// [resolveThreadHeaderName]): a thread opened from a notification gets
  /// only the generic "Conversation" label.
  ConversationListItemData get _conversation {
    final entry = ref
        .read(supportQueueProvider)
        .value
        ?.where((e) => e.conversationId == widget.conversationId)
        .firstOrNull;
    final thread = ref.read(threadProvider(widget.conversationId)).value;
    return ConversationListItemData(
      id: widget.conversationId,
      name: resolveThreadHeaderName(
        contactName: widget.contactName,
        entry: entry,
        messages: thread is ThreadMessages ? thread.messages : const [],
        me: ref.read(currentUserIdProvider),
      ),
      preview: '',
      timeLabel: '',
    );
  }

  /// Les messages reçus portent le nom de l'interlocuteur.
  ///
  /// Les fixtures sont génériques ; en production, cette information viendra de
  /// l'entité message.
  ChatMessageData _withSender(ChatMessageData message) {
    if (message.senderName != null) return message;
    final me = ref.read(currentUserProvider);
    return _copy(
      message,
      senderName: message.isMine ? (me?.displayName ?? 'Vous') : 'Utilisateur',
    );
  }

  /// Copie d'un message, un champ à la fois.
  ///
  /// Le modèle est immuable et n'a pas de `copyWith` : l'écrire à la main ici
  /// évite d'ajouter du code généré au socle, mais tout nouveau champ devra y
  /// être reporté.
  ChatMessageData _copy(
    ChatMessageData m, {
    String? senderName,
    Object? reaction = _unset,
    MessageStatus? status,
  }) {
    return ChatMessageData(
      id: m.id,
      text: m.text,
      timeLabel: m.timeLabel,
      isMine: m.isMine,
      isOutgoing: m.isOutgoing,
      senderId: m.senderId,
      sentAt: m.sentAt,
      senderName: senderName ?? m.senderName,
      avatarUrl: m.avatarUrl,
      senderRole: m.senderRole,
      reaction: reaction == _unset ? m.reaction : reaction as String?,
      replyTo: m.replyTo,
      voice: m.voice,
      attachments: m.attachments,
      documents: m.documents,
      status: status ?? m.status,
      isTyping: m.isTyping,
    );
  }

  /// Repose la réaction d'un message, ou la retire quand [emoji] est nul.
  ///
  /// Purement locale pour l'instant : `POST /messages/{id}/reactions` existe
  /// mais n'est pas branché, et une réaction qui ne part pas doit au moins ne
  /// pas survivre au rechargement.
  Future<void> _react(ChatMessageData message, String? emoji) async {
    final value = emoji ?? message.reaction;
    if (value == null) return;
    final ok = await ref
        .read(threadProvider(widget.conversationId).notifier)
        .react(message.id, value);
    if (!mounted || ok) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Réaction non envoyée. Réessayez.')),
    );
  }

  /// Prépare une réponse au message glissé.
  void _startReply(ChatMessageData message) {
    setState(() {
      _replyTo = ChatReplyPreview(
        messageId: message.id,
        author: message.isMine
            ? 'Vous'
            : (message.senderName ?? _conversation.name),
        // Une note vocale n'a pas de texte à citer : on cite sa nature.
        text: message.isVoice ? 'Note vocale' : message.text,
        isVoice: message.isVoice,
      );
    });
  }

  /// Envoie la note vocale capturée.
  Future<void> _sendVoice(VoiceNoteData voice, String filePath) async {
    setState(() => _recording = false);
    await _sendFiles([filePath], MessageType.audio);
  }

  /// Dépose les fichiers puis les envoie en un seul message.
  ///
  /// L'attente est signalée : un envoi de photos passe par un téléversement,
  /// et sans repère l'utilisateur croit que rien ne part.
  Future<void> _sendFiles(
    List<String> paths,
    MessageType type, {
    String content = '',
    List<MessageAttachmentEntity> details = const [],
  }) async {
    if (paths.isEmpty) return;
    final reply = _replyTo;
    setState(() => _replyTo = null);

    final ok = await ref
        .read(threadProvider(widget.conversationId).notifier)
        .sendAttachments(
          filePaths: paths,
          type: type,
          replyTo: reply?.messageId,
          content: content,
          details: details,
        );

    if (!mounted || ok) return;

    if (_replyTo == null) setState(() => _replyTo = reply);
    ref
        .read(platformUiProvider)
        .overlays
        .notify(
          context: context,
          message: switch (type) {
            MessageType.audio => 'Note vocale non envoyée. Réessayez.',
            MessageType.file => LocalizationHelper.of(
              context,
            ).chatDocumentSendFailed,
            _ => LocalizationHelper.of(context).chatPhotoSendFailed,
          },
          isError: true,
        );
  }

  void _notify(String message, {bool isError = true}) {
    if (!mounted) return;
    ref
        .read(platformUiProvider)
        .overlays
        .notify(context: context, message: message, isError: isError);
  }

  /// Checks then sends a document picked in the composer.
  ///
  /// The size and format are checked here, against the media service
  /// limits: otherwise a 60 MB file would upload in full before the server
  /// refused it.
  Future<void> _sendDocument(XFile file, {bool isVideo = false}) async {
    final l10n = LocalizationHelper.of(context);
    final name = file.name.isNotEmpty
        ? file.name
        : file.path.split(RegExp(r'[/\\]')).last;
    final int size;
    try {
      size = await file.length();
    } catch (_) {
      _notify(l10n.chatDocumentPickFailed);
      return;
    }
    if (!mounted) return;
    final extension = DocumentAttachmentPolicy.extensionOf(name);
    final videoMimeType = VideoAttachmentPolicy.mimeTypes[extension];
    final limit = isVideo
        ? VideoAttachmentPolicy.maxBytes
        : DocumentAttachmentPolicy.maxBytes;
    final check = !isVideo
        ? DocumentAttachmentPolicy.check(name: name, sizeBytes: size)
        : size > limit
        ? DocumentCheck.tooLarge
        : size <= 0
        ? DocumentCheck.empty
        : videoMimeType == null
        ? DocumentCheck.unsupportedType
        : DocumentCheck.accepted;
    switch (check) {
      case DocumentCheck.tooLarge:
        _notify(l10n.chatDocumentTooLarge(limit ~/ (1024 * 1024)));
        return;
      case DocumentCheck.empty:
        _notify(l10n.chatDocumentEmpty);
        return;
      case DocumentCheck.unsupportedType:
        _notify(
          isVideo ? l10n.chatVideoUnsupported : l10n.chatDocumentUnsupported,
        );
        return;
      case DocumentCheck.accepted:
        break;
    }

    // The upload names the file after its path. Some pickers hand back a
    // cache copy with a generated name: copy it under its real name so the
    // recipient sees "invoice.pdf" rather than a random identifier.
    var path = file.path;
    if (path.split(RegExp(r'[/\\]')).last != name) {
      try {
        final folder = Directory(
          '${(await getTemporaryDirectory()).path}${Platform.pathSeparator}'
          'outgoing_documents${Platform.pathSeparator}'
          '${DateTime.now().microsecondsSinceEpoch}',
        );
        await folder.create(recursive: true);
        final copy = File(
          '${folder.path}${Platform.pathSeparator}'
          '${DocumentFileService.safeFileName(name)}',
        );
        await file.saveTo(copy.path);
        path = copy.path;
      } catch (_) {
        // Sending under the technical name beats not sending at all.
      }
    }
    if (!mounted) return;
    await _sendFiles(
      [path],
      MessageType.file,
      // Older clients read the document name from the message content.
      content: name,
      details: [
        MessageAttachmentEntity(
          url: path,
          name: name,
          size: size,
          mimeType: isVideo
              ? videoMimeType
              : DocumentAttachmentPolicy.mimeTypes[extension],
        ),
      ],
    );
  }

  String _documentFailureMessage(Object error) {
    final l10n = LocalizationHelper.of(context);
    final kind = error is DocumentFileException
        ? error.kind
        : DocumentFailureKind.download;
    return switch (kind) {
      DocumentFailureKind.download => l10n.chatDocumentDownloadFailed,
      DocumentFailureKind.expired => l10n.chatDocumentExpired,
      DocumentFailureKind.noViewer => l10n.chatDocumentNoViewer,
      DocumentFailureKind.storage => l10n.chatDocumentStorageFailed,
      DocumentFailureKind.galleryDenied => l10n.chatGalleryDenied,
    };
  }

  Future<File> _obtainDocument(
    ChatDocumentData document,
    ValueChanged<double> onProgress,
  ) {
    final mediaId = document.mediaId;
    final thread = ref.read(threadProvider(widget.conversationId).notifier);
    return ref
        .read(documentFileServiceProvider)
        .obtain(
          source: document.source,
          fileName: document.name,
          mediaId: mediaId,
          expectedSize: document.sizeBytes,
          playbackScope: document.isVideo ? thread.playbackScope : null,
          onProgress: onProgress,
          renewUrl: mediaId == null
              ? null
              : () => thread.refreshAttachmentUrl(mediaId),
        );
  }

  /// Downloads a document into the temporary directory, then opens it with
  /// the system viewer (or the default desktop application).
  Future<bool> _openDocument(
    ChatDocumentData document,
    ValueChanged<double> onProgress,
  ) async {
    try {
      final file = await _obtainDocument(document, onProgress);
      await ref
          .read(documentFileServiceProvider)
          .open(file, mimeType: document.mimeType);
      return true;
    } catch (e) {
      _notify(_documentFailureMessage(e));
      return false;
    }
  }

  /// Downloads a document, then keeps a copy outside the app: a save dialog
  /// on desktop, the photo library for pictures and videos on mobile, the
  /// share sheet for other files on mobile.
  Future<bool> _saveDocument(
    ChatDocumentData document,
    ValueChanged<double> onProgress,
  ) async {
    final l10n = LocalizationHelper.of(context);
    try {
      final file = await _obtainDocument(document, onProgress);
      if (!mounted) return false;
      final box = context.findRenderObject();
      final kept = await ref
          .read(documentFileServiceProvider)
          .keep(
            file,
            name: document.name,
            mimeType:
                document.mimeType ?? (document.isVideo ? 'video/mp4' : null),
            origin: box is RenderBox && box.hasSize
                ? box.localToGlobal(Offset.zero) & box.size
                : null,
          );
      switch (kept) {
        case KeptFile.saved:
          _notify(l10n.chatDocumentSaved, isError: false);
        case KeptFile.savedToGallery:
          _notify(l10n.chatMediaSavedToGallery, isError: false);
        case KeptFile.shared || KeptFile.cancelled:
          break;
      }
      return true;
    } catch (e) {
      _notify(_documentFailureMessage(e));
      return false;
    }
  }

  /// Nom de l'agent déjà sur le dossier, ou `null` si personne.
  ///
  /// Sert à informer, non à interdire : rejoindre reste possible à plusieurs.
  String? get _assigneeName {
    final queue = ref.read(supportQueueProvider).value ?? const [];
    final entry = queue
        .where((e) => e.conversationId == widget.conversationId)
        .firstOrNull;
    if (entry == null || entry.assigneeId == null) return null;
    if (entry.assigneeId == ref.read(currentUserIdProvider)) return null;
    return entry.assigneeName ?? 'un membre de l’équipe';
  }

  void _typingChanged(bool active) {
    if (!mounted) return;
    unawaited(_events.setTyping(widget.conversationId, isTyping: active));
  }

  /// Hands the text to the thread's outbox and returns at once.
  ///
  /// The composer clears immediately and the message shows as pending; a
  /// failure is reported on the bubble itself, with a retry.
  Future<bool> _send(String text) async {
    final reply = _replyTo;
    final queued = ref
        .read(threadProvider(widget.conversationId).notifier)
        .enqueueText(text, replyTo: reply?.messageId);
    if (!mounted) return queued;
    if (queued) {
      setState(() => _replyTo = null);
      return true;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Message non envoyé. Réessayez.')),
    );
    return false;
  }

  // ───────────────────────────── Location ─────────────────────────────

  bool _locating = false;
  LivePositionSession? _live;
  String? _liveMessageId;
  int _liveGeneration = 0;

  void _stopLive({bool notify = true}) {
    _liveGeneration++;
    final session = _live;
    _live = null;
    _liveMessageId = null;
    session?.stop();
    if (notify && session != null && mounted) setState(() {});
  }

  Future<void> _shareLive() async {
    if (_locating || _live != null) return;
    final l = LocalizationHelper.of(context);
    final owner = ref.read(currentUserIdProvider);
    if (owner == null) return;
    final chat = widget.conversationId;
    final service = ref.read(currentLocationServiceProvider);
    final overlays = ref.read(platformUiProvider).overlays;
    final token = ++_liveGeneration;
    bool active() =>
        mounted &&
        token == _liveGeneration &&
        owner == ref.read(currentUserIdProvider) &&
        widget.conversationId == chat &&
        ModalRoute.of(context)?.isCurrent != false &&
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    _locating = true;
    try {
      final accepted = await overlays.confirm(
        context: context,
        title: l.threadToolsLive,
        message: l.threadToolsLiveConfirm,
        confirmLabel: l.chatLocationSend,
        cancelLabel: l.cancel,
      );
      if (accepted != true || !active()) return;
      final fix = await service.locate();
      if (!active()) return;
      if (fix is LocationFailure) {
        _notifyLocationFailure(fix.reason, service);
        return;
      }
      final first = (fix as LocationFound).location;
      // Use one ordinary location so every client can still open the last fix.
      final notifier = ref.read(threadProvider(chat).notifier);
      String encode(ChatLocation p) => ChatLocation(
        latitude: p.latitude,
        longitude: p.longitude,
        address:
            '${l.threadToolsLastPosition} · ${ChatDateFormatter.timeLabel(DateTime.now())}',
      ).encode();
      final sent = await notifier.send(encode(first));
      if (!active()) return;
      final id = notifier.lastConfirmedMessageId;
      if (!sent || id == null) {
        _notify(l.threadToolsFailed);
        return;
      }
      final session = LivePositionSession(
        service: service,
        initial: first,
        canShare: () =>
            active() &&
            _currentMessages.any(
              (m) => m.id == id && m.isMine(owner) && !m.isDeleted,
            ),
        update: (position) => notifier.edit(id, encode(position)),
        onStop: (failed) {
          if (!mounted || token != _liveGeneration) return;
          setState(() {
            _live = null;
            _liveMessageId = null;
          });
          if (failed) _notify(l.threadToolsLiveFailed);
        },
      );
      setState(() {
        _live = session;
        _liveMessageId = id;
      });
      session.start();
    } finally {
      _locating = false;
    }
  }

  /// "Send my location": locate, confirm, then send through the text path
  /// (the location travels as a text message, see [ChatLocation]).
  Future<void> _shareLocation() async {
    if (_locating) return;
    final l10n = LocalizationHelper.of(context);
    final service = ref.read(currentLocationServiceProvider);
    final overlays = ref.read(platformUiProvider).overlays;
    _locating = true;
    overlays.notify(
      context: context,
      message: l10n.chatLocationLocating,
      isError: false,
    );
    final CurrentLocationResult result;
    try {
      result = await service.locate();
    } finally {
      _locating = false;
    }
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)?.hideCurrentSnackBar();

    switch (result) {
      case LocationFailure(:final reason):
        _notifyLocationFailure(reason, service);
      case LocationFound(:final location, :final accuracyMeters):
        final accepted = await overlays.confirm(
          context: context,
          title: l10n.chatLocationConfirmTitle,
          message:
              '${l10n.chatLocationConfirmBody(accuracyMeters.round())}\n\n'
              '${location.coordinatesText}',
          confirmLabel: l10n.chatLocationSend,
          cancelLabel: l10n.cancel,
        );
        if (accepted != true || !mounted) return;
        await _send(location.encode());
    }
  }

  void _notifyLocationFailure(
    LocationFailureReason reason,
    CurrentLocationService service,
  ) {
    final l10n = LocalizationHelper.of(context);
    final message = switch (reason) {
      LocationFailureReason.serviceDisabled => l10n.chatLocationServiceDisabled,
      LocationFailureReason.permissionDenied =>
        l10n.chatLocationPermissionDenied,
      LocationFailureReason.permissionDeniedForever =>
        l10n.chatLocationPermissionDeniedForever,
      LocationFailureReason.unavailable => l10n.chatLocationUnavailable,
    };
    final canOpenSettings =
        reason == LocationFailureReason.serviceDisabled ||
        reason == LocationFailureReason.permissionDeniedForever;
    if (!canOpenSettings) {
      _notify(message);
      return;
    }
    // A settings shortcut: the system no longer asks after a permanent
    // refusal, and a disabled location service is a system switch.
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          behavior: SnackBarBehavior.floating,
          action: SnackBarAction(
            label: l10n.chatLocationOpenSettings,
            onPressed: () => unawaited(service.openSettingsFor(reason)),
          ),
        ),
      );
  }

  /// Tap or long press on a location card: its coordinates, copyable, and
  /// "open in Maps". [moreActions] leads back to the regular message menu.
  void _openLocation(ChatLocation location, {VoidCallback? moreActions}) {
    final l10n = LocalizationHelper.of(context);
    unawaited(
      showChatLocationDetailsSheet(
        context,
        location: location,
        strings: ChatLocationDetailsStrings(
          title: l10n.chatLocationSharedTitle,
          latitude: l10n.chatLocationLatitude,
          longitude: l10n.chatLocationLongitude,
          copy: l10n.chatLocationCopy,
          copied: l10n.chatLocationCopied,
          copyCoordinates: l10n.chatLocationCopyCoordinates,
          openInMaps: l10n.chatLocationOpenInMaps,
          openFailed: l10n.chatLocationOpenFailed,
          moreActions: l10n.chatLocationMoreActions,
        ),
        onMoreActions: moreActions,
      ),
    );
  }

  /// Opens the contact screen, then does what it was closed for.
  Future<void> _profile(ConversationListEntry? entry) async {
    FocusScope.of(context).unfocus();
    final owner = ref.read(currentUserIdProvider);
    final id = widget.conversationId;
    final outcome = await context.push<ContactInfoOutcome>(
      AppUiRoute.contactInfo,
      extra: ContactInfoArgs(
        conversationId: id,
        name: _conversation.name,
        entry: entry,
        allowReminders: Platform.isAndroid || Platform.isIOS,
      ),
    );
    if (!mounted ||
        outcome == null ||
        ref.read(currentUserIdProvider) != owner ||
        widget.conversationId != id) {
      return;
    }
    switch (outcome) {
      case ContactInfoSearch(:final filter):
        return _find(filter);
      case ContactInfoJump(:final messageId):
        return _scrollToMessage(messageId);
    }
  }

  /// Opens the shared media of the thread, and scrolls to the message of the
  /// item chosen there.
  Future<void> _media() async {
    final id = widget.conversationId;
    final messageId = await context.push<String>(
      AppUiRoute.threadMedia,
      extra: ThreadMediaArgs(conversationId: id),
    );
    if (mounted && messageId != null && widget.conversationId == id) {
      await _scrollToMessage(messageId);
    }
  }

  /// The overflow menu of the header, laid over its button.
  void _more(BuildContext anchor, ConversationListEntry? entry) {
    FocusScope.of(context).unfocus();
    final l = LocalizationHelper.of(context);
    final id = widget.conversationId;
    final owner = ref.read(currentUserIdProvider);
    final muted = ref.read(inboxToolsProvider).muted.contains(id);
    final mobile = Platform.isAndroid || Platform.isIOS;
    ref
        .read(platformUiProvider)
        .overlays
        .anchoredMenu(
          anchor: anchor,
          actions: [
            PlatformMenuAction(
              label: l.threadToolsProfile,
              onPressed: () => _profile(entry),
            ),
            PlatformMenuAction(label: l.threadToolsFind, onPressed: _find),
            PlatformMenuAction(label: l.threadToolsMedia, onPressed: _media),
            PlatformMenuAction(
              label: l.threadToolsFavorites,
              onPressed: () => _find(MessageFilter.stars),
            ),
            if (owner != null)
              PlatformMenuAction(
                label: muted ? l.threadToolsUnmute : l.threadToolsMute,
                onPressed: () async {
                  final ok = await ref
                      .read(inboxToolsProvider.notifier)
                      .setMuted([id], !muted);
                  if (mounted && !ok) _notify(l.threadToolsSaveFailed);
                },
              ),
            if (owner != null)
              PlatformMenuAction(
                label: l.threadToolsNote,
                onPressed: () => showModalBottomSheet<void>(
                  context: context,
                  isScrollControlled: true,
                  useSafeArea: true,
                  showDragHandle: true,
                  builder: (_) => PrivateNoteSheet(owner: owner, thread: id),
                ),
              ),
            if (owner != null && mobile)
              PlatformMenuAction(
                label: l.threadToolsReminder,
                onPressed: () => showThreadReminder(
                  context,
                  owner: owner,
                  conversationId: id,
                ),
              ),
            if (entry?.ticketId != null)
              PlatformMenuAction(
                label: l.threadToolsTicket,
                onPressed: () => _openTicket(entry!),
              ),
            PlatformMenuAction(
              label: l.threadToolsRefresh,
              onPressed: _refreshThread,
            ),
          ],
        );
  }

  void _openTicket(ConversationListEntry entry) {
    if (entry.ticketId != null) {
      showSupportTicketSheet(context, entry);
      return;
    }
    if (entry.orderNumber case final number?) {
      Clipboard.setData(ClipboardData(text: number));
      _notify(LocalizationHelper.of(context).threadToolsCopied, isError: false);
    }
  }

  void _toggleSelected(String id) {
    FocusScope.of(context).unfocus();
    setState(() {
      if (!_selectedMessageIds.remove(id)) _selectedMessageIds.add(id);
    });
  }

  void _clearSelection() => setState(_selectedMessageIds.clear);

  Future<void> _forwardSelected(List<MessageEntity> messages) async {
    final forwarded = await context.push<ForwardOutcome>(
      AppUiRoute.forwardMessages,
      extra: ForwardMessagesArgs(
        sourceConversationId: widget.conversationId,
        messages: List.unmodifiable(messages),
        onForwarded: (id) {
          if (mounted) setState(() => _selectedMessageIds.remove(id));
        },
      ),
    );
    if (!mounted || forwarded == null) return;
    _notify(
      LocalizationHelper.of(context).chatForwardConfirmed,
      isError: false,
    );
    // Like other messengers, a forward to one conversation continues there:
    // staying on the source thread left the reader unsure it had gone.
    final target = forwarded.single;
    if (target == null || target.conversationId == widget.conversationId) {
      return;
    }
    if (widget.onOpenConversation case final open?) {
      open(target.conversationId, target.name);
      return;
    }
    context.pushReplacement(
      AppUiRoute.conversationDetailPath(target.conversationId),
      extra: {'contactName': target.name},
    );
  }

  /// Actions proposées à l'appui long sur un message.
  ///
  /// « Modifier » et « Supprimer » ne concernent que ses propres messages : les
  /// proposer sur ceux d'un interlocuteur donnerait une promesse que le backend
  /// refuserait.
  List<PlatformMenuAction> _messageActions(
    BuildContext context,
    ChatMessageData message, {
    required MessageEntity entity,
    required MessageEntity? forwardable,
  }) {
    final l = LocalizationHelper.of(context);
    final marks = ref.read(threadMarksProvider(widget.conversationId));
    final star = marks.stars.contains(message.id);
    final pinned = marks.pinned == message.id;
    return [
      if (forwardable != null) ...[
        PlatformMenuAction(
          label: LocalizationHelper.of(context).chatForward,
          icon: ForwardMessagesScreen.forwardIcon,
          sfSymbol: 'arrowshape.turn.up.right.fill',
          onPressed: () => _forwardSelected([forwardable]),
        ),
        PlatformMenuAction(
          label: LocalizationHelper.of(context).chatForwardSelect,
          icon: Icons.check_circle_outline,
          sfSymbol: 'checkmark.circle',
          onPressed: () => _toggleSelected(message.id),
        ),
      ],
      PlatformMenuAction(
        label: l.threadToolsReply,
        icon: Iconsax.undo,
        sfSymbol: 'arrowshape.turn.up.left',
        onPressed: () => _startReply(message),
      ),
      PlatformMenuAction(
        label: l.threadToolsCopy,
        icon: Iconsax.copy,
        sfSymbol: 'doc.on.doc',
        onPressed: () {
          // A location copies as "lat, lng", which any map search accepts.
          Clipboard.setData(
            ClipboardData(
              text: message.location?.coordinatesText ?? message.text,
            ),
          );
        },
      ),
      PlatformMenuAction(
        label: star ? l.threadToolsUnstar : l.threadToolsStar,
        icon: star ? Icons.star : Icons.star_outline,
        sfSymbol: star ? 'star.fill' : 'star',
        onPressed: () => _changeMark(star: message.id),
      ),
      PlatformMenuAction(
        label: pinned ? l.threadToolsUnpin : l.threadToolsPin,
        icon: pinned ? CupertinoIcons.pin_slash : CupertinoIcons.pin_fill,
        sfSymbol: pinned ? 'pin.slash' : 'pin.fill',
        onPressed: () => _changeMark(pin: pinned ? null : message.id),
      ),
      PlatformMenuAction(
        label: l.threadToolsInfo,
        icon: Icons.info_outline,
        sfSymbol: 'info.circle',
        onPressed: () => _showInfo(entity, message),
      ),
      if (message.isMine &&
          !message.isVoice &&
          !message.hasAttachments &&
          !message.hasDocuments &&
          message.location == null)
        PlatformMenuAction(
          label: l.threadToolsEdit,
          icon: Iconsax.edit_2,
          sfSymbol: 'pencil',
          onPressed: () {
            _editController.text = message.text;
            setState(() => _editing = message);
          },
        ),
      if (message.isMine)
        PlatformMenuAction(
          label: l.threadToolsDelete,
          icon: Iconsax.trash,
          sfSymbol: 'trash',
          isDestructive: true,
          onPressed: () => _deleteMessage(message),
        ),
    ];
  }

  Future<void> _changeMark({String? star, String? pin}) async {
    final marks = ref.read(threadMarksProvider(widget.conversationId).notifier);
    final ok = await (star == null ? marks.pin(pin) : marks.toggleStar(star));
    if (mounted && !ok) {
      _notify(LocalizationHelper.of(context).threadToolsSaveFailed);
    }
  }

  void _showInfo(MessageEntity message, ChatMessageData view) {
    final l = LocalizationHelper.of(context);
    final peer = ref
        .read(supportQueueProvider)
        .value
        ?.where((e) => e.conversationId == widget.conversationId)
        .firstOrNull
        ?.peerId;
    final receipt = message.receipts.where((r) => r.userId == peer).firstOrNull;
    final mine = message.isMine(ref.read(currentUserIdProvider));
    final muted = DesignTokens.getTextColorWithOpacity(context, 0.55);
    context.push(
      AppUiRoute.messageInfo,
      extra: MessageInfoArgs(
        preview: ChatBubble(
          isPreview: true,
          message: view,
          isFirstOfGroup: true,
          isLastOfGroup: true,
          avatarTappable: false,
        ),
        steps: [
          if (mine) ...[
            MessageInfoStep(
              icon: Icons.done_all_rounded,
              label: l.threadToolsRead,
              color: const Color(0xFF34A5E0),
              at: receipt?.readAt,
            ),
            MessageInfoStep(
              icon: Icons.done_all_rounded,
              label: l.threadToolsDelivered,
              color: muted,
              at:
                  receipt?.deliveredAt ??
                  (message.delivery == MessageDelivery.read
                      ? receipt?.readAt
                      : null),
            ),
          ],
          MessageInfoStep(
            icon: Icons.done_rounded,
            label: l.threadToolsSent,
            color: muted,
            at: message.sentAt,
          ),
        ],
      ),
    );
  }

  Future<void> _deleteMessage(ChatMessageData message) async {
    final accepted = await ref
        .read(platformUiProvider)
        .overlays
        .confirm(
          context: context,
          title: 'Supprimer le message ?',
          message: 'Cette action supprime le contenu du message.',
          confirmLabel: 'Supprimer',
          cancelLabel: 'Annuler',
          isDestructive: true,
        );
    if (accepted != true || !mounted) return;
    if (_liveMessageId == message.id) _stopLive();
    final ok = await ref
        .read(threadProvider(widget.conversationId).notifier)
        .delete(message.id);
    if (!mounted || ok) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Suppression impossible.')));
  }

  Future<void> _submitEdit() async {
    final editing = _editing;
    final text = _editController.text.trim();
    if (editing == null || text.isEmpty) return;
    final ok = await ref
        .read(threadProvider(widget.conversationId).notifier)
        .edit(editing.id, text);
    if (!mounted) return;
    if (ok) {
      setState(() => _editing = null);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Modification impossible. Le texte est conservé.'),
        ),
      );
    }
  }

  /// Le fil projeté pour l'affichage, réactions locales appliquées.
  List<ChatMessageData> _visibleMessages(List<MessageEntity> source) {
    final me = ref.read(currentUserIdProvider);
    final entry = ref
        .watch(supportQueueProvider)
        .value
        ?.where((e) => e.conversationId == widget.conversationId)
        .firstOrNull;
    final isSupport = entry?.isSupport == true || entry?.ticketId != null;
    return [
      for (final message in source)
        ChatMessageData.fromMessage(
          message,
          currentUserId: me,
          isSupport: isSupport,
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    if (ModalRoute.isCurrentOf(context) == false && _live != null) {
      _stopLive(notify: false);
    }
    final draft = ref.watch(messageDraftProvider(widget.conversationId));
    final platformUi = ref.watch(platformUiProvider);
    final isApple = platformUi.platform.isApple;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final queue = ref.watch(supportQueueProvider);
    final entry = queue.value
        ?.where((e) => e.conversationId == widget.conversationId)
        .firstOrNull;
    // The inbox entry carries the peer's photo: the header shows it and opens
    // it full screen.
    final conversation = ConversationListItemData(
      id: widget.conversationId,
      name: _conversation.name,
      preview: '',
      timeLabel: '',
      avatarUrl: entry?.avatarUrl,
    );
    final peerRole = entry?.peerRoleLabel;
    final isSupport = entry?.isSupport == true || entry?.ticketId != null;
    final orderNumber = isSupport ? entry?.orderNumber?.trim() : null;
    final async = ref.watch(threadProvider(widget.conversationId));
    final thread = async.value;
    final locked = thread is ThreadLocked;
    final source = thread is ThreadMessages
        ? thread.messages
        : const <MessageEntity>[];
    final messages = _visibleMessages(source);
    final selected = source
        .where(
          (message) =>
              _selectedMessageIds.contains(message.id) && message.canForward,
        )
        .toList();
    final selecting = selected.isNotEmpty;
    final l10n = LocalizationHelper.of(context);

    if (thread is ThreadMessages) _scheduleRead();
    final typing =
        ref.watch(typingUsersProvider(widget.conversationId)).value ??
        const <String, String>{};
    final present =
        ref.watch(conversationPresenceProvider(widget.conversationId)).value ??
        const <String, Map<String, dynamic>>{};
    final me = ref.watch(currentUserIdProvider);
    if (thread is ThreadMessages && me != null) _scheduleAutoSave(source, me);
    final marks = ref.watch(threadMarksProvider(widget.conversationId));
    // A cached thread opens before its catch-up: the unread messages the
    // inbox counts may not be in it yet, so the first-unread position waits
    // for the synced list rather than landing on older history.
    final catchingUp =
        thread is ThreadMessages &&
        thread.catchingUp &&
        (entry?.unreadCount ?? 0) > 0;
    if ((queue.hasValue ||
            !queue.isLoading ||
            widget.initialMessageId != null) &&
        !catchingUp) {
      _trackMessages(source, me, entry?.unreadCount ?? 0);
    }
    final pin = source.where((m) => m.id == marks.pinned).firstOrNull;
    final peerPresent = isConversationPeerPresent(
      peerId: entry?.peerId,
      currentUserId: me,
      isSupport: isSupport,
      members: present,
    );

    // En-tête construit dans le corps, sans barre de navigation.
    //
    // C'est la seule façon d'aligner avatar et nom juste après la flèche : les
    // deux plateformes bornent la zone de début de barre — 56 px pour Material,
    // la largeur d'un bouton retour pour iOS — et un en-tête plus large y
    // déborde. Passer par le titre l'aurait centré, iOS centrant sa zone du
    // milieu quelle que soit sa largeur.
    //
    // Le geste de retour par balayage reste assuré par la route, pas par la
    // barre : il n'est pas perdu.
    final scaffold = Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: Column(
        children: [
          if (selecting)
            Material(
              color: theme.appBarTheme.backgroundColor,
              child: SafeArea(
                bottom: false,
                child: SizedBox(
                  height: kToolbarHeight,
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: l10n.cancel,
                        onPressed: _clearSelection,
                        icon: Icon(
                          Icons.close,
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                      Expanded(
                        child: SectionAppBarTitle(
                          title: l10n.chatForwardCount(selected.length),
                        ),
                      ),
                      IconButton(
                        tooltip: l10n.chatForward,
                        onPressed: () => _forwardSelected(selected),
                        icon: const Icon(ForwardMessagesScreen.forwardIcon),
                      ),
                    ],
                  ),
                ),
              ),
            )
          else
            _ConversationHeader(
              conversation: conversation,
              callAction: SupportCallbackButton(
                conversationId: widget.conversationId,
                eligible:
                    isSupport && entry?.peerRole?.canBeCalledBySupport == true,
              ),
              peerRole: peerRole,
              peerOnline: peerPresent,
              onBack: widget.embedded ? widget.onBack : () => context.pop(),
              onMore: (anchor) => _more(anchor, entry),
              onProfile: () => _profile(entry),
              isApple: isApple,
            ),
          if (orderNumber != null && orderNumber.isNotEmpty)
            Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: entry == null ? null : () => _openTicket(entry),
                child: _ThreadOrderReference(number: orderNumber),
              ),
            ),
          if (_live != null)
            Material(
              color: theme.colorScheme.primaryContainer,
              child: Padding(
                padding: const EdgeInsets.only(left: 16),
                child: Row(
                  children: [
                    const Icon(Icons.my_location, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        l10n.threadToolsLiveActive,
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                    TextButton(
                      onPressed: _stopLive,
                      child: Text(l10n.threadToolsStop),
                    ),
                  ],
                ),
              ),
            ),
          if (_results case final hits?) _hitBar(hits, l10n),
          if (marks.pinned != null &&
              pin?.isDeleted != true &&
              !selecting &&
              !locked)
            Material(
              color: theme.colorScheme.primary.withValues(alpha: 0.06),
              child: InkWell(
                onTap: () => _scrollToMessage(marks.pinned!),
                child: Padding(
                  padding: const EdgeInsets.only(left: 16),
                  child: Row(
                    children: [
                      Icon(
                        CupertinoIcons.pin_fill,
                        size: 16,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          pin == null
                              ? l10n.threadToolsPinned
                              : messagePreview(pin, l10n),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium,
                        ),
                      ),
                      IconButton(
                        tooltip: l10n.threadToolsUnpin,
                        icon: const Icon(CupertinoIcons.pin_slash, size: 17),
                        onPressed: () => _changeMark(pin: null),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          // Le motif ne couvre que la zone des messages.
          //
          // Posé sur tout l'écran, il traversait le composer et le bandeau de
          // réponse : en thème clair, les traits du dessin passaient à travers
          // le champ de saisie, qui devenait à peine lisible. Le thème sombre le
          // masquait, ce qui rendait le défaut invisible d'un côté seulement.
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(
                  child: IgnorePointer(
                    child: Opacity(
                      // Discret : le motif doit se deviner derrière les bulles,
                      // pas concurrencer le texte qu'elles portent.
                      opacity: isDark ? 0.5 : 0.55,
                      child: Image.asset(
                        isDark
                            ? AppImages.chatPatternDark
                            : AppImages.chatPatternLight,
                        // Répété plutôt qu'étiré : une image unique déformée sur
                        // un iPad n'aurait plus rien du dessin d'origine.
                        repeat: ImageRepeat.repeat,
                        alignment: Alignment.topLeft,
                      ),
                    ),
                  ),
                ),
                if (async.isLoading && !async.hasValue)
                  const Center(child: CircularProgressIndicator())
                else if (locked || (async.hasError && !async.hasValue))
                  _ThreadError(
                    // Nul quand l'accès est simplement à prendre : ce n'est pas
                    // une erreur, et le widget doit le dire autrement.
                    error: locked ? null : async.error,
                    // Qui détient le dossier, s'il est déjà pris. C'est la
                    // différence entre « à prendre » et « pas pour vous ».
                    heldBy: locked ? _assigneeName : null,
                    // A failed first load has no thread to refresh: it is
                    // rebuilt, which also restores its realtime listeners.
                    onRetry: locked
                        ? () => ref
                              .read(
                                threadProvider(widget.conversationId).notifier,
                              )
                              .refresh()
                        : () => ref.invalidate(
                            threadProvider(widget.conversationId),
                          ),
                  )
                else
                  NotificationListener<ScrollNotification>(
                    onNotification: (notification) {
                      _onThreadScroll(notification);
                      _scheduleRead();
                      return false;
                    },
                    // Pull to refresh remains available on short conversations.
                    child: PlatformReversedRefresh(
                      onRefresh: _refreshThread,
                      child: StickyDateList(
                        restorationId:
                            'messages-${me ?? 'pending'}-${widget.conversationId}',
                        controller: _scroll,
                        now: DateTime.now(),
                        padding: const EdgeInsets.symmetric(
                          vertical: DesignTokens.spaceM,
                        ),
                        messages: [
                          for (var i = 0; i < messages.length; i++)
                            DatedMessage(
                              sentAt: messages[i].sentAt ?? DateTime.now(),
                              child: _withUnreadMarker(
                                source[i],
                                _buildBubble(
                                  context,
                                  platformUi,
                                  messages,
                                  i,
                                  entity: source[i],
                                  selecting: selecting,
                                  marks: marks,
                                ),
                                l10n,
                              ),
                            ),
                          // Someone typing shows as their bubble with
                          // bouncing dots, under the newest message. It keeps
                          // that message's day so no new day pill appears.
                          if (typing.isNotEmpty)
                            DatedMessage(
                              sentAt: messages.isEmpty
                                  ? DateTime.now()
                                  : messages.last.sentAt ?? DateTime.now(),
                              child: const TypingBubble(),
                            ),
                        ],
                      ),
                    ),
                  ),
                ..._navigationControls(l10n),
              ],
            ),
          ),
          if ((thread is ThreadMessages && thread.syncError != null) ||
              (async.hasError && async.hasValue))
            const Text(
              'Actualisation impossible. Les messages affichés sont conservés.',
            ),
          if (_editing != null)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _editController,
                      maxLines: 3,
                      minLines: 1,
                      decoration: const InputDecoration(
                        labelText: 'Modifier le message',
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Annuler',
                    onPressed: () => setState(() => _editing = null),
                    icon: const Icon(Icons.close),
                  ),
                  IconButton(
                    tooltip: 'Enregistrer',
                    onPressed: _submitEdit,
                    icon: const Icon(Icons.check),
                  ),
                ],
              ),
            )
          else if (_recording)
            VoiceRecorderBar(
              gesture: _voiceGesture,
              onSend: _sendVoice,
              onCancel: () => setState(() => _recording = false),
            )
          else
            Visibility(
              visible: !selecting,
              maintainState: true,
              child: MessageComposer(
                key: ValueKey(
                  'composer-${me ?? 'pending'}-${widget.conversationId}',
                ),
                restorationId:
                    'composer-${me ?? 'pending'}-${widget.conversationId}',
                onSend: _send,
                initialText: draft,
                onDraftChanged: (text) => ref
                    .read(messageDraftProvider(widget.conversationId).notifier)
                    .set(text),
                onTyping: _typingChanged,
                voiceGesture: _voiceGesture,
                onSendPhotos: (paths, caption) =>
                    _sendFiles(paths, MessageType.image, content: caption),
                onPickDocument: _sendDocument,
                onPickVideo: (file) => _sendDocument(file, isVideo: true),
                onShareLiveLocation:
                    _live == null &&
                        ref.read(currentLocationServiceProvider).isAvailable &&
                        me != null
                    ? _shareLive
                    : null,
                onShareLocation:
                    ref.read(currentLocationServiceProvider).isAvailable
                    ? _shareLocation
                    : null,
                placeholder: 'Écrire un message…',
                replyTo: _replyTo,
                onCancelReply: () => setState(() => _replyTo = null),
                onRecordVoice: () => setState(() => _recording = true),
              ),
            ),
          if (selecting) const SafeArea(top: false, child: SizedBox.shrink()),
        ],
      ),
    );
    return PopScope(
      canPop: !selecting,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && selecting) _clearSelection();
      },
      child: VoiceThreadPlaylist(
        key: ValueKey(widget.conversationId),
        conversationId: widget.conversationId,
        messages: messages,
        resolveSource: (id, source) => ref
            .read(threadProvider(widget.conversationId).notifier)
            .cachedVoiceSource(id, source),
        child: scaffold,
      ),
    );
  }

  /// Assemble une bulle et les trois gestes qui l'entourent.
  ///
  /// L'ordre d'emballage compte : le menu contextuel est **à l'intérieur** du
  /// glissement. L'inverse ferait porter le drag horizontal par le widget que
  /// `CupertinoContextMenu` extrait de l'arbre à l'ouverture, et le geste se
  /// retrouverait orphelin.
  Widget _buildBubble(
    BuildContext context,
    PlatformUi platformUi,
    List<ChatMessageData> messages,
    int index, {
    required MessageEntity entity,
    required bool selecting,
    required ThreadMarks marks,
  }) {
    final rawMessage = messages[index];

    if (entity.isDeleted) {
      final theme = Theme.of(context);
      return KeyedSubtree(
        key: _messageKeys.putIfAbsent(rawMessage.id, GlobalKey.new),
        child: Align(
          alignment: rawMessage.isOutgoing
              ? Alignment.centerRight
              : Alignment.centerLeft,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Text(
              LocalizationHelper.of(context).chatMessageDeleted,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
      );
    }
    final message = _withSender(rawMessage);

    if (entity.type == MessageType.system) {
      return Padding(
        padding: const EdgeInsets.all(12),
        child: Center(
          child: Text(
            message.text,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.labelSmall,
          ),
        ),
      );
    }

    final position = _groupPosition(messages, index);
    final key = _messageKeys.putIfAbsent(message.id, GlobalKey.new);

    // Deux exemplaires distincts, et c'est nécessaire : celui de la liste porte
    // une `GlobalKey` — indispensable pour `ensureVisible` — et une clé ne peut
    // être montée qu'à un seul endroit. Passer ce même widget au panneau
    // d'actions la dupliquait, et la mise en page partait en contraintes
    // infinies.
    final canShowActions =
        !message.isTyping &&
        message.status != MessageStatus.sending &&
        message.status != MessageStatus.failed;
    void showActions() => showContextActions(
      context: context,
      // L'exemplaire sans clé : le panneau en affiche une copie.
      preview: ChatBubble(
        isPreview: true,
        message: message,
        isFirstOfGroup: position.isFirst,
        isLastOfGroup: position.isLast,
        showAuthorAlways: true,
        avatarTappable: false,
      ),
      alignEnd: message.isOutgoing,
      selectedReaction: message.reaction,
      actions: _messageActions(
        context,
        message,
        entity: entity,
        forwardable: entity.canForward && !_recording && _editing == null
            ? entity
            : null,
      ),
      onReact: (emoji) => _react(message, emoji),
    );

    final bubble = ChatBubble(
      message: message,
      onOpenLocation: (location) => _openLocation(
        location,
        moreActions: canShowActions ? showActions : null,
      ),
      isFirstOfGroup: position.isFirst,
      isLastOfGroup: position.isLast,
      starred: marks.stars.contains(message.id),
      forwarded: marks.forwarded.contains(message.id),
      showAuthorAlways: true,
      resolveVoiceSource: (source) => ref
          .read(threadProvider(widget.conversationId).notifier)
          .cachedVoiceSource(message.id, source),
      onTapQuote: _scrollToMessage,
      onOpenGallery: _openGallery,
      onRetryImages: () async {
        await ref
            .read(threadProvider(widget.conversationId).notifier)
            .refreshMessageAttachments(message.id);
        // A picture the gallery could not get offline is tried again too.
        _autoSaveFingerprint = null;
        if (mounted) setState(() {});
      },
      onOpenDocument: _openDocument,
      onSaveDocument: _saveDocument,
      uploadProgress: message.status == MessageStatus.sending
          ? ref
                .read(threadProvider(widget.conversationId).notifier)
                .uploadProgress(message.id)
          : null,
    );

    final keyed = KeyedSubtree(
      key: key,
      child: _Highlightable(active: _highlighted == message.id, child: bubble),
    );

    if (selecting) {
      if (!entity.canForward) return IgnorePointer(child: keyed);
      final selected = _selectedMessageIds.contains(message.id);
      final colors = Theme.of(context).colorScheme;
      return Semantics(
        button: true,
        selected: selected,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _toggleSelected(message.id),
          onLongPress: () => _toggleSelected(message.id),
          child: ColoredBox(
            color: selected
                ? colors.primary.withValues(alpha: 0.11)
                : Colors.transparent,
            child: Row(
              children: [
                const SizedBox(width: 8),
                Icon(
                  selected ? Icons.check_circle : Icons.radio_button_unchecked,
                  color: selected ? colors.primary : colors.onSurfaceVariant,
                  size: 20,
                ),
                Expanded(child: IgnorePointer(child: keyed)),
              ],
            ),
          ),
        ),
      );
    }

    // L'indicateur de saisie n'est pas un message : rien à citer, à copier ni
    // sur quoi réagir.
    if (message.isTyping || message.status == MessageStatus.sending) {
      return keyed;
    }
    if (message.status == MessageStatus.failed) {
      return Column(
        children: [
          keyed,
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: () => ref
                    .read(threadProvider(widget.conversationId).notifier)
                    .retryAttachment(message.id),
                child: const Text('Réessayer'),
              ),
              TextButton(
                onPressed: () => ref
                    .read(threadProvider(widget.conversationId).notifier)
                    .discardAttachment(message.id),
                child: const Text('Supprimer'),
              ),
            ],
          ),
        ],
      );
    }

    return SwipeToReply(
      onReply: () => _startReply(message),
      child: GestureDetector(
        onDoubleTap: () => _react(message, '❤️'),
        onLongPress: showActions,
        child: keyed,
      ),
    );
  }

  /// Ouvre le lot de photos en plein écran, sur la première image.
  ///
  /// Passe par la route déclarée plutôt que par un `Navigator.push` : la
  /// visionneuse est un overlay non opaque, et c'est `CustomTransitionPage` qui
  /// laisse voir le fil pendant le fondu.
  void _openGallery(List<String> images) {
    context.push(
      AppUiRoute.imageViewer,
      extra: {'images': images, 'initialIndex': 0, 'downloadable': true},
    );
  }

  /// Détermine si l'entrée [index] ouvre ou ferme une série du même auteur.
  ///
  /// Une série est rompue par un changement d'auteur **ou** par un changement de
  /// jour : deux messages du même auteur séparés par une nuit ne forment pas un
  /// bloc.
  ({bool isFirst, bool isLast}) _groupPosition(
    List<ChatMessageData> messages,
    int index,
  ) {
    final current = messages[index];

    bool sameGroup(int other) {
      if (other < 0 || other >= messages.length) return false;
      final m = messages[other];
      if (m.isOutgoing != current.isOutgoing ||
          m.senderId != current.senderId) {
        return false;
      }
      if (m.sentAt == null || current.sentAt == null) return true;
      return ChatDateFormatter.dayKey(m.sentAt!) ==
          ChatDateFormatter.dayKey(current.sentAt!);
    }

    return (isFirst: !sameGroup(index - 1), isLast: !sameGroup(index + 1));
  }
}

/// En-tête du fil : retour, avatar, nom, puis les actions.
///
/// Remplace la barre de navigation, dont la zone de début est trop étroite pour
/// ce contenu sur les deux plateformes.
class _ConversationHeader extends StatelessWidget {
  const _ConversationHeader({
    required this.conversation,
    required this.onBack,
    required this.onMore,
    required this.onProfile,
    required this.isApple,
    this.callAction,
    this.peerRole,
    this.peerOnline = false,
  });

  final ConversationListItemData conversation;

  final VoidCallback? onBack;

  /// Receives the context of the button, for the menu to open over it.
  final void Function(BuildContext anchor) onMore;
  final VoidCallback onProfile;
  final bool isApple;
  final Widget? callAction;
  final String? peerRole;
  final bool peerOnline;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Container(
      padding: EdgeInsets.only(
        top: MediaQuery.paddingOf(context).top + DesignTokens.spaceS,
        bottom: DesignTokens.spaceS,
        left: DesignTokens.spaceS,
        right: DesignTokens.spaceS,
      ),
      decoration: BoxDecoration(
        // Aplat opaque : le fil défile juste en dessous, et un en-tête
        // translucide laisserait les bulles le traverser.
        color: !isApple && !isDark
            ? Colors.white
            : theme.scaffoldBackgroundColor,
        border: Border(
          bottom: BorderSide(
            color: DesignTokens.getBorderColor(isDark, opacity: 0.12),
            width: DesignTokens.borderWidthThin,
          ),
        ),
      ),
      // Pas de `mainAxisSize.min` : la rangée doit accepter la largeur qu'on lui
      // donne pour que le nom s'y ellipse.
      child: Row(
        children: [
          if (onBack != null)
            GestureDetector(
              onTap: onBack,
              behavior: HitTestBehavior.opaque,
              child: Padding(
                // Marge à droite du chevron : seul, il fait 26 px, très en deçà de
                // la cible de 44 pt attendue sur iOS.
                padding: const EdgeInsets.only(right: DesignTokens.spaceXs),
                child: Icon(
                  CupertinoIcons.chevron_back,
                  size: 24,
                  color: isApple
                      ? theme.colorScheme.primary
                      : (isDark ? theme.colorScheme.onSurface : Colors.black),
                ),
              ),
            ),
          TappableAvatar(
            photoUrl: conversation.avatarUrl,
            name: conversation.name,
            roleLabel: peerRole,
            heroTag: 'profile-photo:header:${conversation.id}',
            child: PresenceAvatar(
              name: conversation.name,
              avatarUrl: conversation.avatarUrl,
              // No presence dot here: "online" is already written under the
              // name, and two green marks side by side said it twice.
              // 38 et non 30 : en dessous, la pastille ne tient plus son rang face
              // au nom en `headline` (17 pt gras) et l'en-tête paraît déséquilibré.
              // C'est aussi l'ordre de grandeur retenu par Messages et WhatsApp.
              size: 38,
            ),
          ),
          const SizedBox(width: DesignTokens.spaceS),
          // `Expanded` et non `Flexible` : le second laisse le nom à sa largeur
          // naturelle, et l'action de droite venait alors se coller au texte au
          // lieu de rester au bord de l'en-tête.
          Expanded(
            child: GestureDetector(
              // Le nom mène à la fiche du contact, comme sur iOS.
              onTap: onProfile,
              behavior: HitTestBehavior.opaque,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ConversationTitle(
                    name: conversation.name,
                    nameStyle: theme.textTheme.titleMedium
                        ?.merge(AppleType.headline)
                        .copyWith(
                          fontSize: 16,
                          height: 21 / 16,
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                  if (peerRole != null || peerOnline)
                    Wrap(
                      spacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (peerRole != null)
                          Text(peerRole!, style: theme.textTheme.bodySmall),
                        ConversationOnlineStatus(online: peerOnline),
                      ],
                    ),
                ],
              ),
            ),
          ),
          ?callAction,
          Builder(
            builder: (anchor) => IconButton(
              tooltip: LocalizationHelper.of(context).threadToolsMore,
              onPressed: () => onMore(anchor),
              icon: Icon(
                isApple ? CupertinoIcons.ellipsis : Icons.more_vert_rounded,
                size: DesignTokens.iconM,
                color: DesignTokens.getTextColorWithOpacity(context, 0.7),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Full order reference, kept in view independently of the scrolling messages.
class _ThreadOrderReference extends StatelessWidget {
  const _ThreadOrderReference({required this.number});

  final String number;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ColoredBox(
      color: theme.colorScheme.primary.withValues(alpha: 0.05),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: DesignTokens.spaceM,
          vertical: DesignTokens.spaceS,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Iconsax.box, size: 16, color: theme.colorScheme.primary),
            const SizedBox(width: DesignTokens.spaceS),
            Flexible(
              child: Text(
                LocalizationHelper.of(context).chatOrderNumber(number),
                style: theme.textTheme.bodySmall
                    ?.merge(AppleType.footnote)
                    .copyWith(
                      color: theme.colorScheme.onSurface,
                      fontWeight: FontWeight.w500,
                    ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Voile passager posé sur une bulle qu'on vient de rejoindre.
///
/// Un fond translucide plutôt qu'une bordure : la bulle a déjà la sienne, et
/// deux traits concurrents se lisent comme un défaut d'alignement.
class _Highlightable extends StatelessWidget {
  const _Highlightable({required this.child, required this.active});

  final Widget child;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: DesignTokens.durationSlow,
      curve: Curves.easeOut,
      decoration: BoxDecoration(
        color: active
            ? Theme.of(context).colorScheme.primary.withValues(alpha: 0.14)
            : Colors.transparent,
        borderRadius: DesignTokens.borderRadiusM,
      ),
      child: child,
    );
  }
}

/// Ce que le fil affiche quand il ne peut pas se charger.
///
/// Le cas courant n'est pas une panne : un admin qui n'a pas encore pris le
/// dossier n'est pas participant de la conversation, et l'API le lui refuse.
/// Lui montrer « erreur réseau » l'enverrait chercher un problème inexistant.
class _ThreadError extends StatelessWidget {
  const _ThreadError({required this.error, required this.onRetry, this.heldBy});

  /// Agent qui détient déjà le dossier. Nul s'il est libre.
  final String? heldBy;

  /// Nul lorsque le fil est seulement verrouillé, faute de prise en charge.
  final Object? error;
  final VoidCallback onRetry;

  /// Se saisir du dossier — la seule action qui débloque un fil inaccessible.

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isNotParticipant = error == null;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(DesignTokens.spaceXl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isNotParticipant ? Iconsax.lock_1 : Iconsax.cloud_cross,
              size: 44,
              color: DesignTokens.getTextColorWithOpacity(context, 0.3),
            ),
            const SizedBox(height: DesignTokens.spaceM),
            Text(
              !isNotParticipant
                  ? 'Conversation indisponible'
                  : heldBy != null
                  ? 'Dossier suivi par $heldBy'
                  : 'Dossier non pris en charge',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium?.merge(AppleType.headline),
            ),
            const SizedBox(height: DesignTokens.spaceS),
            Text(
              !isNotParticipant
                  ? error.toString().replaceFirst('Exception: ', '')
                  : heldBy != null
                  ? 'Votre premier envoi reprendra cette discussion.'
                  : 'Votre premier envoi prendra en charge cette discussion.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium
                  ?.merge(AppleType.subheadline)
                  .copyWith(
                    color: DesignTokens.getTextColorWithOpacity(context, 0.55),
                  ),
            ),
            const SizedBox(height: DesignTokens.spaceL),
            FilledButton(onPressed: onRetry, child: const Text('Réessayer')),
          ],
        ),
      ),
    );
  }
}
