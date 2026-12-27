import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:iconsax/iconsax.dart';
import 'package:path_provider/path_provider.dart';

import '../../../config/theme/design_tokens.dart';
import '../../../core/constants/app_ui_route.dart';
import '../../../core/platform/platform_ui.dart';
import '../../../core/platform/platform_ui_provider.dart';
import '../../../core/providers/auth/auth_provider.dart';
import '../../../core/providers/location/location_provider.dart';
import '../../../core/providers/media/media_provider.dart';
import '../../../core/providers/messaging/draft_provider.dart';
import '../../../core/providers/messaging/inbox_tools_provider.dart';
import '../../../core/providers/messaging/thread_marks_provider.dart';
import '../../../core/services/current_location_service.dart';
import '../../../core/services/document_file_service.dart';
import '../../../core/services/wattisend_session.dart';
import '../../../core/services/whatsapp_updates.dart';
import '../../../core/utils/chat_contact_message.dart';
import '../../../core/utils/chat_location_message.dart';
import '../../../core/utils/localization_helper.dart';
import '../../../core/whatsapp/whatsapp_holder.dart';
import '../../../core/whatsapp/whatsapp_repository.dart';
import '../../../core/whatsapp/whatsapp_stickers.dart';
import '../../../core/whatsapp/whatsapp_store.dart';
import '../../../domain/entity/messaging/conversation_list_entry.dart';
import '../../../domain/entity/messaging/message_entity.dart';
import '../../shared/models/conversation_view_data.dart';
import '../../widgets/chat/chat_location_widgets.dart';
import '../../widgets/common/context_actions_panel.dart';
import '../../widgets/common/platform_refresh.dart';
import '../../widgets/inbox/inbox_avatar.dart';
import '../../widgets/profile_photo/avatar_card.dart';
import '../conversation_detail/contact_info_screen.dart';
import '../conversation_detail/conversation_header.dart';
import '../conversation_detail/forward_messages_screen.dart';
import '../conversation_detail/photo_draft/photo_markup.dart';
import '../conversation_detail/thread_media.dart';
import '../conversation_detail/thread_navigation.dart';
import '../conversation_detail/widgets/chat_contact_actions.dart';
import '../conversation_detail/widgets/call_trace.dart';
import '../conversation_detail/widgets/chat_bubble.dart';
import '../conversation_detail/widgets/deleted_message.dart';
import '../conversation_detail/widgets/message_selection.dart';
import '../conversation_detail/widgets/chat_layout.dart';
import '../conversation_detail/widgets/message_composer.dart';
import '../conversation_detail/widgets/message_interactions.dart';
import '../conversation_detail/widgets/sticky_date_list.dart';
import '../conversation_detail/widgets/thread_bars.dart';
import '../conversation_detail/widgets/thread_header_actions.dart';
import '../conversation_detail/widgets/voice_capture_gesture.dart';
import '../conversation_detail/widgets/voice_playback_host.dart';
import '../conversation_detail/widgets/voice_recorder_bar.dart';
import 'whatsapp_call_screen.dart';
import 'whatsapp_contact_screen.dart';
import 'whatsapp_holder_bar.dart';
import 'whatsapp_message_view.dart';
import 'whatsapp_sticker_sheet.dart';
import 'whatsapp_template_sheet.dart';

/// One WhatsApp conversation, with the 01 Chat thread components.
///
/// The messages come from the device: the screen never waits for the network
/// to show what it already knows.
class WhatsAppThreadScreen extends ConsumerStatefulWidget {
  const WhatsAppThreadScreen({
    super.key,
    required this.thread,
    this.name,
    this.messageId,
  });

  final String thread;
  final String? name;

  /// The message to open at.
  final String? messageId;

  @override
  ConsumerState<WhatsAppThreadScreen> createState() =>
      _WhatsAppThreadScreenState();
}

class _WhatsAppThreadScreenState extends ConsumerState<WhatsAppThreadScreen>
    with ThreadNavigation<WhatsAppThreadScreen> {
  late final WhatsAppRepository _repository = ref.read(
    whatsAppRepositoryProvider,
  )!;
  late final WhatsAppUpdates _updates = ref.read(whatsappUpdatesProvider);
  final _visibilityKey = Object();
  final _replyFocus = FocusNode();
  final _voiceGesture = VoiceCaptureGesture();
  ChatReplyPreview? _replyTo;
  bool _recording = false;
  bool _acting = false;
  bool _forwarding = false;

  /// Messages picked to be forwarded together.
  final _selected = <String>{};
  Timer? _presence;

  /// Messages waiting when the conversation was opened: it opens there.
  int _unread = 0;

  @override
  String get threadId => '${ConversationListEntry.whatsAppPrefix}$_id';
  @override
  String? get openingMessageId => widget.messageId;
  @override
  List<ThreadItem> get threadItems => [
    for (final row in (_snapshot?.items ?? const <WhatsAppRow>[]).reversed)
      if (row['type'] != 'reaction')
        (
          id: row['id'] as String,
          incoming:
              row['direction'] == 'inbound' &&
              !WhatsAppMessageView.isDeleted(row),
        ),
  ];
  @override
  bool get hasOlder => _snapshot?.next != null;
  @override
  bool get readingOlder => false;
  @override
  Future<void> readOlder() => _repository.older(_id);

  String get _id => widget.thread;
  WhatsAppThreadSnapshot? get _snapshot => _repository.thread(_id);
  Map<String, dynamic> get _info => _snapshot?.info ?? const {};
  bool get _mine => _info['mine'] == true;
  bool get _writable => _info['can_reply'] == true;
  WhatsAppHolder get _holder => WhatsAppHolder.of(_info);
  bool get _window {
    if (_info['window_open'] != true) return false;
    // A stored conversation may be older than its reply window.
    final end = whatsAppDate(_info['window_expires_at']);
    return end == null || end.isAfter(DateTime.now());
  }

  bool get _canSend => _mine && _writable && _repository.allows('send');
  bool get _canMedia =>
      _canSend &&
      _window &&
      _info['attachments'] == true &&
      _repository.allows('send', attachment: true);

  String get _customer {
    final contact = _info['contact'];
    final row = _repository.conversation(_id);
    for (final name in [
      row?['name'],
      if (contact is Map) contact['name'],
      widget.name,
      if (contact is Map) contact['phone'],
    ]) {
      if (name is String && name.trim().isNotEmpty) return whatsAppName(name);
    }
    return 'WhatsApp';
  }

  @override
  void initState() {
    super.initState();
    _updates.visible[_visibilityKey] = threadId;
    final row = _repository.conversation(_id);
    if (row != null) _unread = _repository.unread(row);
    _repository
      ..addListener(_changed)
      ..open(_id);
    // "Active just now" goes away on its own.
    _presence = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _seen();
      unawaited(ref.read(inboxToolsProvider.notifier).clearReminder(threadId));
    });
  }

  @override
  void dispose() {
    _presence?.cancel();
    _updates.visible.remove(_visibilityKey);
    _repository
      ..removeListener(_changed)
      ..close(_id);
    disposeNavigation();
    _replyFocus.dispose();
    _voiceGesture.dispose();
    super.dispose();
  }

  void _changed() {
    if (!mounted) return;
    setState(() {
      if (!_mine) _recording = false;
      if (!_canSend) _replyTo = null;
    });
    _seen();
  }

  void _seen() {
    if (!mounted ||
        ModalRoute.of(context)?.isCurrent != true ||
        (WidgetsBinding.instance.lifecycleState ?? AppLifecycleState.resumed) !=
            AppLifecycleState.resumed) {
      return;
    }
    _repository.seen(_id);
  }

  void _notify(String message, {bool isError = true}) {
    if (!mounted) return;
    ref
        .read(platformUiProvider)
        .overlays
        .notify(context: context, message: message, isError: isError);
  }

  // ─────────────────────────────── Sending ──────────────────────────────

  Future<bool> _sendText(String text) async {
    if (!_canSend || !_window) return false;
    final reply = _replyTo?.messageId;
    ref.read(messageDraftProvider(threadId).notifier).set('');
    setState(() => _replyTo = null);
    unawaited(_repository.send(_id, text: text, replyTo: reply));
    return true;
  }

  /// WhatsApp has contact cards of its own. They leave one after another, in
  /// the order they were picked.
  void _sendContacts(List<ChatContact> contacts) {
    if (!_canSend || !_window) return;
    final reply = _replyTo?.messageId;
    setState(() => _replyTo = null);
    for (final (index, contact) in contacts.indexed) {
      unawaited(
        _repository.send(
          _id,
          replyTo: index == 0 ? reply : null,
          attachment: {
            'type': 'contact',
            'name': contact.name,
            'phone': contact.phones.first,
          },
        ),
      );
    }
  }

  Future<void> _sendFiles(
    List<String> paths,
    String type, {
    String caption = '',
    String? filename,
  }) async {
    if (!_canMedia) return;
    final reply = _replyTo?.messageId;
    setState(() => _replyTo = null);
    for (final (index, original) in paths.indexed) {
      try {
        final path = type == 'image'
            ? await _sendablePhoto(original)
            : original;
        final name = filename ?? path.split(Platform.pathSeparator).last;
        final limit = WhatsAppRepository.limits[type]!;
        if (type == 'video' &&
            !const {
              'mp4',
              '3gp',
            }.contains(name.split('.').last.toLowerCase())) {
          _notify('WhatsApp accepte seulement les vidéos MP4.');
          return;
        }
        if (await File(path).length() > limit) {
          _notify(
            'Fichier trop volumineux. WhatsApp accepte ${limit ~/ 1048576} Mo au maximum ici.',
          );
          return;
        }
        await _repository.send(
          _id,
          text: index == 0 ? caption : '',
          replyTo: index == 0 ? reply : null,
          type: type,
          path: path,
          filename: name,
        );
      } catch (_) {
        _notify('Impossible de lire la pièce jointe.');
        return;
      }
    }
  }

  /// WhatsApp takes JPEG and PNG pictures up to 5 MB: anything else is
  /// converted here instead of being refused.
  Future<String> _sendablePhoto(String path) async {
    final extension = path.split('.').last.toLowerCase();
    final fits =
        await File(path).length() <= WhatsAppRepository.limits['image']!;
    if (fits && const {'jpg', 'jpeg', 'png'}.contains(extension)) return path;
    final image = await loadDraftImage(path, maxSide: 1600);
    try {
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      final folder = await getTemporaryDirectory();
      final file = File(
        '${folder.path}/photo_${DateTime.now().microsecondsSinceEpoch}.png',
      );
      await file.writeAsBytes(data!.buffer.asUint8List());
      return file.path;
    } finally {
      image.dispose();
    }
  }

  Future<void> _sendSticker(WhatsAppSticker sticker) async {
    final path = _repository.stickers.file(sticker);
    if (!_canMedia || path == null) {
      _notify('Ce sticker ne peut pas être envoyé maintenant.');
      return;
    }
    final reply = _replyTo?.messageId;
    setState(() => _replyTo = null);
    await _repository.send(
      _id,
      replyTo: reply,
      type: 'sticker',
      path: path,
      filename: 'sticker.webp',
      assetId: sticker.id,
    );
  }

  Future<void> _openSticker(String message, String path) async {
    _replyFocus.unfocus();
    final note = await showWhatsAppSticker(
      context,
      _repository,
      thread: _id,
      message: message,
      path: path,
    );
    if (note != null) _notify(note, isError: false);
  }

  Future<void> _sendLocation() async {
    final l = LocalizationHelper.of(context);
    final overlays = ref.read(platformUiProvider).overlays;
    final result = await ref.read(currentLocationServiceProvider).locate();
    if (!mounted || !_canMedia) return;
    if (result is! LocationFound) {
      _notify(l.chatLocationUnavailable);
      return;
    }
    final point = result.location;
    final accepted = await overlays.confirm(
      context: context,
      title: l.chatLocationConfirmTitle,
      message:
          '${l.chatLocationConfirmBody(result.accuracyMeters.round())}\n\n${point.coordinatesText}',
      confirmLabel: l.chatLocationSend,
      cancelLabel: l.cancel,
    );
    if (accepted != true || !mounted || !_canMedia) return;
    await _repository.send(
      _id,
      attachment: {
        'type': 'location',
        'latitude': point.latitude,
        'longitude': point.longitude,
      },
    );
  }

  Future<void> _pickTemplate() async {
    if (!_mine) {
      _notify('Prenez d’abord la main pour envoyer un modèle.');
      return;
    }
    _replyFocus.unfocus();
    await showWhatsAppTemplates(context, _repository, _id);
  }

  // ─────────────────────────────── Actions ──────────────────────────────

  Future<void> _act(
    String operation, {
    Map<String, dynamic> more = const {},
  }) async {
    if (_acting || !_repository.allows(operation)) return;
    setState(() => _acting = true);
    final refusal = await _repository.act(_id, operation, more: more);
    if (!mounted) return;
    setState(() => _acting = false);
    if (refusal != null) {
      _notify(refusal);
    } else if (operation == 'takeover' && _canSend && _window) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _replyFocus.requestFocus();
      });
    }
  }

  /// Takes the conversation. Somebody else's place is never taken unasked.
  Future<bool> _takeOver({bool ask = false}) async {
    final holder = _holder;
    if (ask || holder.isTaken) {
      final accepted = await ref
          .read(platformUiProvider)
          .overlays
          .confirm(
            context: context,
            title: holder.isTaken ? 'Prendre la relève ?' : 'Prendre la main ?',
            message: holder.isTaken
                ? '${holder.sentence} Si vous continuez, cette personne ne pourra plus répondre à ce client.'
                : 'Pour répondre ou réagir, prenez la main sur cette conversation. L’IA n’y répondra plus.',
            confirmLabel: holder.isTaken
                ? 'Prendre la relève'
                : 'Prendre la main',
            cancelLabel: LocalizationHelper.of(context).cancel,
          );
      if (accepted != true || !mounted) return false;
    }
    await _act('takeover', more: {if (holder.isTaken) 'replace': true});
    return true;
  }

  /// Makes sure the agent can write to the customer now, and offers what is
  /// missing: a gesture never stays without an answer.
  Future<bool> _ready() async {
    final overlays = ref.read(platformUiProvider).overlays;
    final cancel = LocalizationHelper.of(context).cancel;
    if (!_mine && _holder.canTakeOver && _repository.allows('takeover')) {
      if (!await _takeOver(ask: true)) return false;
      // A refusal has been told already.
      if (!mounted || !_mine) return false;
    }
    if (!_canSend) {
      _notify('Vous avez accès à cette conversation en lecture seule.');
      return false;
    }
    if (_window) return true;
    final template = await overlays.confirm(
      context: context,
      title: 'Fenêtre de réponse fermée',
      message:
          'Le client n’a pas écrit depuis 24 h : WhatsApp n’accepte plus de réponse ni de réaction. Un modèle permet de le recontacter.',
      confirmLabel: 'Envoyer un modèle',
      cancelLabel: cancel,
    );
    if (template == true && mounted) await _pickTemplate();
    return false;
  }

  Future<void> _assign() async {
    final result = await _repository.request('agents');
    if (!mounted || !_repository.allows('assign')) return;
    final items = result.data?['items'];
    final agents = items is List
        ? items.whereType<Map<String, dynamic>>().toList()
        : const <Map<String, dynamic>>[];
    final choice = await showDialog<String>(
      context: context,
      builder: (context) => Consumer(
        builder: (context, ref, _) {
          if (ref
                  .watch(whatsappPermissionsProvider)
                  .value
                  ?.contains('assign') !=
              true) {
            return const SimpleDialog(title: Text('Accès indisponible'));
          }
          return SimpleDialog(
            title: const Text('Attribuer la conversation'),
            children: [
              if (agents.isEmpty)
                const SimpleDialogOption(child: Text('Aucun agent disponible')),
              for (final agent in agents)
                if (agent['id'] is String)
                  SimpleDialogOption(
                    onPressed: () => Navigator.pop(context, agent['id']),
                    child: Text(
                      (agent['name'] ??
                              agent['email'] ??
                              agent['subject'] ??
                              agent['id'])
                          .toString(),
                    ),
                  ),
            ],
          );
        },
      ),
    );
    if (mounted && choice != null) {
      await _act('assign', more: {'agent_id': choice});
    }
  }

  void _call() {
    _replyFocus.unfocus();
    unawaited(startWhatsAppCall(context, ref, _repository, _id, _customer));
  }

  Future<void> _contact() async {
    _replyFocus.unfocus();
    final outcome = await showWhatsAppContact(context, _id, _customer);
    if (!mounted || outcome == null) return;
    switch (outcome) {
      case ContactInfoSearch(:final filter):
        return findInThread(filter);
      case ContactInfoJump(:final messageId):
        return scrollToMessage(messageId);
    }
  }

  Future<void> _media() async {
    final message = await context.push<String>(
      AppUiRoute.threadMedia,
      extra: ThreadMediaArgs(conversationId: threadId),
    );
    if (mounted && message != null) await scrollToMessage(message);
  }

  void _avatar() {
    unawaited(
      showAvatarCard(
        context,
        name: _customer,
        roleLabel: 'WhatsApp',
        heroTag: 'whatsapp-avatar:$_id',
        onMessage: () {},
        onCall: _call,
        onInfo: _contact,
      ),
    );
  }

  void _more(BuildContext anchor) {
    _replyFocus.unfocus();
    unawaited(
      ref
          .read(platformUiProvider)
          .overlays
          .anchoredMenu(
            anchor: anchor,
            actions: threadHeaderActions(
              context,
              ref,
              threadId: threadId,
              onProfile: _contact,
              onFind: findInThread,
              onMedia: _media,
              onRefresh: () => unawaited(_repository.sync(_id)),
              more: [
                if (_canSend)
                  PlatformMenuAction(
                    label: 'Envoyer un modèle',
                    onPressed: _pickTemplate,
                  ),
                if (_repository.allows('assign'))
                  PlatformMenuAction(
                    label: 'Attribuer la conversation',
                    onPressed: _assign,
                  ),
              ],
            ),
          ),
    );
  }

  // ────────────────────────────── Messages ──────────────────────────────

  Future<void> _startReply(ChatMessageData message) async {
    if (!await _ready() || !mounted) return;
    final reply = replyPreview(message, _customer);
    final excerpt = reply.text.trim().replaceAll(RegExp(r'\s+'), ' ');
    final row = _snapshot?.items
        .where((row) => row['id'] == message.id)
        .firstOrNull;
    setState(
      () => _replyTo = ChatReplyPreview(
        messageId: reply.messageId,
        author: _view().authorOf(message.id) ?? reply.author,
        isVoice: reply.isVoice,
        text: excerpt.isEmpty && row != null
            ? WhatsAppMessageView.summary(row)
            : excerpt.characters.length > 160
            ? '${excerpt.characters.take(160)}…'
            : excerpt,
      ),
    );
    _replyFocus.requestFocus();
  }

  Future<void> _changeMark({String? star, String? pin}) async {
    final marks = ref.read(threadMarksProvider(threadId).notifier);
    final ok = await (star == null ? marks.pin(pin) : marks.toggleStar(star));
    if (mounted && !ok) {
      _notify(LocalizationHelper.of(context).threadToolsSaveFailed);
    }
  }

  Future<void> _react(String message, String? emoji, String? current) async {
    if (!await _ready()) return;
    // The same reaction again removes it, as in WhatsApp.
    final value = emoji == null || emoji == current ? '' : emoji;
    unawaited(_repository.send(_id, reactTo: message, emoji: value));
  }

  void _toggleSelected(String id) {
    FocusScope.of(context).unfocus();
    setState(() {
      if (!_selected.remove(id)) _selected.add(id);
    });
  }

  /// The picked messages that are still there, from the oldest.
  List<WhatsAppRow> _picked(WhatsAppMessageView view) => _selected.isEmpty
      ? const []
      : [
          for (final row in view.rows.reversed)
            if (_selected.contains(row['id']) &&
                WhatsAppMessageView.canForward(row))
              row,
        ];

  Future<void> _forward(
    WhatsAppMessageView view,
    List<WhatsAppRow> rows,
  ) async {
    if (_forwarding) return;
    setState(() => _forwarding = true);
    final messages = <MessageEntity>[];
    try {
      for (final row in rows) {
        String? path;
        if (WhatsAppMessageView.isMedia(row)) {
          path = await _repository.obtain(_id, row);
          if (!mounted) return;
          if (path == null) {
            _notify('Fichier indisponible. Réessayez dans un instant.');
            return;
          }
        }
        messages.add(view.entity(row, path: path));
      }
    } finally {
      if (mounted) setState(() => _forwarding = false);
    }
    final outcome = await context.push<ForwardOutcome>(
      AppUiRoute.forwardMessages,
      extra: ForwardMessagesArgs(
        sourceConversationId: threadId,
        messages: messages,
        onForwarded: (id) {
          if (mounted) setState(() => _selected.remove(id));
        },
        fromDevice: true,
      ),
    );
    if (!mounted || outcome == null) return;
    final marks = ref.read(threadMarksProvider(threadId).notifier);
    for (final message in messages) {
      await marks.markForwarded(message.id);
    }
    if (!mounted) return;
    // The messages are already in the conversation of the recipient. Going back
    // returns to the customer.
    final target = outcome.single;
    if (target == null) {
      _notify(
        LocalizationHelper.of(
          context,
        ).chatForwardStarted(outcome.destinations.length),
        isError: false,
      );
      return;
    }
    unawaited(
      context.push(
        AppUiRoute.conversationDetailPath(target.conversationId),
        extra: {'contactName': target.name},
      ),
    );
  }

  Future<File> _file(
    WhatsAppRow row,
    ChatDocumentData document,
    ValueChanged<double> onProgress,
  ) async {
    final path = await _repository.obtain(_id, row, onProgress: onProgress);
    if (path == null) {
      throw const DocumentFileException(DocumentFailureKind.download);
    }
    // Opened and saved under the name its sender gave it.
    final local = File(path);
    if (local.uri.pathSegments.last == document.name) return local;
    final folder = Directory(
      '${(await getTemporaryDirectory()).path}/whatsapp/${row['id']}',
    );
    await folder.create(recursive: true);
    return local.copy(
      '${folder.path}/${DocumentFileService.safeFileName(document.name)}',
    );
  }

  Future<bool> _withDocument(
    WhatsAppRow row,
    ChatDocumentData document,
    ValueChanged<double> onProgress,
    Future<void> Function(DocumentFileService service, File file) use,
  ) async {
    final l = LocalizationHelper.of(context);
    try {
      final file = await _file(row, document, onProgress);
      await use(ref.read(documentFileServiceProvider), file);
      return true;
    } catch (error) {
      final kind = error is DocumentFileException
          ? error.kind
          : DocumentFailureKind.storage;
      _notify(switch (kind) {
        DocumentFailureKind.download => l.chatDocumentDownloadFailed,
        DocumentFailureKind.expired => l.chatDocumentExpired,
        DocumentFailureKind.noViewer => l.chatDocumentNoViewer,
        DocumentFailureKind.storage => l.chatDocumentStorageFailed,
        DocumentFailureKind.galleryDenied => l.chatGalleryDenied,
      });
      return false;
    }
  }

  void _openLocation(ChatLocation location, VoidCallback moreActions) {
    final l = LocalizationHelper.of(context);
    unawaited(
      showChatLocationDetailsSheet(
        context,
        location: location,
        strings: ChatLocationDetailsStrings(
          title: l.chatLocationSharedTitle,
          latitude: l.chatLocationLatitude,
          longitude: l.chatLocationLongitude,
          copy: l.chatLocationCopy,
          copied: l.chatLocationCopied,
          copyCoordinates: l.chatLocationCopyCoordinates,
          openInMaps: l.chatLocationOpenInMaps,
          openFailed: l.chatLocationOpenFailed,
          moreActions: l.chatLocationMoreActions,
        ),
        onMoreActions: moreActions,
      ),
    );
  }

  Widget _bubble(
    WhatsAppMessageView view,
    List<ChatMessageData> messages,
    int index,
    WhatsAppRow row,
    ThreadMarks marks, {
    required bool selecting,
  }) {
    final message = messages[index];
    if (WhatsAppMessageView.isDeleted(row)) {
      return KeyedSubtree(
        key: messageKeys.putIfAbsent(message.id, GlobalKey.new),
        child: DeletedMessage(
          outgoing: message.isOutgoing,
          sentAt: message.sentAt,
          deletedAt: whatsAppDate(row['deleted_at']),
        ),
      );
    }
    final group = chatGroupPosition(messages, index);
    final starred = marks.stars.contains(message.id);
    final local = row['local'];
    final pinned = marks.pinned == message.id;
    final current = view.reactionFromTeam(message.id);
    late final VoidCallback actions;

    ChatBubble render({bool preview = false}) => ChatBubble(
      message: message,
      isPreview: preview,
      contactName: _customer,
      avatarTappable: false,
      starred: starred,
      forwarded: marks.forwarded.contains(message.id),
      isFirstOfGroup: group.isFirst,
      isLastOfGroup: group.isLast,
      showAuthorAlways: true,
      onTapQuote: preview ? null : scrollToMessage,
      onOpenLocation: preview
          ? null
          : (location) => _openLocation(location, actions),
      onContact: preview
          ? null
          : (contact, action) => unawaited(
              runChatContactAction(
                context,
                ref,
                contact,
                action,
                currentThread: _id,
              ),
            ),
      onOpenGallery: preview
          ? null
          : (photos) => openThreadGallery(context, photos),
      onOpenSticker: preview || local != null
          ? null
          : () => _openSticker(message.id, message.attachments.first),
      onRetryImages: () => _repository.obtain(_id, row),
      resolveVoiceSource: (source) => _repository.obtain(_id, row),
      onOpenDocument: (document, progress) => _withDocument(
        row,
        document,
        progress,
        (service, file) => service.open(file, mimeType: document.mimeType),
      ),
      onSaveDocument: (document, progress) =>
          _withDocument(row, document, progress, (service, file) async {
            await service.keep(
              file,
              name: document.name,
              mimeType:
                  document.mimeType ?? (document.isVideo ? 'video/mp4' : null),
            );
          }),
      uploadProgress: _repository.progress(message.id),
    );

    actions = () => unawaited(
      showContextActions(
        context: context,
        preview: render(preview: true),
        alignEnd: message.isOutgoing,
        selectedReaction: current,
        onReact: local == null
            ? (emoji) => _react(message.id, emoji, current)
            : null,
        actions: [
          if (local == 'failed') ...[
            PlatformMenuAction(
              label: LocalizationHelper.of(context).retry,
              icon: Iconsax.refresh,
              onPressed: () => _repository.retrySend(_id, message.id),
            ),
            PlatformMenuAction(
              label: LocalizationHelper.of(context).threadToolsDelete,
              icon: Iconsax.trash,
              isDestructive: true,
              onPressed: () => _repository.discard(_id, message.id),
            ),
          ] else
            ...threadMessageActions(
              context,
              message,
              star: starred,
              pinned: pinned,
              onForward: WhatsAppMessageView.canForward(row)
                  ? () => _forward(view, [row])
                  : null,
              onSelect: () => _toggleSelected(message.id),
              onReply: () => _startReply(message),
              onStar: () => _changeMark(star: message.id),
              onPin: () => _changeMark(pin: pinned ? null : message.id),
              onInfo: () => _showInfo(row, message),
            ),
        ],
      ),
    );

    final keyed = KeyedSubtree(
      key: messageKeys.putIfAbsent(message.id, GlobalKey.new),
      child: HighlightedMessage(
        active: highlighted == message.id,
        // A file that just arrived is read again from the device.
        child: KeyedSubtree(
          key: ValueKey(_repository.file(message.id)),
          child: render(),
        ),
      ),
    );
    if (selecting) {
      return WhatsAppMessageView.canForward(row)
          ? SelectableMessage(
              selected: _selected.contains(message.id),
              onToggle: () => _toggleSelected(message.id),
              child: keyed,
            )
          : IgnorePointer(child: keyed);
    }
    if (local == null) {
      return messageGestures(
        onReply: () => _startReply(message),
        onLongPress: actions,
        onDoubleTap: () => _react(message.id, '❤️', current),
        child: keyed,
      );
    }
    if (local != 'failed') return keyed;
    return GestureDetector(
      onTap: () => _repository.retrySend(_id, message.id),
      onLongPress: actions,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          keyed,
          Padding(
            padding: const EdgeInsets.fromLTRB(48, 0, 16, 4),
            child: Text(
              row['error']?.toString() ??
                  'Envoi interrompu. Touchez pour réessayer.',
              textAlign: TextAlign.end,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: Theme.of(context).colorScheme.error,
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showInfo(WhatsAppRow row, ChatMessageData message) {
    final readAt = whatsAppDate(row['read_at']);
    showMessageInfo(
      context,
      message,
      outgoing: message.isOutgoing,
      sentAt: whatsAppDate(row['sent_at']) ?? message.sentAt,
      deliveredAt: whatsAppDate(row['delivered_at']) ?? readAt,
      readAt: readAt,
    );
  }

  /// Follows what arrives. The unread messages may not be on the device yet:
  /// their place is looked for once they are.
  void _track() {
    final last = _repository.conversation(_id)?['last_at'];
    final catchingUp =
        _unread > 0 &&
        !_repository.offline &&
        last != null &&
        _snapshot?.syncedAt != last;
    if (!catchingUp || initialPositionSet) trackMessages(_unread);
  }

  WhatsAppMessageView _view() => WhatsAppMessageView(
    repository: _repository,
    thread: _id,
    customer: _customer,
    me: ref.read(currentUserProvider)?.displayName,
  );

  Widget _messages(WhatsAppMessageView view, {required bool selecting}) {
    final marks = ref.watch(threadMarksProvider(threadId));
    final rows = view.rows.reversed.toList(growable: false);
    final messages = rows.map(view.message).toList(growable: false);
    final now = DateTime.now();
    final list = PlatformReversedRefresh(
      onRefresh: () => _repository.sync(_id),
      child: StickyDateList(
        now: now,
        controller: threadScroll,
        padding: const EdgeInsets.symmetric(vertical: DesignTokens.spaceM),
        messages: withCallTraces(
          [
            for (final (index, message) in messages.indexed)
              DatedMessage(
                sentAt: message.sentAt ?? now,
                child: Builder(
                  builder: (_) => withUnreadMarker(
                    message.id,
                    _bubble(
                      view,
                      messages,
                      index,
                      rows[index],
                      marks,
                      selecting: selecting,
                    ),
                  ),
                ),
              ),
          ],
          (_info['calls'] as List? ?? const []).cast<WhatsAppRow>().map(
            CallTrace.whatsapp,
          ),
          complete: _snapshot?.next == null,
          build: (call) => CallTraceBubble(
            call: call,
            onCall: _repository.allows('send') ? _call : null,
          ),
        ),
      ),
    );
    return VoiceThreadPlaylist(
      key: ValueKey(threadId),
      conversationId: threadId,
      messages: messages,
      resolveSource: (id, source) async {
        final row = rows.where((row) => row['id'] == id).firstOrNull;
        return row == null ? null : _repository.obtain(_id, row);
      },
      child: NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          onThreadScroll(notification);
          return false;
        },
        child: list,
      ),
    );
  }

  /// The search results and the pinned message, above the thread.
  List<Widget> _bars(WhatsAppMessageView view) {
    final pinned = ref.watch(threadMarksProvider(threadId)).pinned;
    final row = view.rows.where((row) => row['id'] == pinned).firstOrNull;
    return [
      if (searchHits case final hits?) hitBar(hits),
      if (pinned != null &&
          (row == null || !WhatsAppMessageView.isDeleted(row)))
        PinnedMessageBar(
          text: row == null
              ? LocalizationHelper.of(context).threadToolsPinned
              : WhatsAppMessageView.summary(row),
          onOpen: () => scrollToMessage(pinned),
          onUnpin: () => _changeMark(pin: null),
        ),
    ];
  }

  Widget _controls() {
    final holder = _holder;
    final status = WhatsAppHolderBar(
      holder: holder,
      canTakeOver: holder.canTakeOver && _repository.allows('takeover'),
      canResume: holder.canResume && _repository.allows('resume'),
      onTakeOver: _acting ? null : _takeOver,
      onResume: _acting ? null : () => _act('resume'),
    );
    if (!_mine) return status;
    final media = _canMedia;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        status,
        if (_canSend && !_window)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Column(
              children: [
                Text(
                  'Fenêtre de réponse fermée : le client n’a pas écrit depuis 24 h. Un modèle approuvé permet de le recontacter.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: DesignTokens.getTextColorWithOpacity(context, .55),
                  ),
                ),
                const SizedBox(height: 8),
                FilledButton.tonalIcon(
                  onPressed: _pickTemplate,
                  icon: const Icon(Icons.dashboard_customize_outlined),
                  label: const Text('Envoyer un modèle'),
                ),
              ],
            ),
          ),
        if (_recording && media)
          VoiceRecorderBar(
            gesture: _voiceGesture,
            onCancel: () => setState(() => _recording = false),
            onSend: (_, path) {
              setState(() => _recording = false);
              unawaited(_sendFiles([path], 'voice', filename: 'voice.m4a'));
            },
          )
        else if (_canSend)
          MessageComposer(
            key: ValueKey('whatsapp-$_id'),
            voiceGesture: media ? _voiceGesture : null,
            onRecordVoice: media
                ? () => setState(() => _recording = true)
                : null,
            onSendPhotos: media
                ? (paths, caption) =>
                      _sendFiles(paths, 'image', caption: caption)
                : null,
            onPickDocument: media
                ? (file) =>
                      _sendFiles([file.path], 'document', filename: file.name)
                : null,
            onPickVideo: media
                ? (file) =>
                      _sendFiles([file.path], 'video', filename: file.name)
                : null,
            onShareLocation:
                media && ref.read(currentLocationServiceProvider).isAvailable
                ? _sendLocation
                : null,
            onPickTemplate: _pickTemplate,
            stickers: media
                ? WhatsAppStickerPanel(
                    stickers: _repository.stickers,
                    onPick: _sendSticker,
                  )
                : null,
            focusNode: _replyFocus,
            replyTo: _replyTo,
            onCancelReply: () => setState(() => _replyTo = null),
            placeholder: 'Écrire un message…',
            maxLength: 4096,
            showUnavailableAttachments: true,
            attachmentNotice: _window
                ? null
                : 'Ce client n’a pas écrit depuis 24 h. WhatsApp n’accepte alors qu’un modèle approuvé. Les photos, documents et autres fichiers reviennent dès qu’il répond.',
            attachmentsEnabled:
                _info['attachments'] == true &&
                _repository.allows('send', attachment: true),
            initialText: ref.watch(messageDraftProvider(threadId)),
            onDraftChanged: (value) =>
                ref.read(messageDraftProvider(threadId).notifier).set(value),
            onTyping: (typing) {
              if (typing) _repository.seen(_id, typing: true);
            },
            onSend: _window ? _sendText : null,
            onSendContacts: _window ? _sendContacts : null,
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final snapshot = _snapshot;
    final closed = _repository.isClosed(_id);
    final last = _repository.lastWroteAt(_id);
    final active =
        !closed &&
        last != null &&
        DateTime.now().difference(last) < const Duration(minutes: 2);
    final name = closed ? 'WhatsApp' : _customer;
    final canAct =
        _writable && ['send', 'resume', 'takeover'].any(_repository.allows);
    final view = _view();
    if (!closed) _track();
    final picked = closed ? const <WhatsAppRow>[] : _picked(view);
    final selecting = picked.isNotEmpty;
    final scaffold = Scaffold(
      body: Column(
        children: [
          if (selecting)
            SelectionHeader(
              count: picked.length,
              onCancel: () => setState(_selected.clear),
            )
          else
            ConversationHeader(
              conversation: ConversationListItemData(
                id: threadId,
                name: name,
                preview: '',
                timeLabel: '',
              ),
              isApple: ref.watch(platformUiProvider).platform.isApple,
              onBack: () => Navigator.of(context).maybePop(),
              onProfile: closed ? null : _contact,
              onMore: closed ? null : _more,
              callAction: closed || !_repository.allows('send')
                  ? null
                  : IconButton(
                      tooltip: 'Appeler',
                      onPressed: _call,
                      icon: Icon(
                        Iconsax.call,
                        size: DesignTokens.iconM,
                        color: DesignTokens.getTextColorWithOpacity(
                          context,
                          0.7,
                        ),
                      ),
                    ),
              avatar: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: closed ? null : _avatar,
                child: InboxAvatar(
                  name: name,
                  size: 38,
                  badgeSize: 14,
                  ringColor: Theme.of(context).colorScheme.surface,
                  whatsapp: true,
                ),
              ),
              // WhatsApp does not tell who is online. Someone who wrote less
              // than two minutes ago is there, and that is all that is said.
              peerOnline: active,
              onlineLabel: 'Actif à l’instant',
              subtitle: active || closed || snapshot == null
                  ? null
                  : canAct || _holder.isTaken
                  ? _holder.label
                  : 'WhatsApp · Lecture seule',
            ),
          if (!closed && !selecting) ..._bars(view),
          Expanded(
            child: SafeArea(
              top: false,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 800),
                  child: Column(
                    children: [
                      Expanded(
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            const ChatPattern(),
                            if (closed)
                              const Center(child: Text('Accès indisponible'))
                            else if (snapshot != null)
                              _messages(view, selecting: selecting)
                            else if (_repository.offline)
                              Center(
                                child: TextButton.icon(
                                  onPressed: () {
                                    _repository.retry();
                                    unawaited(_repository.sync(_id));
                                  },
                                  icon: const Icon(Icons.refresh),
                                  label: const Text('Connexion interrompue'),
                                ),
                              )
                            else
                              const Center(child: Text('Chargement…')),
                            if (!closed && snapshot != null)
                              ...navigationControls(
                                LocalizationHelper.of(context),
                              ),
                          ],
                        ),
                      ),
                      if (selecting)
                        SelectionForwardBar(
                          count: picked.length,
                          busy: _forwarding,
                          onForward: () => _forward(view, picked),
                        ),
                      // Kept while picking: what was typed is not lost.
                      if (!closed && snapshot != null)
                        Visibility(
                          visible: !selecting,
                          maintainState: true,
                          child: _controls(),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
    return PopScope(
      canPop: !selecting,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && selecting) setState(_selected.clear);
      },
      child: scaffold,
    );
  }
}
