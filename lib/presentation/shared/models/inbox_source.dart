import '../../../core/utils/localization_helper.dart';
import '../../../domain/entity/messaging/conversation_list_entry.dart';

/// Where a conversation of the single inbox comes from.
enum InboxSource {
  wattisend,
  support,
  direct;

  static InboxSource of(ConversationListEntry entry) => entry.isWhatsApp
      ? wattisend
      : entry.isInSupportInbox
      ? support
      : direct;

  String label(AppLocalizations l10n) => switch (this) {
    wattisend => 'Wattisend',
    support => l10n.inboxSupportTab,
    direct => l10n.inboxDirectTab,
  };
}

/// The conversations of every source in one list, latest activity first.
///
/// Wattisend sends its conversations in pages. While older ones remain on the
/// server, whatever is older than the last one received waits for them:
/// otherwise they would slip in above what the agent is reading.
List<ConversationListEntry> mergeInboxes(
  List<ConversationListEntry> chat,
  List<ConversationListEntry> whatsApp, {
  required bool olderToCome,
  bool Function(ConversationListEntry entry)? alwaysShow,
}) {
  var oldest = DateTime.fromMillisecondsSinceEpoch(0);
  if (olderToCome && whatsApp.isNotEmpty) {
    oldest = whatsApp
        .map((entry) => entry.date)
        .reduce((a, b) => a.isBefore(b) ? a : b);
  }
  return [
    ...whatsApp,
    for (final entry in chat)
      if (!entry.date.isBefore(oldest) || alwaysShow?.call(entry) == true)
        entry,
  ]..sort((a, b) {
    final date = b.date.compareTo(a.date);
    return date != 0 ? date : a.conversationId.compareTo(b.conversationId);
  });
}
