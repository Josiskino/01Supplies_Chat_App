import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:iconsax/iconsax.dart';

import '../../../config/theme/design_tokens.dart';
import '../../../core/constants/app_ui_route.dart';
import '../../../core/platform/app_platform.dart';
import '../../../core/platform/platform_ui.dart';
import '../../../core/platform/platform_ui_provider.dart';
import '../../../core/providers/messaging/draft_provider.dart';
import '../../../core/providers/messaging/inbox_tools_provider.dart';
import '../../../core/providers/messaging/message_provider.dart';
import '../../../core/providers/messaging/pinned_provider.dart';
import '../../../core/providers/messaging/support_provider.dart';
import '../../../core/providers/realtime/realtime_provider.dart';
import '../../../core/utils/chat_date_formatter.dart';
import '../../../core/utils/localization_helper.dart';
import '../../../core/services/wattisend_session.dart';
import '../../../core/utils/refresh_gate.dart';
import '../../../core/whatsapp/whatsapp_repository.dart';
import '../../../domain/entity/messaging/conversation_list_entry.dart';
import '../../shared/models/conversation_view_data.dart';
import '../../shared/models/inbox_source.dart';
import '../../widgets/common/empty_state_widget.dart';
import '../../widgets/profile_photo/avatar_card.dart';
import '../../widgets/common/platform_page.dart';
import '../../widgets/common/platform_refresh.dart';
import '../../widgets/inbox/conversation_pin.dart';
import '../../widgets/inbox/waiting_customers.dart';
import '../../widgets/search/custom_search_bar.dart';
import '../call/widgets/support_callback_button.dart';
import '../conversation_detail/contact_info_screen.dart';
import '../whatsapp/whatsapp_call_screen.dart';
import '../whatsapp/whatsapp_contact_screen.dart';
import '../whatsapp/whatsapp_entries.dart';
import '../whatsapp/whatsapp_inbox.dart';
import 'widgets/conversation_row.dart';
import 'widgets/inbox_filters.dart';
import 'widgets/pinned_strip_header.dart';

/// Liste des fils de discussion avec les clients.
///
/// Affiche la **file d'attente commune** du support : tous les admins voient les
/// mêmes demandes, et le premier qui répond s'en saisit. Cf. `supportQueue`.
///
/// Wattisend, support and direct conversations share one list, by last
/// activity; each row names where it comes from. Shortcuts follow the search
/// results.
class ConversationsScreen extends ConsumerStatefulWidget {
  const ConversationsScreen({super.key, this.whatsAppOnly = false});

  /// Only the WhatsApp conversations, for the desktop workspace.
  final bool whatsAppOnly;

  @override
  ConsumerState<ConversationsScreen> createState() =>
      _ConversationsScreenState();
}

class _ConversationsScreenState extends ConsumerState<ConversationsScreen>
    with RestorationMixin {
  bool _isEditing = false;
  final _selected = <String>{};
  InboxFilter _filter = InboxFilter.all;
  bool get _archived => _filter == InboxFilter.archived;
  InboxTools get _tools => ref.read(inboxToolsProvider.notifier);
  AppLocalizations get _strings => LocalizationHelper.of(context);
  final _search = RestorableString('');
  final _searchController = TextEditingController();
  final _refreshGate = RefreshGate();
  String get _query => _search.value;
  set _query(String value) => _search.value = value;

  @override
  String get restorationId => 'chat-inbox';

  @override
  void restoreState(RestorationBucket? oldBucket, bool initialRestore) {
    registerForRestoration(_search, 'query');
    _searchController.text = _search.value;
  }

  @override
  void dispose() {
    _search.dispose();
    _searchController.dispose();
    super.dispose();
  }

  /// Pull-to-refresh: reloads the inbox from the API through the queue's own
  /// refresh, and reports a failure even when the previous list was kept.
  Future<void> _refresh() => _refreshGate.run(() async {
    // A lost connection to Wattisend shows on its own line.
    final whatsApp = _whatsAppShown
        ? ref.read(whatsAppRepositoryProvider)?.refresh()
        : null;
    if (widget.whatsAppOnly) return whatsApp;
    bool fresh;
    try {
      fresh = await ref.read(supportQueueProvider.notifier).refresh();
    } catch (_) {
      fresh = false;
    }
    await whatsApp;
    if (fresh || !mounted) return;
    ref
        .read(platformUiProvider)
        .overlays
        .notify(
          context: context,
          message: LocalizationHelper.of(context).refreshFailed,
          isError: true,
        );
  });

  /// WhatsApp stays offered while the connection is down: what is on the
  /// device can be read.
  bool get _whatsAppAvailable {
    final access = ref.read(whatsAppAccessProvider);
    final session = ref.read(wattisendSessionProvider);
    return session != null &&
        (access.value == true ||
            access.isLoading ||
            access.hasError ||
            session.temporarilyUnavailable);
  }

  bool get _whatsAppShown => widget.whatsAppOnly || _whatsAppAvailable;

  bool _loadingMore = false;

  /// The following WhatsApp conversations, as the reader nears the end.
  Future<void> _more(WhatsAppRepository repository) async {
    if (_loadingMore || !repository.hasMore || repository.offline) return;
    _loadingMore = true;
    try {
      await repository.more();
    } finally {
      _loadingMore = false;
    }
  }

  void _openConversation(ConversationListItemData conversation) {
    _tools.clearReminder(conversation.id);
    context.push(
      AppUiRoute.conversationDetailPath(conversation.id),
      extra: {'contactName': conversation.name},
    );
  }

  /// The person's photo in a card, with shortcuts to the conversation and
  /// to the contact screen.
  void _showAvatar(
    ConversationListItemData conversation,
    ConversationListEntry entry,
  ) {
    showAvatarCard(
      context,
      name: conversation.name,
      photoUrl: conversation.avatarUrl,
      roleLabel: entry.peerRoleLabel,
      heroTag: 'inbox-avatar:${conversation.id}',
      onMessage: () => _openConversation(conversation),
      onCall: entry.isWhatsApp
          ? _whatsAppCall(conversation)
          : supportCallbackAvailableNow(
              ref,
              eligible:
                  (entry.isSupport || entry.ticketId != null) &&
                  entry.peerRole?.canBeCalledBySupport == true,
            )
          ? () => startSupportCallback(context, ref, conversation.id)
          : null,
      onInfo: () => _showContact(conversation, entry),
    );
  }

  VoidCallback? _whatsAppCall(ConversationListItemData conversation) {
    final repository = ref.read(whatsAppRepositoryProvider);
    if (repository == null || !repository.allows('send')) return null;
    return () => startWhatsAppCall(
      context,
      ref,
      repository,
      _whatsAppId(conversation.id),
      conversation.name,
    );
  }

  static String _whatsAppId(String id) =>
      id.substring(ConversationListEntry.whatsAppPrefix.length);

  Future<void> _showContact(
    ConversationListItemData conversation,
    ConversationListEntry entry,
  ) async {
    final outcome = entry.isWhatsApp
        ? await showWhatsAppContact(
            context,
            _whatsAppId(conversation.id),
            conversation.name,
          )
        : await context.push<ContactInfoOutcome>(
            AppUiRoute.contactInfo,
            extra: ContactInfoArgs(
              conversationId: conversation.id,
              name: conversation.name,
              entry: entry,
              allowReminders: ref.read(platformUiProvider).platform.isMobile,
            ),
          );
    if (!mounted || outcome == null) return;
    // Searching and jumping happen in the thread: open it, at the message
    // chosen if there is one.
    _tools.clearReminder(conversation.id);
    context.push(
      AppUiRoute.conversationDetailPath(conversation.id),
      extra: {
        'contactName': conversation.name,
        if (outcome case ContactInfoJump(:final messageId))
          'messageId': messageId,
      },
    );
  }

  void _togglePin(ConversationListItemData conversation) {
    ref.read(pinnedConversationsProvider.notifier).toggle(conversation.id);
  }

  void _finishSelection() => setState(() {
    _isEditing = false;
    _selected.clear();
  });

  void _select(String id) => setState(() {
    _isEditing = true;
    if (!_selected.remove(id)) _selected.add(id);
  });

  void _setFilter(InboxFilter filter) => setState(() {
    _filter = filter;
    _selected.clear();
  });

  void _resetSearch() => setState(() {
    _query = '';
    _searchController.clear();
    _filter = InboxFilter.all;
    _selected.clear();
  });

  Future<void> _apply(Future<bool> operation, {bool reading = false}) async {
    final owner = ref.read(currentUserIdProvider);
    if (_isEditing) _finishSelection();
    final ok = await operation;
    if (ok || !mounted || ref.read(currentUserIdProvider) != owner) return;
    ref
        .read(platformUiProvider)
        .overlays
        .notify(
          context: context,
          message: reading
              ? _strings.inboxToolsReadFailed
              : _strings.inboxToolsSaveFailed,
          isError: true,
        );
  }

  /// Archives (or brings back) conversations, then offers to undo for a few
  /// seconds: a swipe or a tap in the selection bar is easily unintended,
  /// and the conversation leaves the list at once.
  Future<void> _setArchived(List<String> ids, bool archive) async {
    if (ids.isEmpty) return;
    final owner = ref.read(currentUserIdProvider);
    final tools = _tools;
    if (_isEditing) _finishSelection();
    final ok = await tools.setArchived(ids, archive);
    if (!mounted || ref.read(currentUserIdProvider) != owner) return;
    final overlays = ref.read(platformUiProvider).overlays;
    if (!ok) {
      overlays.notify(
        context: context,
        message: _strings.inboxToolsSaveFailed,
        isError: true,
      );
      return;
    }
    overlays.notify(
      context: context,
      message: archive
          ? _strings.inboxToolsArchivedCount(ids.length)
          : _strings.inboxToolsUnarchivedCount(ids.length),
      actionLabel: _strings.inboxToolsUndo,
      duration: const Duration(seconds: 5),
      onAction: () {
        // The account may have changed while the message was shown.
        if (ref.read(currentUserIdProvider) != owner) return;
        unawaited(tools.setArchived(ids, !archive));
      },
    );
  }

  void _changeRead(List<ConversationListEntry> entries, bool read) {
    if (read) {
      final repository = ref.read(whatsAppRepositoryProvider);
      final (whatsApp, chat) = (
        entries.where((e) => e.isWhatsApp).map((e) => e.conversationId),
        entries.where((e) => !e.isWhatsApp),
      );
      if (whatsApp.isNotEmpty) {
        for (final id in whatsApp) {
          repository?.seen(_whatsAppId(id));
        }
        _apply(_tools.setUnread(whatsApp, false));
      }
      if (chat.isNotEmpty) _apply(_tools.markRead(chat), reading: true);
    } else {
      _apply(_tools.setUnread(entries.map((e) => e.conversationId), true));
    }
  }

  Future<void> _remove(List<ConversationListEntry> entries) async {
    final owner = ref.read(currentUserIdProvider);
    final l10n = _strings;
    final confirmed = await ref
        .read(platformUiProvider)
        .overlays
        .confirm(
          context: context,
          title: l10n.inboxToolsRemoveTitle,
          message: l10n.inboxToolsRemoveBody,
          confirmLabel: l10n.inboxToolsConfirmRemove,
          cancelLabel: l10n.cancel,
          isDestructive: true,
        );
    if (confirmed != true ||
        !mounted ||
        ref.read(currentUserIdProvider) != owner) {
      return;
    }
    final removed = await _tools.remove(entries);
    if (!mounted || ref.read(currentUserIdProvider) != owner) return;
    if (!removed) {
      ref
          .read(platformUiProvider)
          .overlays
          .notify(
            context: context,
            message: l10n.inboxToolsSaveFailed,
            isError: true,
          );
      return;
    }
    if (_isEditing) _finishSelection();
    _setPins(entries.map((e) => e.conversationId), false);
  }

  void _setPins(Iterable<String> ids, bool pin) {
    final pins = ref.read(pinnedConversationsProvider.notifier);
    for (final id in ids) {
      if (pins.isPinned(id) != pin) pins.toggle(id);
    }
  }

  Future<void> _selectionMenu(List<ConversationListEntry> entries) async {
    final l10n = _strings;
    final owner = ref.read(currentUserIdProvider);
    final ids = entries.map((e) => e.conversationId).toList();
    final pin = !ids.every(ref.read(pinnedConversationsProvider).contains);
    final mute = !ids.every(ref.read(inboxToolsProvider).muted.contains);
    final choice = await ref
        .read(platformUiProvider)
        .overlays
        .pickOption(
          context: context,
          title: l10n.inboxToolsSelection(entries.length),
          labels: [
            pin ? l10n.inboxPin : l10n.inboxUnpin,
            mute ? l10n.inboxToolsMute : l10n.inboxToolsUnmute,
            l10n.inboxToolsRemove,
          ],
          leadingIcons: [
            pin ? CupertinoIcons.pin_fill : CupertinoIcons.pin_slash,
            mute ? CupertinoIcons.bell_slash : CupertinoIcons.bell,
            Iconsax.trash,
          ],
        );
    if (!mounted || ref.read(currentUserIdProvider) != owner) return;
    switch (choice) {
      case 0:
        _setPins(ids, pin);
        _finishSelection();
      case 1:
        await _apply(_tools.setMuted(ids, mute));
      case 2:
        await _remove(entries);
    }
  }

  List<PlatformAction> _selectionActions(
    List<ConversationListEntry> selected,
    InboxToolsState tools,
  ) {
    if (selected.isEmpty) return [];
    final read = selected.any(tools.isUnread);
    final l10n = _strings;
    return [
      PlatformAction(
        icon: read ? Iconsax.tick_circle : Iconsax.message_notif,
        sfSymbol: read ? 'envelope.open' : 'envelope.badge',
        label: read ? l10n.inboxToolsMarkRead : l10n.inboxToolsMarkUnread,
        onPressed: () => _changeRead(selected, read),
      ),
      PlatformAction(
        icon: _archived
            ? CupertinoIcons.tray_arrow_up
            : CupertinoIcons.archivebox,
        sfSymbol: _archived ? 'tray.and.arrow.up' : 'archivebox',
        label: _archived ? l10n.inboxToolsUnarchive : l10n.inboxToolsArchive,
        onPressed: () => _setArchived(
          selected.map((e) => e.conversationId).toList(),
          !_archived,
        ),
      ),
      PlatformAction(
        icon: Iconsax.more,
        sfSymbol: 'ellipsis',
        label: l10n.inboxToolsActions,
        onPressed: () => _selectionMenu(selected),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationHelper.of(context);
    final platformUi = ref.watch(platformUiProvider);
    final isAndroid = platformUi.platform == AppPlatform.android;
    final async = ref.watch(supportQueueProvider);
    ref.watch(whatsAppAccessProvider);
    ref.watch(wattisendSessionProvider);
    final repository = ref.watch(whatsAppRepositoryProvider);
    final whatsAppOnly = widget.whatsAppOnly;
    final whatsApp = _whatsAppShown;
    final whatsAppEntries = ref.watch(whatsAppEntriesProvider);
    final waiting = whatsApp
        ? ref.watch(whatsAppWaitingProvider)
        : const <ConversationListEntry>[];
    // One source answering is enough to show the list.
    final chatOnly = !whatsAppOnly && whatsAppEntries.isEmpty;

    // La file est la seule source : tant qu'elle n'a pas répondu, l'écran ne
    // peut rien afficher de vrai.
    if (chatOnly && async.isLoading && !async.hasValue) {
      return PlatformPage(
        title: l10n.conversationsTitle,
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    if (chatOnly && async.hasError && !async.hasValue) {
      return PlatformPage(
        title: l10n.conversationsTitle,
        body: PlatformRefreshScrollView(
          onRefresh: _refresh,
          slivers: [
            SliverFillRemaining(
              hasScrollBody: false,
              child: EmptyStateWidget(
                icon: Iconsax.cloud_cross,
                title: l10n.inboxToolsUnavailable,
                message: async.error.toString().replaceFirst('Exception: ', ''),
              ),
            ),
          ],
        ),
      );
    }

    final pinnedIds = ref.watch(pinnedConversationsProvider);
    final me = ref.watch(currentUserIdProvider);
    final tools = ref.watch(inboxToolsProvider);
    final chatEntries = async.value ?? const <ConversationListEntry>[];
    final visible = <String, ConversationListEntry>{};
    final needle = _query.trim().toLowerCase();
    final filtering = needle.isNotEmpty || _filter != InboxFilter.all;
    final olderToCome =
        whatsApp &&
        repository != null &&
        repository.hasMore &&
        !repository.offline;
    final entries = whatsAppOnly
        ? whatsAppEntries
        : mergeInboxes(
            chatEntries,
            whatsAppEntries,
            olderToCome: olderToCome && !filtering,
            alwaysShow: (entry) => pinnedIds.contains(entry.conversationId),
          );

    // The queue is already ordered by last activity. Keep that order inside
    // each group, and use the same filtered pins for the shortcuts and rows.
    final pinned = <ConversationListItemData>[];
    final unpinned = <ConversationListItemData>[];
    for (final entry in entries) {
      final id = entry.conversationId;
      if (tools.isHidden(entry)) continue;
      if (tools.archived.contains(id) != _archived) continue;
      final matches = switch (_filter) {
        InboxFilter.all || InboxFilter.archived => true,
        InboxFilter.unread => tools.isUnread(entry),
        InboxFilter.mine => me != null && entry.assigneeId == me,
        InboxFilter.unclaimed => entry.isUnclaimed,
        InboxFilter.pinned => pinnedIds.contains(id),
        InboxFilter.muted => tools.muted.contains(id),
        InboxFilter.drafts =>
          ref.watch(messageDraftProvider(id)).trim().isNotEmpty,
      };
      if (!matches) continue;
      if (!entry.matches(needle)) continue;
      visible[id] = entry;
      final conversation = ConversationListItemData.fromEntry(
        entry,
        timeLabel: ChatDateFormatter.listLabel(entry.date),
        showPeerRole: isAndroid,
        currentUserId: me,
      );
      final group = pinnedIds.contains(conversation.id) ? pinned : unpinned;
      group.add(conversation);
    }
    final conversations = [...pinned, ...unpinned];

    final selected = [
      for (final entry in visible.values)
        if (_selected.contains(entry.conversationId)) entry,
    ];
    final selectingAll =
        visible.isNotEmpty && selected.length == visible.length;
    final pinnedFilter = _filter == InboxFilter.pinned;
    final colors = Theme.of(context).colorScheme;

    final empty = conversations.isEmpty;
    // WhatsApp comes in pages: a filter may keep nothing of the first ones,
    // and the single list waits for them.
    if (olderToCome &&
        (filtering || !whatsAppOnly) &&
        conversations.length < 12) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_more(repository));
      });
    }

    return PopScope(
      canPop: !_isEditing,
      onPopInvokedWithResult: (popped, _) {
        if (!popped && _isEditing) _finishSelection();
      },
      child: platformUi.shell.buildPage(
        title: _isEditing
            ? l10n.inboxToolsSelection(selected.length)
            : widget.whatsAppOnly
            ? 'Wattisend'
            : l10n.conversationsTitle,
        leadingAction: !_isEditing
            ? null
            : PlatformAction(
                icon: Icons.close,
                sfSymbol: 'xmark',
                label: l10n.cancel,
                onPressed: _finishSelection,
              ),
        actions: _isEditing
            ? _selectionActions(selected, tools)
            : [
                PlatformAction(
                  icon: Iconsax.search_normal_1,
                  sfSymbol: 'magnifyingglass',
                  label: l10n.inboxToolsSearch,
                  onPressed: () => context.push(AppUiRoute.search),
                ),
                PlatformAction(
                  icon: Iconsax.edit_2,
                  sfSymbol: 'square.and.pencil',
                  label: l10n.inboxToolsSelect,
                  onPressed: () {
                    FocusScope.of(context).unfocus();
                    setState(() => _isEditing = true);
                  },
                ),
              ],
        // `CustomScrollView` et non `ListView` : la bande d'épinglés doit rester
        // accrochée en haut tout en se repliant, ce qu'un simple premier élément
        // de liste ne sait pas faire — il défile et disparaît.
        body: NotificationListener<ScrollUpdateNotification>(
          onNotification: (notification) {
            if (whatsApp &&
                repository != null &&
                notification.metrics.axis == Axis.vertical &&
                notification.metrics.extentAfter < 400) {
              unawaited(_more(repository));
            }
            return false;
          },
          child: PlatformRefreshScrollView(
            onRefresh: _refresh,
            restorationId: 'chat-inbox-scroll',
            slivers: [
              SliverToBoxAdapter(
                child: Column(
                  children: [
                    if (_isEditing)
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: TextButton.icon(
                          icon: Icon(
                            selectingAll
                                ? CupertinoIcons.minus_circle
                                : CupertinoIcons.checkmark_circle,
                          ),
                          label: Text(
                            selectingAll
                                ? l10n.inboxToolsSelectNone
                                : l10n.inboxToolsSelectAll,
                          ),
                          onPressed: visible.isEmpty
                              ? null
                              : () => setState(() {
                                  _selected.clear();
                                  if (!selectingAll) {
                                    _selected.addAll(visible.keys);
                                  }
                                }),
                        ),
                      )
                    else ...[
                      const SizedBox(height: DesignTokens.spaceM),
                      CustomSearchBar(
                        controller: _searchController,
                        hintText: l10n.inboxSearchHint,
                        onChanged: (value) => setState(() => _query = value),
                      ),
                      InboxFilters(
                        support: true,
                        whatsapp: whatsAppOnly,
                        value: _filter,
                        onChanged: _setFilter,
                      ),
                      if (whatsApp &&
                          repository != null &&
                          repository.offline &&
                          (repository.hasContent || !whatsAppOnly))
                        WhatsAppOfflineLine(
                          onRetry: repository.retry,
                          label: !whatsAppOnly
                              ? l10n.inboxWattisendOffline
                              : null,
                        ),
                      if (!whatsAppOnly && async.hasError && !async.hasValue)
                        WhatsAppOfflineLine(
                          onRetry: () => unawaited(_refresh()),
                          label: l10n.inboxChatUnavailable,
                        ),
                    ],
                  ],
                ),
              ),
              // Out of the scroll, the filters and the search: nobody answers
              // these customers until somebody opens one.
              if (waiting.isNotEmpty && !_isEditing)
                PinnedHeaderSliver(
                  child: WaitingCustomers(
                    customers: [
                      for (final entry in waiting)
                        ConversationListItemData.fromEntry(
                          entry,
                          timeLabel: ChatDateFormatter.listLabel(entry.date),
                          currentUserId: me,
                        ),
                    ],
                    onOpen: _openConversation,
                  ),
                ),
              if (empty &&
                  repository?.hasContent != true &&
                  (whatsAppOnly ||
                      (repository != null &&
                          !repository.offline &&
                          !filtering)))
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: repository == null || !repository.offline
                      ? const Center(child: CircularProgressIndicator())
                      : WhatsAppUnavailable(onRetry: repository.retry),
                )
              else if (empty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: filtering
                      ? Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (pinnedFilter) ...[
                                Icon(
                                  CupertinoIcons.pin,
                                  size: DesignTokens.iconXl,
                                  color: colors.onSurface.withValues(
                                    alpha: DesignTokens.opacityMedium,
                                  ),
                                ),
                                const SizedBox(height: DesignTokens.spaceM),
                              ],
                              Text(
                                pinnedFilter && needle.isEmpty
                                    ? l10n.inboxPinnedEmpty
                                    : l10n.inboxToolsNoResults,
                                style: Theme.of(context).textTheme.bodyMedium
                                    ?.copyWith(color: colors.onSurface),
                              ),
                              TextButton.icon(
                                onPressed: _resetSearch,
                                style: pinnedFilter
                                    ? TextButton.styleFrom(
                                        foregroundColor: colors.onSurface
                                            .withValues(
                                              alpha: DesignTokens.opacityHigh,
                                            ),
                                      )
                                    : null,
                                icon: pinnedFilter
                                    ? const Icon(
                                        CupertinoIcons.clear_circled,
                                        size: DesignTokens.iconXs,
                                      )
                                    : null,
                                label: Text(l10n.inboxToolsClearFilters),
                              ),
                            ],
                          ),
                        )
                      : EmptyStateWidget(
                          icon: Iconsax.message,
                          title: l10n.conversationsEmptyTitle,
                          message: whatsAppOnly
                              ? 'Les conversations WhatsApp qui vous sont attribuées apparaîtront ici.'
                              : l10n.conversationsEmptyMessage,
                        ),
                ),
              if (pinned.isNotEmpty && !_isEditing)
                SliverPersistentHeader(
                  pinned: true,
                  delegate: PinnedStripHeader(
                    conversations: pinned,
                    onOpen: _openConversation,
                    onLongPress: (conversation) => showConversationPinMenu(
                      context,
                      data: conversation,
                      isPinned: true,
                      onTogglePin: () => _togglePin(conversation),
                    ),
                    background: Theme.of(context).scaffoldBackgroundColor,
                  ),
                ),
              SliverPadding(
                // Marge **interne** reprise du `MediaQuery` : la coquille y a
                // annoncé la hauteur de la tab bar. Le dernier élément reste donc
                // atteignable, tout en défilant sous le verre — c'est ce qui donne
                // son effet à la barre.
                padding: EdgeInsets.only(
                  bottom:
                      MediaQuery.paddingOf(context).bottom +
                      DesignTokens.spaceM,
                ),
                sliver: SliverList.separated(
                  itemCount: conversations.length,
                  separatorBuilder: (context, index) {
                    // The separator starts under the text, not at the screen
                    // edge: avatars then read as one column.
                    return Divider(
                      height: DesignTokens.borderWidthThin,
                      thickness: DesignTokens.borderWidthThin,
                      indent:
                          DesignTokens.spaceL +
                          DesignTokens.inboxAvatarMobile +
                          DesignTokens.spaceM,
                      endIndent: 0,
                      color: DesignTokens.getBorderColor(
                        Theme.of(context).brightness == Brightness.dark,
                        opacity: 0.08,
                      ),
                    );
                  },
                  itemBuilder: (context, index) {
                    final conversation = conversations[index];
                    final id = conversation.id;
                    final entry = visible[id]!;
                    final muted = tools.muted.contains(id);
                    return Consumer(
                      key: ValueKey(id),
                      builder: (context, ref, _) => ConversationRow(
                        data: conversation,
                        source: !whatsAppOnly ? InboxSource.of(entry) : null,
                        isPinned: pinnedIds.contains(id),
                        isArchived: _archived,
                        isMuted: muted,
                        isManuallyUnread: tools.unread.contains(id),
                        selecting: _isEditing,
                        selected: _selected.contains(id),
                        draft: ref.watch(messageDraftProvider(id)),
                        // WhatsApp does not tell when a customer is typing.
                        typing:
                            !entry.isWhatsApp &&
                            (ref
                                    .watch(typingUsersProvider(id))
                                    .value
                                    ?.isNotEmpty ??
                                false),
                        onSelect: () => _select(id),
                        onTogglePin: () => _togglePin(conversation),
                        onToggleMute: () =>
                            _apply(_tools.setMuted([id], !muted)),
                        onTap: () => _openConversation(conversation),
                        onAvatar: () => _showAvatar(conversation, entry),
                        onMarkRead: () =>
                            _changeRead([entry], tools.isUnread(entry)),
                        onArchive: () => _setArchived([id], !_archived),
                        onDelete: () => _remove([entry]),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
