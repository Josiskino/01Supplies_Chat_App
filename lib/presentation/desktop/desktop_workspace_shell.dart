import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:iconsax/iconsax.dart';
import 'package:supplies_calls/support.dart' show SupportAgentAvailability;

import '../../config/theme/design_tokens.dart';
import '../../config/theme/glass_surfaces.dart';
import '../../config/theme/theme.dart';
import '../../core/calls/agent_calls.dart';
import '../../core/constants/app_ui_route.dart';
import '../../core/platform/window_glass.dart';
import '../../core/providers/auth/auth_provider.dart';
import '../../core/providers/messaging/message_provider.dart';
import '../../core/providers/messaging/pinned_provider.dart';
import '../../core/providers/messaging/support_provider.dart';
import '../../core/utils/chat_date_formatter.dart';
import '../../core/utils/localization_helper.dart';
import '../../core/whatsapp/whatsapp_repository.dart';
import '../../domain/entity/messaging/conversation_list_entry.dart';
import '../pages/calls/calls_screen.dart';
import '../pages/calls/widgets/agent_call_widgets.dart';
import '../pages/contacts/contacts_screen.dart';
import '../pages/conversation_detail/conversation_detail_screen.dart';
import '../pages/whatsapp/whatsapp_entries.dart';
import '../shared/models/conversation_view_data.dart';
import '../shared/models/inbox_source.dart';
import 'widgets/contact_profile_panel.dart';
import 'widgets/conversation_list_panel.dart';
import 'widgets/workspace_icon_rail.dart';
import 'widgets/workspace_sidebar.dart';

abstract final class WorkspaceBreakpoints {
  static const double profileMin = 1360;
  static const double sidebarMin = 1080;
  static const double listMin = 820;
}

/// The desktop workspace shares its queue, thread and sending behavior with
/// the compact layout. Selection stays local to this side-by-side workspace.
class DesktopWorkspaceShell extends ConsumerStatefulWidget {
  const DesktopWorkspaceShell({super.key});

  @override
  ConsumerState<DesktopWorkspaceShell> createState() =>
      _DesktopWorkspaceShellState();
}

class _DesktopWorkspaceShellState extends ConsumerState<DesktopWorkspaceShell> {
  String _sectionId = 'chats';
  String? _conversationId;
  String _query = '';
  bool _isProfileOpen = true;
  final _searchFocus = FocusNode();

  @override
  void dispose() {
    _searchFocus.dispose();
    super.dispose();
  }

  void _select(String id) {
    // Wattisend conversations have their own screen.
    if (id.startsWith(ConversationListEntry.whatsAppPrefix)) {
      unawaited(context.push(AppUiRoute.conversationDetailPath(id)));
      return;
    }
    setState(() {
      _conversationId = id;
      _isProfileOpen = true;
    });
  }

  bool _loadingMore = false;

  /// The following Wattisend conversations, as the reader nears the end.
  Future<void> _more(WhatsAppRepository repository) async {
    if (_loadingMore || !repository.hasMore || repository.offline) return;
    _loadingMore = true;
    try {
      await repository.more();
    } finally {
      _loadingMore = false;
    }
  }

  void _section(String id) => setState(() {
    _sectionId = id;
    _conversationId = null;
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final queue = ref.watch(supportQueueProvider);
    final pins = ref.watch(pinnedConversationsProvider);
    final me = ref.watch(currentUserIdProvider);
    final repository = ref.watch(whatsAppRepositoryProvider);
    final whatsAppEntries = ref.watch(whatsAppEntriesProvider);
    final needle = _query.trim().toLowerCase();
    final olderToCome =
        whatsAppEntries.isNotEmpty &&
        repository != null &&
        repository.hasMore &&
        !repository.offline;
    List<ConversationListEntry> merge({required bool olderToCome}) =>
        mergeInboxes(
          queue.value ?? const [],
          whatsAppEntries,
          olderToCome: olderToCome,
          alwaysShow: (entry) => pins.contains(entry.conversationId),
        );
    final entries = merge(olderToCome: false);
    // Counters and the open conversation come from the whole list; only the
    // single list waits for the older Wattisend conversations.
    final waiting = olderToCome && _sectionId == 'chats' && needle.isEmpty;
    final listed = !waiting
        ? null
        : {for (final e in merge(olderToCome: true)) e.conversationId};
    entries.sort((a, b) {
      final pinned = (pins.contains(a.conversationId) ? 0 : 1).compareTo(
        pins.contains(b.conversationId) ? 0 : 1,
      );
      if (pinned != 0) return pinned;
      final date = b.date.compareTo(a.date);
      return date != 0 ? date : a.conversationId.compareTo(b.conversationId);
    });
    final filtered = entries.where((entry) {
      final matchesSection = switch (_sectionId) {
        'support' => InboxSource.of(entry) == InboxSource.support,
        'direct' => InboxSource.of(entry) == InboxSource.direct,
        'unread' => entry.unreadCount > 0,
        'pinned' => pins.contains(entry.conversationId),
        _ => true,
      };
      return matchesSection &&
          listed?.contains(entry.conversationId) != false &&
          entry.matches(needle);
    }).toList();
    final sources = {
      for (final e in filtered) e.conversationId: InboxSource.of(e),
    };
    final mixed = !const {'support', 'direct'}.contains(_sectionId);
    if (olderToCome && mixed && filtered.length < 12) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_more(repository));
      });
    }
    final active = entries
        .where((e) => e.conversationId == _conversationId)
        .firstOrNull;
    final callsSection = _sectionId == 'calls';
    final contacts = _sectionId == 'contacts' || callsSection;
    final l10n = LocalizationHelper.of(context);
    final missedCalls = ref.watch(missedCallsCountProvider);
    final availability = ref.watch(
      agentCallsProvider.select((s) => s.availability),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final showSidebar = width >= WorkspaceBreakpoints.sidebarMin;
        final showList =
            !contacts &&
            (width >= WorkspaceBreakpoints.listMin || active == null);
        final showProfile =
            !contacts &&
            active != null &&
            _isProfileOpen &&
            width >= WorkspaceBreakpoints.profileMin;
        // Section badges count conversations awaiting a read, never the
        // section size: a red total read as a pile of unread messages.
        final unread = entries.where((e) => e.unreadCount > 0).toList();
        final supportUnread = unread
            .where((e) => InboxSource.of(e) == InboxSource.support)
            .length;
        final directUnread = unread
            .where((e) => InboxSource.of(e) == InboxSource.direct)
            .length;
        final sections = <WorkspaceSectionData>[
          WorkspaceSectionData(
            id: 'chats',
            icon: Iconsax.message,
            label: 'Discussions',
            badgeCount: unread.length,
          ),
          WorkspaceSectionData(
            id: 'support',
            icon: Iconsax.support,
            label: l10n.inboxSupportTab,
            badgeCount: supportUnread,
          ),
          WorkspaceSectionData(
            id: 'direct',
            icon: Iconsax.messages,
            label: l10n.inboxDirectTab,
            badgeCount: directUnread,
          ),
          WorkspaceSectionData(
            id: 'unread',
            icon: Iconsax.direct_notification,
            label: 'Non lues',
            badgeCount: unread.length,
          ),
          WorkspaceSectionData(
            id: 'pinned',
            icon: CupertinoIcons.pin_fill,
            label: l10n.inboxPinnedSection,
            badgeCount: entries
                .where((e) => pins.contains(e.conversationId))
                .length,
          ),
          WorkspaceSectionData(
            id: 'calls',
            icon: Iconsax.call,
            label: l10n.callsTitle,
            badgeCount: missedCalls,
          ),
          const WorkspaceSectionData(
            id: 'contacts',
            icon: Iconsax.profile_2user,
            label: 'Contacts',
          ),
        ];
        return GlassBackdrop(
          enabled: isDark || !WindowGlass.isEnabled,
          child: Row(
            children: [
              WorkspaceIconRail(
                selectedIndex: callsSection
                    ? -2
                    : contacts
                    ? -1
                    : 1,
                visibleIndices: const {1},
                userName: ref.watch(currentUserProvider)?.displayName ?? '',
                onSelected: (_) => _section('chats'),
                onContacts: () => _section('contacts'),
                onCalls: () => _section('calls'),
                callsTooltip: l10n.callsTitle,
                callsBadgeCount: missedCalls,
                presence: switch (availability) {
                  SupportAgentAvailability.available => PresenceStatus.online,
                  SupportAgentAvailability.offline => PresenceStatus.offline,
                  _ => PresenceStatus.away,
                },
                presenceTooltip: availabilityLabel(l10n, availability),
                onPresenceTap:
                    availability == SupportAgentAvailability.available ||
                        availability == SupportAgentAvailability.paused
                    ? () => setAgentAvailability(
                        context,
                        ref,
                        availability != SupportAgentAvailability.available,
                      )
                    : null,
                onSettings: () => context.push(AppUiRoute.settings),
                topInset: WindowGlass.titleBarInset,
                isDarkMode: isDark,
                onToggleTheme: () {
                  ref
                      .read(themeProvider.notifier)
                      .setThemeMode(isDark ? ThemeMode.light : ThemeMode.dark);
                  WindowGlass.updateForTheme(isDark: !isDark);
                },
              ),
              if (showSidebar)
                WorkspaceSidebar(
                  sections: sections,
                  selectedSectionId: _sectionId,
                  onSectionSelected: _section,
                  onSearchTap: () {
                    _section('chats');
                    _searchFocus.requestFocus();
                  },
                ),
              if (showList)
                SizedBox(
                  width: width < WorkspaceBreakpoints.listMin
                      ? width - WorkspaceIconRail.width
                      : ConversationListPanel.width,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // A failed background refresh keeps the current list (see
                      // SupportQueue.requestRefresh); only a first load that
                      // never succeeded needs the retry banner.
                      if (queue.hasError && !queue.hasValue)
                        MaterialBanner(
                          content: const Text(
                            'Actualisation impossible. Réessayez.',
                          ),
                          actions: [
                            TextButton(
                              onPressed: () =>
                                  ref.invalidate(supportQueueProvider),
                              child: const Text('Réessayer'),
                            ),
                          ],
                        ),
                      Expanded(
                        child: ConversationListPanel(
                          conversations: [
                            for (final entry in filtered)
                              ConversationListItemData.fromEntry(
                                entry,
                                timeLabel: ChatDateFormatter.listLabel(
                                  entry.date,
                                ),
                                currentUserId: me,
                              ),
                          ],
                          sourceOf: mixed ? (id) => sources[id] : null,
                          onNearEnd: mixed && repository != null
                              ? () => unawaited(_more(repository))
                              : null,
                          selectedId: active?.conversationId,
                          onSelected: _select,
                          pinnedIds: pins,
                          onTogglePin: (id) => ref
                              .read(pinnedConversationsProvider.notifier)
                              .toggle(id),
                          statusFilterLabel: sections
                              .firstWhere(
                                (s) => s.id == _sectionId,
                                orElse: () => sections.first,
                              )
                              .label,
                          onQueryChanged: (value) =>
                              setState(() => _query = value),
                          searchFocusNode: _searchFocus,
                          // Only the first load shows placeholders: realtime
                          // events and the periodic refresh reload the queue
                          // silently while the previous list stays on screen.
                          isLoading: queue.isLoading && !queue.hasValue,
                        ),
                      ),
                    ],
                  ),
                ),
              if (callsSection)
                const Expanded(child: CallsScreen())
              else if (contacts)
                const Expanded(child: ContactsScreen())
              else if (width >= WorkspaceBreakpoints.listMin || active != null)
                Expanded(
                  child: active == null
                      ? const Center(
                          child: Text('Sélectionnez une conversation'),
                        )
                      : ConversationDetailScreen(
                          key: ValueKey(active.conversationId),
                          conversationId: active.conversationId,
                          contactName: active.title,
                          embedded: true,
                          onOpenConversation: (id, _) => _select(id),
                          onBack: width < WorkspaceBreakpoints.listMin
                              ? () => setState(() => _conversationId = null)
                              : null,
                        ),
                ),
              if (showProfile)
                ContactProfilePanel(
                  contact: ContactProfileData(
                    name: active.title,
                    avatarUrl: active.avatarUrl,
                    role: [
                      active.isSupport ? 'Support' : 'Conversation directe',
                      if (active.peerRoleLabel != null) active.peerRoleLabel!,
                    ].join(' · '),
                  ),
                  onClose: () => setState(() => _isProfileOpen = false),
                ),
            ],
          ),
        );
      },
    );
  }
}

const double kWorkspaceMinWidth = DesignTokens.railWidth * 2 + 480;
