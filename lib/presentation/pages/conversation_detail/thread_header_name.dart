import '../../../domain/entity/messaging/conversation_list_entry.dart';
import '../../../domain/entity/messaging/message_entity.dart';

/// Labels that stand for "name unknown", never for a person.
const Set<String> genericThreadNames = {'Conversation', 'Demande de support'};

bool _named(String? value) {
  final text = value?.trim() ?? '';
  return text.isNotEmpty && !genericThreadNames.contains(text);
}

/// Name shown at the head of a thread.
///
/// A thread opened from a notification receives no name (the push payload
/// is not trusted for it), and a row built from a profile-less participant
/// is called "Conversation": the header then read "Conversation" with a "C"
/// avatar. The name passed by the opening screen ([contactName]) wins when
/// it is a real name, then the inbox [entry] of the thread, then the author
/// of an incoming message, before falling back to the generic label.
String resolveThreadHeaderName({
  String? contactName,
  ConversationListEntry? entry,
  Iterable<MessageEntity> messages = const [],
  String? me,
}) {
  if (_named(contactName)) return contactName!.trim();
  if (_named(entry?.title)) return entry!.title.trim();
  for (final message in messages) {
    if (message.type == MessageType.system) continue;
    if (me != null && message.senderId == me) continue;
    final author = message.authorName.trim();
    if (author.isNotEmpty) return author;
  }
  final fallback = contactName?.trim() ?? entry?.title.trim() ?? '';
  return fallback.isEmpty ? 'Conversation' : fallback;
}
