import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../config/theme/design_tokens.dart';
import '../../../core/platform/platform_ui.dart';
import '../../../core/platform/platform_ui_provider.dart';
import '../../../core/providers/directory/directory_provider.dart';
import '../../../core/providers/messaging/message_forwarder.dart';
import '../../../core/providers/messaging/message_provider.dart'
    show currentUserIdProvider;
import '../../../core/providers/messaging/support_provider.dart';
import '../../../core/utils/localization_helper.dart';
import '../../../domain/entity/directory/contact_directory.dart';
import '../../../domain/entity/directory/directory_contact_entity.dart';
import '../../../domain/entity/messaging/conversation_list_entry.dart';
import '../../../domain/entity/messaging/message_entity.dart';
import '../../../domain/repository/messaging/support_repository.dart';
import '../../desktop/widgets/presence_avatar.dart';
import '../../widgets/inbox/conversation_title.dart';
import '../../widgets/search/custom_search_bar.dart';
import '../../widgets/section_app_bar_title.dart';

export '../../../core/messaging/forwardable_message.dart';

class ForwardMessagesArgs {
  const ForwardMessagesArgs({
    required this.sourceConversationId,
    required this.messages,
    required this.onForwarded,
    this.fromDevice = false,
  });

  final String sourceConversationId;
  final List<MessageEntity> messages;
  final ValueChanged<String> onForwarded;

  /// The messages come from another inbox (WhatsApp): their files are already
  /// on the device and no 01 Chat thread holds them.
  final bool fromDevice;
}

/// Where the messages went, returned when the screen closes. They may still be
/// leaving: each conversation shows its own.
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
  final _comment = TextEditingController();
  bool _showComment = false;

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  /// Recipients whose messages are already in their conversation.
  final _handed = <String>{};
  bool _sending = false;

  bool get _canChangeTargets => !_sending && _handed.isEmpty;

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

  bool _active(String owner) =>
      mounted && ref.read(currentUserIdProvider) == owner;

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
      if (!MessageForwarder.canSendTo(
        entry,
        owner: owner,
        source: widget.args.sourceConversationId,
      )) {
        continue;
      }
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

  Future<String> _destination(_Recipient recipient, String owner) async {
    final entry = recipient.entry;
    if (entry != null) return entry.conversationId;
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

  /// Puts the messages in the conversation of each recipient, where they show
  /// at once and leave one after another, then closes. Only a contact without
  /// a conversation yet takes a moment: it is created first.
  Future<void> _forward(String owner) async {
    if (_sending || _selected.isEmpty || !_active(owner)) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _sending = true;
      _failed.clear();
    });
    final forwarder = ref.read(messageForwarderProvider);
    try {
      await Future.wait([
        for (final recipient in _selected.values)
          if (!_handed.contains(recipient.key))
            () async {
              try {
                final destination = await _destination(recipient, owner);
                if (!_active(owner)) return;
                forwarder.forward(
                  ForwardRequest(
                    owner: owner,
                    source: widget.args.sourceConversationId,
                    destination: destination,
                    name: recipient.name,
                    messages: widget.args.messages,
                    comment: _comment.text,
                    fromDevice: widget.args.fromDevice,
                    opened: recipient.entry == null,
                  ),
                );
                _handed.add(recipient.key);
              } catch (_) {
                // A failed recipient must not block the rest of the selection.
                _failed.add(recipient.key);
              }
            }(),
      ]);
      if (!mounted || !_active(owner)) return;
      if (_failed.isNotEmpty) return;
      for (final message in widget.args.messages) {
        widget.args.onForwarded(message.id);
      }
      context.pop(
        ForwardOutcome([
          for (final recipient in _selected.values)
            if (_destinationId(recipient) case final id?)
              (conversationId: id, name: recipient.name),
        ]),
      );
    } finally {
      if (mounted && _sending) setState(() => _sending = false);
    }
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
                  : _handed.contains(target.key)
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
