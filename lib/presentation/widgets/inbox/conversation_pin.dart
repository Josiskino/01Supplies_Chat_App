import 'package:flutter/cupertino.dart';

import '../../../core/platform/platform_ui.dart';
import '../../../core/utils/localization_helper.dart';
import '../../shared/models/conversation_view_data.dart';
import '../common/context_actions_panel.dart';
import 'inbox_conversation_tile.dart';

PlatformMenuAction conversationPinAction(
  BuildContext context, {
  required bool isPinned,
  required VoidCallback onTogglePin,
}) {
  final l10n = LocalizationHelper.of(context);
  return PlatformMenuAction(
    label: isPinned ? l10n.inboxUnpin : l10n.inboxPin,
    icon: isPinned ? CupertinoIcons.pin_slash : CupertinoIcons.pin_fill,
    sfSymbol: isPinned ? 'pin.slash' : 'pin.fill',
    onPressed: onTogglePin,
  );
}

/// Pinned shortcuts and desktop rows share the phone list's pin action.
Future<void> showConversationPinMenu(
  BuildContext context, {
  required ConversationListItemData data,
  required bool isPinned,
  required VoidCallback onTogglePin,
}) => showContextActions(
  context: context,
  preview: ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 400),
    child: InboxConversationTile(data: data, isPinned: isPinned, onTap: () {}),
  ),
  actions: [
    conversationPinAction(
      context,
      isPinned: isPinned,
      onTogglePin: onTogglePin,
    ),
  ],
);
