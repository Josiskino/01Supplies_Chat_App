import '../../../core/utils/chat_date_formatter.dart';
import '../../../core/utils/chat_formatting.dart';
import '../../../core/utils/chat_contact_message.dart';
import '../../../core/utils/chat_location_message.dart';
import '../../../core/whatsapp/whatsapp_repository.dart';
import '../../../core/whatsapp/whatsapp_store.dart';
import '../../../domain/entity/auth/user_entity.dart';
import '../../../domain/entity/auth/user_role.dart';
import '../../../domain/entity/messaging/message_attachment_entity.dart';
import '../../../domain/entity/messaging/message_entity.dart';
import '../../shared/models/conversation_view_data.dart';

/// Name of a customer, or their number written as people read it.
String whatsAppName(String name) {
  if (RegExp(r'^228[0-9]{8}$').hasMatch(name)) {
    return '+228 ${name.substring(3).replaceAllMapped(RegExp(r".."), (m) => "${m[0]} ").trim()}';
  }
  if (RegExp(r'^1[0-9]{10}$').hasMatch(name)) {
    return '+1 ${name.substring(1, 4)} ${name.substring(4, 7)} ${name.substring(7)}';
  }
  return RegExp(r'^[0-9]{8,15}$').hasMatch(name) ? '+$name' : name;
}

DateTime? whatsAppDate(Object? raw) =>
    DateTime.tryParse(raw?.toString() ?? '')?.toLocal();

/// Projects the messages of a WhatsApp conversation into the 01 Chat thread:
/// same bubbles, same files, same voice notes, same location cards.
class WhatsAppMessageView {
  WhatsAppMessageView({
    required this.repository,
    required this.thread,
    required this.customer,
    this.me,
  }) : _rows = repository.thread(thread)?.items ?? const [] {
    // Newest first: the first reaction met from each side is the current one.
    final seen = <(Object?, Object?)>{};
    for (final row in _rows) {
      final reaction = row['reaction'];
      if (reaction is! Map || row['local'] == 'failed') continue;
      final target = reaction['to'];
      if (target is! String || !seen.add((target, row['direction']))) continue;
      final emoji = reaction['emoji']?.toString() ?? '';
      if (emoji.isEmpty) continue;
      _reactions.putIfAbsent(target, () => {}).add(emoji);
      if (row['direction'] == 'outbound') _mine[target] = emoji;
    }
  }

  final WhatsAppRepository repository;
  final String thread;
  final String customer;

  /// The agent signed in here, as their colleagues read them.
  final String? me;
  final List<WhatsAppRow> _rows;
  final _reactions = <String, Set<String>>{};
  final _mine = <String, String>{};

  /// Reactions show on the message they answer, not as messages.
  late final List<WhatsAppRow> rows = [
    for (final row in _rows)
      if (row['type'] != 'reaction') row,
  ];

  /// The author of [id] as a reply to it quotes them.
  String? authorOf(String id) {
    final row = _rows.where((row) => row['id'] == id).firstOrNull;
    return row == null ? null : _author(row);
  }

  String? reactionFromTeam(String message) => _mine[message];

  /// How the automatic answers of Wattisend are signed.
  static const assistantName = 'IA Wattisend';

  /// Someone of the team Wattisend cannot name: they wrote on the phone of the
  /// line, or left.
  static const teamName = 'Équipe';

  static bool _isMine(WhatsAppRow row) =>
      row['local'] != null || (row['sender'] as Map?)?['mine'] == true;

  /// Who signs a message, above its bubble.
  String _signature(WhatsAppRow row) {
    if (row['direction'] == 'inbound') return customer;
    if (isAssistant(row)) return assistantName;
    if (_isMine(row)) return me ?? 'Vous';
    final name = (row['sender'] as Map?)?['name']?.toString().trim() ?? '';
    return name.isEmpty ? teamName : name;
  }

  /// The same person, seen from here: in quotes and in the search.
  String _author(WhatsAppRow row) => _isMine(row) ? 'Vous' : _signature(row);

  static bool isAssistant(WhatsAppRow row) => row['author'] == 'ai';

  static bool isDeleted(WhatsAppRow row) => row['type'] == 'revoked';

  /// Something 01 Chat can send again.
  static bool canForward(WhatsAppRow row) =>
      row['local'] == null &&
      !isDeleted(row) &&
      (isMedia(row)
          ? !_isLost(row)
          : row['location'] is Map ||
                row['contacts'] is List ||
                (row['text']?.toString().trim() ?? '').isNotEmpty);

  static bool isMedia(WhatsAppRow row) => row['media'] is Map;

  ChatMessageData message(WhatsAppRow row) {
    final id = row['id'] as String;
    final inbound = row['direction'] == 'inbound';
    final at = whatsAppDate(row['at']);
    final type = row['type'];
    final file = repository.file(id);
    final media = row['media'] as Map?;
    final original = row['reply_to'] == null
        ? null
        : _rows.where((other) => other['id'] == row['reply_to']).firstOrNull;
    return ChatMessageData(
      id: id,
      // The assistant and each colleague are authors of their own, on the same
      // side.
      senderId: inbound
          ? 'customer'
          : isAssistant(row)
          ? 'ai'
          : _isMine(row)
          ? 'me'
          : 'team:${(row['sender'] as Map?)?['id'] ?? ''}',
      isMine: !inbound,
      senderName: _signature(row),
      edited: row['edited_at'] != null,
      sentAt: at,
      timeLabel: at == null ? '' : ChatDateFormatter.timeLabel(at),
      text: _text(row),
      reaction: _reactions[id]?.join(),
      choices: _choices(row),
      isSticker: media != null && type == 'sticker',
      replyTo: original == null
          ? null
          : ChatReplyPreview(
              messageId: original['id'] as String,
              author: _author(original),
              text: summary(original),
              isVoice: _isVoice(original),
            ),
      attachments: [
        // A picture that is not here yet keeps its place in the thread.
        if (media != null && (type == 'image' || type == 'sticker'))
          file ?? '/whatsapp/$id',
      ],
      documents: [
        if (media != null && (type == 'document' || type == 'video'))
          ChatDocumentData(
            name: _fileName(row),
            source: file ?? 'https://wattisend.invalid/$id',
            sizeBytes: media['size'] as int?,
            mimeType: media['mime_type'] as String?,
            isVideo: type == 'video',
            unavailable: _isLost(row),
          ),
      ],
      voice: media != null && _isVoice(row)
          ? VoiceNoteData(
              duration: Duration.zero,
              waveform: flatWaveform,
              source: file ?? 'https://wattisend.invalid/$id',
            )
          : null,
      status: switch (row['local']) {
        'sending' => MessageStatus.sending,
        'failed' => MessageStatus.failed,
        _ => switch (row['status']) {
          'read' => MessageStatus.read,
          'delivered' => MessageStatus.delivered,
          'failed' => MessageStatus.failed,
          // Wattisend has it: one tick, whatever WhatsApp still has to do.
          _ => MessageStatus.sent,
        },
      },
    );
  }

  /// The buttons, link or list the customer has under this message.
  static ChatChoices? _choices(WhatsAppRow row) {
    final data = row['interactive'];
    if (data is! Map) return null;
    String? text(Object? value) =>
        value is String && value.trim().isNotEmpty ? value : null;
    final button = text(data['button']);
    final products = data['products'] as int? ?? 0;
    final uri = Uri.tryParse(text(data['url']) ?? '');
    final actions = switch (data['kind']) {
      'list' => [ChatChoice(ChatChoiceKind.list, button ?? 'Voir les choix')],
      'cta_url' => [
        ChatChoice(
          ChatChoiceKind.link,
          button ?? 'Ouvrir le lien',
          uri: uri != null && uri.hasScheme ? uri : null,
        ),
      ],
      'location_request' => const [
        ChatChoice(ChatChoiceKind.location, 'Envoyer la localisation'),
      ],
      'flow' => [ChatChoice(ChatChoiceKind.form, button ?? 'Formulaire')],
      'catalog_message' => const [
        ChatChoice(ChatChoiceKind.catalog, 'Voir le catalogue'),
      ],
      'product' || 'product_list' => [
        ChatChoice(
          ChatChoiceKind.catalog,
          products > 1 ? 'Voir les $products articles' : 'Voir l’article',
        ),
      ],
      _ => [
        for (final title in (data['buttons'] as List? ?? const []))
          if (text(title) case final label?)
            ChatChoice(ChatChoiceKind.reply, label),
      ],
    };
    if (actions.isEmpty) return null;
    return ChatChoices(
      actions: actions,
      header: text(data['header']),
      footer: text(data['footer']),
      sections: [
        for (final section
            in (data['sections'] as List? ?? const [])
                .whereType<Map<dynamic, dynamic>>())
          (
            title: text(section['title']),
            rows: [
              for (final line
                  in (section['rows'] as List? ?? const [])
                      .whereType<Map<dynamic, dynamic>>())
                (
                  title: text(line['title']) ?? '',
                  description: text(line['description']),
                ),
            ],
          ),
      ],
    );
  }

  static bool _isVoice(WhatsAppRow row) =>
      row['type'] == 'voice' || row['type'] == 'audio';

  /// WhatsApp only keeps a file for a while: past it, it will not come back.
  static bool _isLost(WhatsAppRow row) {
    final at = whatsAppDate(row['at']);
    return (row['media'] as Map)['ready'] != true &&
        (at == null || DateTime.now().difference(at).inMinutes > 10);
  }

  static String _fileName(WhatsAppRow row) {
    final media = row['media'] as Map?;
    final name = (media?['filename'] ?? row['filename'])?.toString().trim();
    if (name != null && name.isNotEmpty) return name;
    return row['type'] == 'video' ? 'Vidéo.mp4' : 'Document';
  }

  static String _text(WhatsAppRow row) {
    final text = (row['text'] as String?)?.trim() ?? '';
    final location = row['location'];
    if (location is Map) {
      final latitude = location['latitude'];
      final longitude = location['longitude'];
      if (latitude is num && longitude is num) {
        return ChatLocation(
          latitude: latitude.toDouble(),
          longitude: longitude.toDouble(),
          address: location['label'] as String?,
        ).encode();
      }
    }
    final contacts = row['contacts'];
    if (contacts is List && contacts.isNotEmpty) {
      return [
        for (final contact in contacts.whereType<Map<dynamic, dynamic>>())
          [
            '${ChatContact.marker} ${contact['name'] ?? ''}'.trim(),
            for (final phone in contact['phones'] as List? ?? const [])
              whatsAppName(phone.toString()),
          ].join('\n'),
      ].join('\n\n');
    }
    if (text.isNotEmpty || isMedia(row)) return text;
    if (row['order'] case final Map<dynamic, dynamic> order) {
      final units = order['units'];
      final currency = order['currency'] == 'XOF'
          ? 'F CFA'
          : order['currency'] ?? '';
      return [
        '🛒 Commande · $units article${units == 1 ? '' : 's'}',
        if (order['total'] != null) 'Total : ${order['total']} $currency',
      ].join('\n');
    }
    return switch (row['type']) {
      'image' => 'Photo',
      'sticker' => 'Sticker',
      'video' => 'Vidéo',
      'voice' || 'audio' => 'Message audio',
      'document' => 'Document',
      'location' => 'Position',
      'template' => 'Modèle de message',
      'revoked' => 'Message supprimé',
      _ => 'Message non pris en charge',
    };
  }

  /// One line that names a message: quotes, forwards, previews.
  static String summary(WhatsAppRow row) {
    final location = row['location'];
    if (location is Map) return '${ChatLocation.marker} ${ChatLocation.label}';
    if (chatCardLabel(_text(row)) case final label?) return label;
    final text = _text(row).trim().replaceAll(RegExp(r'\s+'), ' ');
    if (text.isNotEmpty) return ChatFormatting.plain(text);
    return switch (row['type']) {
      'video' => 'Vidéo',
      'voice' || 'audio' => 'Note vocale',
      'document' => _fileName(row),
      'sticker' => 'Sticker',
      _ => 'Photo',
    };
  }

  /// The messages as the search and the shared media read them, from the
  /// oldest. A sticker is neither searched nor shown as a shared picture.
  List<MessageEntity> history() => [
    for (final row in rows.reversed)
      if (row['local'] == null && !isDeleted(row) && row['type'] != 'sticker')
        entity(
          row,
          path: repository.file(row['id'] as String),
          sender: _user(_author(row)),
        ),
  ];

  static UserEntity _user(String name) => UserEntity(
    id: name,
    email: '',
    firstName: name,
    lastName: '',
    role: UserRole.client,
  );

  /// The message as 01 Chat forwards it, with its file on the device.
  ///
  /// Without [path], the file is only described: the thread fetches it.
  MessageEntity entity(WhatsAppRow row, {String? path, UserEntity? sender}) =>
      MessageEntity(
        id: row['id'] as String,
        conversationId: 'wa:$thread',
        senderId: row['direction'] == 'inbound' ? 'customer' : 'team',
        sender: sender,
        content: !isMedia(row) || _text(row).isNotEmpty
            ? _text(row)
            : sender == null
            ? _fileName(row)
            : summary(row),
        type: !isMedia(row)
            ? MessageType.text
            : switch (row['type']) {
                'image' || 'sticker' => MessageType.image,
                'voice' || 'audio' => MessageType.audio,
                _ => MessageType.file,
              },
        delivery: MessageDelivery.sent,
        sentAt: whatsAppDate(row['at']) ?? DateTime.now(),
        attachmentDetails: [
          if (isMedia(row))
            MessageAttachmentEntity(
              url: path ?? '/whatsapp/${row['id']}',
              fileType: switch (row['type']) {
                'image' || 'sticker' => 'image',
                'voice' || 'audio' => 'audio',
                'video' => 'video',
                _ => 'document',
              },
              name: switch (row['type']) {
                'document' || 'video' => _fileName(row),
                _ => path?.split('/').last,
              },
              mimeType: (row['media'] as Map?)?['mime_type'] as String?,
            ),
        ],
      );
}
