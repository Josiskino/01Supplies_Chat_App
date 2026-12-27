import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers/messaging/message_provider.dart';
import '../../core/whatsapp/whatsapp_changes.dart';
import '../../core/whatsapp/whatsapp_repository.dart';
import '../../domain/entity/messaging/conversation_list_entry.dart';
import '../../domain/entity/messaging/message_entity.dart';
import '../pages/whatsapp/whatsapp_message_view.dart';

/// The messages loaded for a thread, from the oldest, whether it lives in
/// 01 Chat or in WhatsApp. Null while there is nothing to read.
final threadHistoryProvider = Provider.autoDispose
    .family<List<MessageEntity>?, String>((ref, id) {
      final thread = _whatsApp(id);
      if (thread == null) {
        final state = ref.watch(threadProvider(id)).value;
        return state is ThreadMessages ? state.messages : null;
      }
      ref.watch(whatsAppChangesProvider);
      final repository = ref.watch(whatsAppRepositoryProvider);
      if (repository?.thread(thread) == null) return null;
      return WhatsAppMessageView(
        repository: repository!,
        thread: thread,
        customer: whatsAppName(
          repository.conversation(thread)?['name']?.toString() ?? 'WhatsApp',
        ),
      ).history();
    });

String? _whatsApp(String id) =>
    id.startsWith(ConversationListEntry.whatsAppPrefix)
    ? id.substring(ConversationListEntry.whatsAppPrefix.length)
    : null;

bool hasOlderMessages(WidgetRef ref, String id) {
  final thread = _whatsApp(id);
  return thread == null
      ? ref.read(threadProvider(id).notifier).hasMore
      : ref.read(whatsAppRepositoryProvider)?.thread(thread)?.next != null;
}

Future<void> readOlderMessages(WidgetRef ref, String id) async {
  final thread = _whatsApp(id);
  if (thread == null) {
    await ref.read(threadProvider(id).notifier).loadOlder();
  } else {
    await ref.read(whatsAppRepositoryProvider)?.older(thread);
  }
}
