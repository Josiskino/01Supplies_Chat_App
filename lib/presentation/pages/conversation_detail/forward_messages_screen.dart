import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';

import '../../../config/theme/design_tokens.dart';
import '../../../core/platform/platform_ui.dart';
import '../../../core/platform/platform_ui_provider.dart';
import '../../../core/providers/directory/directory_provider.dart';
import '../../../core/providers/media/media_provider.dart';
import '../../../core/providers/messaging/message_provider.dart';
import '../../../core/providers/messaging/support_provider.dart';
import '../../../core/providers/messaging/thread_marks_provider.dart';
import '../../../core/services/document_file_service.dart';
import '../../../core/utils/document_attachment_policy.dart';
import '../../../core/utils/video_attachment_policy.dart';
import '../../../core/utils/localization_helper.dart';
import '../../../domain/entity/directory/contact_directory.dart';
import '../../../domain/entity/directory/directory_contact_entity.dart';
import '../../../domain/entity/messaging/conversation_list_entry.dart';
import '../../../domain/entity/messaging/message_attachment_entity.dart';
import '../../../domain/entity/messaging/message_entity.dart';
import '../../../domain/repository/media/media_repository.dart';
import '../../../domain/repository/messaging/support_repository.dart';
import '../../desktop/widgets/presence_avatar.dart';
import '../../widgets/inbox/conversation_title.dart';
import '../../widgets/search/custom_search_bar.dart';
import '../../widgets/section_app_bar_title.dart';

class ForwardMessagesArgs {
  const ForwardMessagesArgs({
    required this.sourceConversationId,
    required this.messages,
    required this.onForwarded,
  });

  final String sourceConversationId;
  final List<MessageEntity> messages;
  final ValueChanged<String> onForwarded;
}

/// Where a completed forward went, returned when the screen closes.
class ForwardOutcome {
  const ForwardOutcome(this.destinations);

  /// Destination conversation id and display name, in selection order.
  final List<({String conversationId, String name})> destinations;

  /// The conversation to open next: the only destination, if there is one.
  ///
  /// A forward to several people stays on the source thread, since no
  /// destination is more relevant than the others.
  ({String conversationId, String name})? get single =>
      destinations.length == 1 ? destinations.single : null;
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

class ForwardMessagesScreen extends ConsumerStatefulWidget {
  const ForwardMessagesScreen({super.key, required this.args});

  static const forwardIcon = CupertinoIcons.arrowshape_turn_up_right_fill;

  final ForwardMessagesArgs args;

  @override
  ConsumerState<ForwardMessagesScreen> createState() =>
      _ForwardMessagesScreenState();
}

class _Recipient {
  const _Recipient.conversation(this.entry, this.contact);
  const _Recipient.contact(DirectoryContactEntity this.contact) : entry = null;

  final ConversationListEntry? entry;
  final DirectoryContactEntity? contact;

  // Keep direct contacts selected when opening their conversation moves
  // them from the directory into the inbox. Order threads stay distinct.
  String get key {
    final thread = entry;
    if (thread == null) return 'user:${contact!.userId}';
    if (!thread.isSupport &&
        thread.ticketId == null &&
        thread.peerId?.isNotEmpty == true) {
      return 'user:${thread.peerId}';
    }
    return 'chat:${thread.conversationId}';
  }

  String get name => contact?.name ?? entry!.title;
  String? get avatarUrl => contact?.avatarUrl ?? entry?.avatarUrl;
}

class _ForwardMessagesScreenState extends ConsumerState<ForwardMessagesScreen> {
  String _query = '';
  final _selected = <String, _Recipient>{};
  final _openedDirectIds = <String, String>{};
  final _failed = <String>{};
  final _reported = <String>{};
  final _commented = <String>{};
  final _comment = TextEditingController();
  final _videoKeys = <(String, String, int), String>{};
  bool _showComment = false;

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  // Use the resolved conversation for both delivery and private media.
  // A retry can then resume even after the inbox refreshes.
  final _sent = <(String, String)>{};
  final _uploads = <(String, String), List<String>>{};
  bool _sending = false;

  bool get _canChangeTargets => !_sending && _sent.isEmpty;

  void _toggle(_Recipient recipient) {
    if (!_canChangeTargets) return;
    FocusScope.of(context).unfocus();
    setState(() {
      if (_selected.remove(recipient.key) == null) {
        _selected[recipient.key] = recipient;
      }
      _failed.clear();
    });
  }

  String? _destinationId(_Recipient recipient) =>
      recipient.entry?.conversationId ?? _openedDirectIds[recipient.key];

  bool _delivered(_Recipient recipient, String messageId) =>
      _sent.contains((_destinationId(recipient), messageId));

  bool _complete(_Recipient recipient) =>
      (_comment.text.trim().isEmpty ||
          _commented.contains(_destinationId(recipient))) &&
      widget.args.messages.every(
        (message) => _delivered(recipient, message.id),
      );

  bool _active(String owner) =>
      mounted && ref.read(currentUserIdProvider) == owner;

  bool _canSendTo(ConversationListEntry entry, String? owner) =>
      entry.conversationId.isNotEmpty &&
      entry.conversationId != widget.args.sourceConversationId &&
      (owner == null || entry.peerId != owner) &&
      (entry.ticketId != null
          ? owner != null && entry.assigneeId == owner
          : !entry.isSupport);

  List<_Recipient> _recipients(
    List<ConversationListEntry> inbox,
    List<DirectoryContactEntity> contacts,
    String? owner,
  ) {
    final matching = ContactDirectory.filter(contacts, query: _query);
    final byUser = {
      for (final contact in matching)
        if (contact.userId != null) contact.userId!: contact,
    };
    final byThread = {
      for (final contact in matching)
        if (contact.conversationId != null) contact.conversationId!: contact,
    };
    final peers = inbox.map((entry) => entry.peerId).toSet();
    final query = ContactDirectory.normalize(_query);
    final results = <_Recipient>[];
    for (final entry in inbox) {
      if (!_canSendTo(entry, owner)) continue;
      final contact = byUser[entry.peerId] ?? byThread[entry.conversationId];
      if (contact == null &&
          !ContactDirectory.normalize(entry.title).contains(query) &&
          !(entry.orderNumber?.toLowerCase().contains(query) ?? false)) {
        continue;
      }
      results.add(_Recipient.conversation(entry, contact));
    }
    for (final contact in matching) {
      final id = contact.userId;
      // Existing conversations always go through the ticket checks above.
      if (id == null ||
          id.isEmpty ||
          id == owner ||
          contact.conversationId != null ||
          peers.contains(id)) {
        continue;
      }
      results.add(_Recipient.contact(contact));
    }
    return results;
  }

  void _checkConversation(String destination, String owner) {
    final queue = ref.read(supportQueueProvider).value;
    final entry = queue
        ?.where((row) => row.conversationId == destination)
        .firstOrNull;
    // A newly created direct conversation may not have reached the inbox yet.
    if (entry == null && _openedDirectIds.containsValue(destination)) return;
    if (entry == null || !_canSendTo(entry, owner)) {
      throw StateError('The destination is no longer available');
    }
  }

  Future<String> _destination(_Recipient recipient, String owner) async {
    final entry = recipient.entry;
    if (entry != null) {
      _checkConversation(entry.conversationId, owner);
      return entry.conversationId;
    }
    final userId = recipient.contact!.userId!;
    if (userId == owner || userId.isEmpty) throw StateError('Invalid contact');
    if (_openedDirectIds[recipient.key] case final id?) return id;
    final contacts = ref.read(contactDirectoryProvider).contacts;
    if (!contacts.any((contact) => contact.userId == userId)) {
      throw StateError('The contact is no longer available');
    }

    final result = await ref
        .read(openDirectConversationUseCaseProvider)
        .call(OpenDirectParams(userId));
    final direct = result.getRight().toNullable();
    if (direct == null ||
        direct.id.isEmpty ||
        direct.isSupport ||
        direct.id == widget.args.sourceConversationId) {
      throw StateError('Could not open a direct conversation');
    }
    return _openedDirectIds[recipient.key] = direct.id;
  }

  Future<void> _forward(String owner) async {
    if (_sending || _selected.isEmpty || !_active(owner)) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _sending = true;
      _failed.clear();
    });

    try {
      for (final recipient in _selected.values) {
        if (!_active(owner)) return;
        if (_complete(recipient)) continue;
        try {
          for (final message in widget.args.messages) {
            if (!_delivered(recipient, message.id)) {
              _checkSourceMessage(message);
            }
          }
          final destination = await _destination(recipient, owner);
          if (!_active(owner)) return;
          await _sendMessages(destination, owner);
        } catch (_) {
          // A failed recipient must not block the rest of the selection.
          _failed.add(recipient.key);
        }
      }

      if (!mounted || !_active(owner)) return;
      // Only clear the source selection for a message delivered to everyone.
      for (final message in widget.args.messages) {
        if (_selected.values.every(
              (target) => _delivered(target, message.id),
            ) &&
            _reported.add(message.id)) {
          widget.args.onForwarded(message.id);
        }
      }
      setState(() => _sending = false);
      if (_failed.isEmpty) {
        context.pop(
          ForwardOutcome([
            for (final recipient in _selected.values)
              if (_destinationId(recipient) case final id?)
                (conversationId: id, name: recipient.name),
          ]),
        );
      }
    } finally {
      if (mounted && _sending) setState(() => _sending = false);
    }
  }

  Future<void> _sendMessages(String destination, String owner) async {
    final provider = threadProvider(destination);
    final subscription = ref.listenManual(provider, (_, _) {});
    try {
      final target = ref.read(provider.notifier);
      if (await ref.read(provider.future) is! ThreadMessages) {
        throw StateError('The destination conversation cannot be opened.');
      }
      if (!_active(owner)) return;
      final source = ref.read(
        threadProvider(widget.args.sourceConversationId).notifier,
      );
      for (final message in widget.args.messages) {
        if (!_active(owner)) return;
        final delivery = (destination, message.id);
        if (_sent.contains(delivery)) continue;
        _checkSourceMessage(message);
        final uploads = _uploads.putIfAbsent(delivery, () => []);
        final attachments = message.forwardAttachments;
        // Message media is scoped to the uploader. Download through the source
        // conversation and create private media for this send.
        for (final (index, file) in attachments.indexed.skip(uploads.length)) {
          final mediaId = file.mediaId;
          final local = await ref
              .read(documentFileServiceProvider)
              .obtain(
                source: file.url,
                fileName: _uploadName(file),
                mediaId: mediaId,
                expectedSize: file.size,
                playbackScope: source.playbackScope,
                renewUrl: mediaId == null
                    ? null
                    : () => source.refreshAttachmentUrl(mediaId),
              );
          if (!_active(owner)) return;
          _checkSourceMessage(message);
          _checkConversation(destination, owner);
          final String? uploadedId;
          if (file.kind == AttachmentKind.video) {
            // The media service only accepts videos via its asynchronous
            // private upload route. A retry reuses the same job key.
            uploadedId = await ref
                .read(privateVideoUploadProvider)
                .upload(
                  local.path,
                  idempotencyKey: _videoKeys.putIfAbsent((
                    destination,
                    message.id,
                    index,
                  ), () => const Uuid().v4()),
                  isActive: () => _active(owner),
                  onProgress: (_, _) {},
                );
          } else {
            final upload = await ref
                .read(uploadMediaUseCaseProvider)
                .call(UploadMediaParams(local.path));
            uploadedId = upload.getRight().toNullable()?.id;
          }
          if (!_active(owner)) return;
          _checkSourceMessage(message);
          if (uploadedId == null || uploadedId.isEmpty) {
            throw StateError('Could not upload a forwarded attachment.');
          }
          uploads.add(uploadedId);
        }

        // Media preparation may take long enough for a realtime deletion.
        _checkSourceMessage(message);
        _checkConversation(destination, owner);
        // Locations are recognized from the original content on the recipient.
        if (!await target.send(
          message.content,
          type: message.type,
          attachmentMediaIds: List.unmodifiable(uploads),
        )) {
          throw StateError('Could not forward the message.');
        }
        if (!_active(owner)) return;
        final confirmedId = target.lastConfirmedMessageId;
        _sent.add(delivery);
        _uploads.remove(delivery);
        if (confirmedId != null && confirmedId.isNotEmpty) {
          await ref
              .read(threadMarksProvider(destination).notifier)
              .markForwarded(confirmedId);
        }
      }

      // A comment is its own message. Never overwrite the original content
      // (especially encoded locations) or repeat successful sends on retry.
      final comment = _comment.text.trim();
      if (comment.isNotEmpty &&
          !_commented.contains(destination) &&
          _active(owner)) {
        _checkConversation(destination, owner);
        if (!await target.send(comment)) {
          throw StateError('Could not send the comment.');
        }
        _commented.add(destination);
      }
    } finally {
      subscription.close();
    }
  }

  void _checkSourceMessage(MessageEntity selected) {
    final sourceId = widget.args.sourceConversationId;
    final thread = ref.read(threadProvider(sourceId)).value;
    final latest = thread is ThreadMessages
        ? thread.messages
              .where((message) => message.id == selected.id)
              .firstOrNull
        : null;
    // A source edit may redact a private detail while an upload is in
    // progress. A matching ID alone is insufficient in that case.
    if (latest == null ||
        selected.conversationId != sourceId ||
        latest.conversationId != sourceId ||
        !latest.canForward ||
        !selected.canForward ||
        latest.type != selected.type ||
        latest.content != selected.content) {
      throw StateError('A selected message is no longer available.');
    }
    final current = latest.forwardAttachments;
    final previous = selected.forwardAttachments;
    if (current.length != previous.length ||
        previous.indexed.any((item) {
          final (index, file) = item;
          final now = current[index];
          return file.mediaId != null && file.mediaId!.isNotEmpty
              ? file.mediaId != now.mediaId
              : file.url != now.url;
        })) {
      throw StateError('The selected attachments have changed.');
    }
  }

  String _uploadName(MessageAttachmentEntity file) {
    final name = file.displayName;
    if (MessageAttachmentEntity(url: '', name: name).extension.isNotEmpty) {
      return name;
    }
    return '$name.${_forwardExtension(file)!}';
  }

  Widget _selectedRecipients(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final maxWidth = MediaQuery.sizeOf(context).width * 0.55;
    // Keep the newest choice in view. After a partial failure, bring the
    // people who still need delivery to that same edge.
    final recipients = _failed.isEmpty
        ? _selected.values
        : [
            ..._selected.values.where(
              (target) => !_failed.contains(target.key),
            ),
            ..._selected.values.where((target) => _failed.contains(target.key)),
          ];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      reverse: true,
      padding: const EdgeInsets.symmetric(horizontal: DesignTokens.spaceL),
      child: Row(
        spacing: DesignTokens.spaceS,
        children: [
          for (final target in recipients)
            InputChip(
              key: ValueKey('selected:${target.key}'),
              label: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: maxWidth),
                child: Text(
                  target.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              labelStyle: theme.textTheme.labelLarge,
              backgroundColor: colors.primary.withValues(
                alpha: theme.brightness == Brightness.dark ? 0.16 : 0.09,
              ),
              shape: const StadiumBorder(),
              side: BorderSide.none,
              avatar: _failed.contains(target.key)
                  ? Icon(Icons.error_outline, size: 18, color: colors.error)
                  : _complete(target)
                  ? Icon(Icons.done, size: 18, color: colors.primary)
                  : null,
              deleteIcon: const Icon(Icons.close_rounded, size: 16),
              deleteIconColor: DesignTokens.getTextColorWithOpacity(
                context,
                0.65,
              ),
              onDeleted: _canChangeTargets ? () => _toggle(target) : null,
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationHelper.of(context);
    final owner = ref.watch(currentUserIdProvider);
    final queue = ref.watch(supportQueueProvider);
    final directory = ref.watch(contactDirectoryProvider);
    final targets = _recipients(
      queue.value ?? const [],
      directory.contacts,
      owner,
    );
    final count = _selected.length;
    final action = !_sending && _failed.isNotEmpty
        ? l10n.retry
        : count > 1
        ? l10n.chatForwardToMany(count)
        : l10n.chatForward;
    final theme = Theme.of(context);
    final loading = directory.isLoading || (queue.isLoading && !queue.hasValue);
    final unavailable =
        directory.unavailable.isNotEmpty || (queue.hasError && !queue.hasValue);
    final shell = ref.watch(platformUiProvider).shell;

    return PopScope(
      canPop: !_sending,
      child: shell.buildPage(
        title: l10n.chatForwardTitle,
        titleWidget: SectionAppBarTitle(title: l10n.chatForwardTitle),
        leadingAction: PlatformAction(
          label: l10n.cancel,
          icon: Icons.close,
          sfSymbol: 'xmark',
          onPressed: () {
            if (!_sending) context.pop();
          },
        ),
        body: SafeArea(
          top: false,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.only(
                  top: DesignTokens.spaceM,
                  bottom: DesignTokens.spaceS,
                ),
                child: IgnorePointer(
                  ignoring: _sending,
                  child: CustomSearchBar(
                    hintText: l10n.chatForwardSearch,
                    onChanged: (value) => setState(() => _query = value.trim()),
                    onSubmitted: (_) => FocusScope.of(context).unfocus(),
                  ),
                ),
              ),
              if (_sending || (loading && targets.isNotEmpty))
                const LinearProgressIndicator(minHeight: 2),
              Expanded(
                child: targets.isEmpty
                    ? Center(
                        child: loading
                            ? const CircularProgressIndicator()
                            : unavailable
                            ? TextButton(
                                onPressed: () {
                                  ref
                                      .read(supportQueueProvider.notifier)
                                      .refresh();
                                  ref
                                      .read(directorySourcesProvider.notifier)
                                      .refresh();
                                },
                                child: Text(l10n.retry),
                              )
                            : Text(l10n.chatForwardEmpty),
                      )
                    : _RecipientList(
                        targets: targets,
                        selectedKeys: _selected.keys.toSet(),
                        canChangeTarget: _canChangeTargets,
                        onSelect: _toggle,
                      ),
              ),
              if (count > 0) ...[
                Row(
                  children: [
                    Expanded(child: _selectedRecipients(context)),
                    if (!_showComment && _canChangeTargets)
                      IconButton(
                        onPressed: () => setState(() => _showComment = true),
                        tooltip: l10n.composeToolsAddComment,
                        icon: const Icon(Icons.add_comment_outlined),
                      ),
                  ],
                ),
                if (_showComment)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: DesignTokens.spaceL,
                    ),
                    child: TextField(
                      controller: _comment,
                      enabled: _canChangeTargets,
                      autofocus: true,
                      minLines: 1,
                      maxLines: 2,
                      onTapOutside: (_) => FocusScope.of(context).unfocus(),
                      decoration: InputDecoration(
                        isDense: true,
                        hintText: l10n.composeToolsComment,
                        hintStyle: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                        suffixIcon: _canChangeTargets
                            ? IconButton(
                                tooltip: l10n.cancel,
                                onPressed: () => setState(() {
                                  _comment.clear();
                                  _showComment = false;
                                }),
                                icon: const Icon(Icons.close, size: 18),
                              )
                            : null,
                      ),
                    ),
                  ),
              ],
              if (_failed.isNotEmpty && !_sending)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Text(
                    count > 1
                        ? l10n.chatForwardPartial(_failed.length)
                        : l10n.chatForwardFailed,
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _sending || owner == null || count == 0
                        ? null
                        : () => _forward(owner),
                    icon: const Icon(ForwardMessagesScreen.forwardIcon),
                    label: Text(action),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RecipientList extends StatelessWidget {
  const _RecipientList({
    required this.targets,
    required this.selectedKeys,
    required this.canChangeTarget,
    required this.onSelect,
  });

  final List<_Recipient> targets;
  final Set<String> selectedKeys;
  final bool canChangeTarget;
  final ValueChanged<_Recipient> onSelect;

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationHelper.of(context);
    final theme = Theme.of(context);
    return ListView.builder(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      itemCount: targets.length,
      itemBuilder: (context, index) {
        final target = targets[index];
        final isSelected = selectedKeys.contains(target.key);
        final phone = target.contact?.phones.firstOrNull;
        final startsContacts =
            target.entry == null &&
            (index == 0 || targets[index - 1].entry != null);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (index == 0 || startsContacts)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Text(
                  startsContacts ? l10n.contactsTitle : l10n.conversationsTitle,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ListTile(
              key: ValueKey(target.key),
              enabled: canChangeTarget,
              selected: isSelected,
              leading: PresenceAvatar(
                name: target.name,
                avatarUrl: target.avatarUrl,
                size: DesignTokens.avatarL,
              ),
              title: ConversationTitle(
                name: target.name,
                nameStyle: theme.textTheme.bodyLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              subtitle: phone == null
                  ? null
                  : Text(
                      phone,
                      style: theme.textTheme.bodySmall,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
              trailing: Checkbox(
                value: isSelected,
                side: BorderSide(
                  width: 1.5,
                  color: DesignTokens.getTextColorWithOpacity(context, 0.40),
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(5),
                ),
                onChanged: canChangeTarget ? (_) => onSelect(target) : null,
              ),
              onTap: canChangeTarget ? () => onSelect(target) : null,
            ),
          ],
        );
      },
    );
  }
}
