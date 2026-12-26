import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:iconsax/iconsax.dart';

import '../../../../config/theme/design_tokens.dart';
import '../../../../core/platform/platform_ui.dart';
import '../../../../core/platform/platform_ui_provider.dart';
import '../../../../core/utils/localization_helper.dart';
import '../../../shared/models/conversation_view_data.dart';
import '../../../shared/models/inbox_source.dart';
import '../../../widgets/common/context_actions_panel.dart';
import '../../../widgets/inbox/conversation_pin.dart';
import '../../../widgets/inbox/inbox_conversation_tile.dart';

/// A mobile inbox row. Swiping never deletes a conversation, and a long
/// press remains an accessible alternative to either swipe direction.
class ConversationRow extends ConsumerWidget {
  const ConversationRow({
    super.key,
    required this.data,
    required this.onTap,
    this.onArchive,
    this.onMarkRead,
    this.onDelete,
    this.onTogglePin,
    this.onToggleMute,
    this.onSelect,
    this.onAvatar,
    this.isPinned = false,
    this.isMuted = false,
    this.isArchived = false,
    this.isManuallyUnread = false,
    this.selecting = false,
    this.selected = false,
    this.draft = '',
    this.typing = false,
    this.source,
  });

  final ConversationListItemData data;
  final VoidCallback onTap;
  final VoidCallback? onArchive;
  final VoidCallback? onMarkRead;
  final VoidCallback? onDelete;
  final VoidCallback? onTogglePin;
  final VoidCallback? onToggleMute;
  final VoidCallback? onSelect;

  /// Shows the person's photo card when the avatar is tapped.
  final VoidCallback? onAvatar;
  final bool isPinned;
  final bool isMuted;
  final bool isArchived;
  final bool isManuallyUnread;
  final bool selecting;
  final bool selected;
  final String draft;
  final bool typing;

  /// Named on the row where several sources share the list.
  final InboxSource? source;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isApple = ref.watch(platformUiProvider).platform.isApple;
    final unread = data.hasUnread || data.unreadCount > 0 || isManuallyUnread;
    final row = InboxConversationTile(
      data: data,
      source: source,
      isPinned: isPinned,
      isMuted: isMuted,
      isManuallyUnread: isManuallyUnread,
      draft: draft,
      typing: typing,
      onTap: selecting ? onSelect ?? onTap : onTap,
      onAvatarTap: selecting ? null : onAvatar,
      showChevron: isApple && !selecting,
      appleTypography: isApple,
    );
    if (selecting) {
      final colors = Theme.of(context).colorScheme;
      return Semantics(
        selected: selected,
        child: ColoredBox(
          color: selected
              ? colors.primary.withValues(alpha: .09)
              : Colors.transparent,
          child: Stack(
            alignment: AlignmentDirectional.centerStart,
            children: [
              row,
              PositionedDirectional(
                start: DesignTokens.spaceM,
                bottom: DesignTokens.spaceS,
                child: IgnorePointer(
                  child: Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      color: colors.surface,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      selected
                          ? CupertinoIcons.check_mark_circled_solid
                          : CupertinoIcons.circle,
                      size: 21,
                      color: selected
                          ? colors.primary
                          : colors.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (onMarkRead == null &&
        onTogglePin == null &&
        onToggleMute == null &&
        onArchive == null &&
        onSelect == null &&
        onDelete == null) {
      return row;
    }
    final l10n = LocalizationHelper.of(context);
    final readLabel = unread
        ? l10n.inboxToolsMarkRead
        : l10n.inboxToolsMarkUnread;
    final readIcon = unread ? Iconsax.tick_circle : Iconsax.message_notif;
    final archiveLabel = isArchived
        ? l10n.inboxToolsUnarchive
        : l10n.inboxToolsArchive;
    final archiveIcon = isArchived
        ? CupertinoIcons.tray_arrow_up
        : CupertinoIcons.archivebox;
    final actions = <PlatformMenuAction>[
      if (onMarkRead case final mark?)
        PlatformMenuAction(
          label: readLabel,
          icon: readIcon,
          sfSymbol: unread ? 'envelope.open' : 'envelope.badge',
          onPressed: mark,
        ),
      if (onTogglePin case final togglePin?)
        conversationPinAction(
          context,
          isPinned: isPinned,
          onTogglePin: togglePin,
        ),
      if (onToggleMute case final toggleMute?)
        PlatformMenuAction(
          label: isMuted ? l10n.inboxToolsUnmute : l10n.inboxToolsMute,
          icon: isMuted ? CupertinoIcons.bell : CupertinoIcons.bell_slash,
          sfSymbol: isMuted ? 'bell' : 'bell.slash',
          onPressed: toggleMute,
        ),
      if (onArchive case final archive?)
        PlatformMenuAction(
          label: archiveLabel,
          icon: archiveIcon,
          sfSymbol: isArchived ? 'tray.and.arrow.up' : 'archivebox',
          onPressed: archive,
        ),
      if (onSelect case final select?)
        PlatformMenuAction(
          label: l10n.inboxToolsSelect,
          icon: CupertinoIcons.checkmark_circle,
          sfSymbol: 'checkmark.circle',
          onPressed: select,
        ),
      if (onDelete case final remove?)
        PlatformMenuAction(
          label: l10n.inboxToolsRemove,
          icon: Iconsax.trash,
          sfSymbol: 'trash',
          isDestructive: true,
          onPressed: remove,
        ),
    ];

    final interactive = GestureDetector(
      onLongPress: actions.isEmpty
          ? null
          : () => showContextActions(
              context: context,
              preview: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth:
                      MediaQuery.sizeOf(context).width - DesignTokens.spaceXxl,
                ),
                child: row,
              ),
              actions: actions,
            ),
      child: row,
    );
    if (onMarkRead == null || onArchive == null) return interactive;
    return Dismissible(
      key: ValueKey('swipe-${data.id}'),
      background: _SwipeHint(icon: readIcon, label: readLabel, start: true),
      secondaryBackground: _SwipeHint(
        icon: archiveIcon,
        label: archiveLabel,
        start: false,
      ),
      confirmDismiss: (direction) async {
        if (direction == DismissDirection.startToEnd) {
          onMarkRead!();
        } else {
          onArchive!();
        }
        return false;
      },
      child: interactive,
    );
  }
}

class _SwipeHint extends StatelessWidget {
  const _SwipeHint({
    required this.icon,
    required this.label,
    required this.start,
  });
  final IconData icon;
  final String label;
  final bool start;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      color: start ? colors.primary : colors.secondaryContainer,
      alignment: start
          ? AlignmentDirectional.centerStart
          : AlignmentDirectional.centerEnd,
      padding: const EdgeInsets.symmetric(horizontal: DesignTokens.spaceL),
      child: Icon(
        icon,
        semanticLabel: label,
        color: start ? colors.onPrimary : colors.onSecondaryContainer,
      ),
    );
  }
}
