import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/wattisend_session.dart';
import '../../../core/utils/chat_formatting.dart';
import '../../../core/whatsapp/whatsapp_changes.dart';
import '../../../core/whatsapp/whatsapp_holder.dart';
import '../../../core/whatsapp/whatsapp_repository.dart';
import '../../../domain/entity/messaging/conversation_list_entry.dart';
import 'whatsapp_message_view.dart';

final whatsAppAccessProvider = Provider.autoDispose<AsyncValue<bool>>(
  (ref) => ref
      .watch(whatsappPermissionsProvider)
      .whenData((permissions) => permissions.contains('read')),
);

/// Whether the server said no, as opposed to not having answered: only then
/// does what is stored on the device stop being shown.
final whatsAppRefusedProvider = Provider.autoDispose<bool>((ref) {
  final access = ref.watch(whatsAppAccessProvider);
  return !access.isLoading &&
      access.value == false &&
      ref.watch(wattisendSessionProvider)?.temporarilyUnavailable != true;
});

/// The WhatsApp conversations as lines of the 01 Chat inbox, newest first:
/// the same rows, menus, filters and personal tools apply to both.
final whatsAppEntriesProvider =
    Provider.autoDispose<List<ConversationListEntry>>((ref) {
      ref.watch(whatsAppChangesProvider);
      final repository = ref.watch(whatsAppRepositoryProvider);
      if (repository == null || ref.watch(whatsAppRefusedProvider)) {
        return const [];
      }
      return repository.conversations
          .map((r) => _entry(repository, r))
          .toList();
    });

/// The customers the assistant left to the team, the longest wait first: they
/// stay in sight whatever the list shows, until somebody takes them.
final whatsAppWaitingProvider =
    Provider.autoDispose<List<ConversationListEntry>>((ref) {
      ref.watch(whatsAppChangesProvider);
      final repository = ref.watch(whatsAppRepositoryProvider);
      if (repository == null || ref.watch(whatsAppRefusedProvider)) {
        return const [];
      }
      return repository.waiting.map((r) => _entry(repository, r)).toList();
    });

ConversationListEntry _entry(
  WhatsAppRepository repository,
  Map<String, dynamic> row,
) => ConversationListEntry(
  conversationId: '${ConversationListEntry.whatsAppPrefix}${row['id']}',
  title: whatsAppName(row['name']?.toString() ?? 'WhatsApp'),
  preview: switch (row['preview']?.toString().trim() ?? '') {
    '' => WhatsAppHolder.of(row).label,
    final preview => ChatFormatting.plain(preview),
  },
  date: whatsAppDate(row['last_at']) ?? DateTime.fromMillisecondsSinceEpoch(0),
  unreadCount: repository.unread(row),
  assigneeId: row['mine'] == true ? repository.owner : null,
  phone: row['phone']?.toString(),
  waiting: WhatsAppHolder.isWaiting(row),
);
