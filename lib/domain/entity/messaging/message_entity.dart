import '../auth/user_entity.dart';
import 'message_attachment_entity.dart';

/// Nature du contenu d'un message.
enum MessageType {
  text('text'),
  image('image'),
  file('file'),
  audio('audio'),
  system('system');

  const MessageType(this.wireName);
  final String wireName;

  static MessageType fromWire(String? v) =>
      values.firstWhere((t) => t.wireName == v, orElse: () => MessageType.text);
}

/// Avancement d'un message vers son destinataire.
enum MessageDelivery {
  sent('sent'),
  delivered('delivered'),
  read('read');

  const MessageDelivery(this.wireName);
  final String wireName;

  static MessageDelivery fromWire(String? v) => values.firstWhere(
    (s) => s.wireName == v,
    // Un état inconnu est traité comme « envoyé » : c'est le plus prudent, il
    // ne promet ni distribution ni lecture.
    orElse: () => MessageDelivery.sent,
  );
}

class MessageReceipt {
  const MessageReceipt({required this.userId, this.deliveredAt, this.readAt});
  final String userId;
  final DateTime? deliveredAt;
  final DateTime? readAt;
}

/// Un message du fil.
class MessageEntity {
  const MessageEntity({
    required this.id,
    required this.conversationId,
    required this.senderId,
    required this.content,
    required this.type,
    required this.delivery,
    required this.sentAt,
    this.sender,
    this.receipts = const [],
    this.replyToId,
    this.replyToContent,
    this.replyToAuthor,
    this.attachments = const [],
    this.attachmentMediaIds = const [],
    this.attachmentDetails = const [],
    this.reaction,
    this.isPending = false,
    this.isFailed = false,
    this.isDeleted = false,
    this.editedAt,
    this.deletedAt,
  });

  final String id;
  final String conversationId;
  final String senderId;
  final String content;
  final MessageType type;
  final MessageDelivery delivery;
  final DateTime sentAt;
  final List<MessageReceipt> receipts;

  /// L'auteur, quand l'API le peuple.
  final UserEntity? sender;

  final String? replyToId;
  final String? replyToContent;
  final String? replyToAuthor;

  /// URL des pièces jointes, dans l'ordre d'envoi.
  final List<String> attachments;

  /// Stable media IDs used to renew private attachment URLs on demand.
  final List<String> attachmentMediaIds;

  /// Per-file metadata (name, size, MIME type), in the same order as the
  /// server lists them. May be empty for older payloads that only carry URLs.
  final List<MessageAttachmentEntity> attachmentDetails;

  /// Première réaction posée, celle que la bulle affiche.
  final String? reaction;

  /// Message affiché avant d'exister côté serveur, le temps du téléversement.
  ///
  /// Un booléen plutôt qu'un identifiant à préfixe : reconnaître un état à la
  /// forme d'une chaîne casse dès que le serveur change ses identifiants.
  final bool isPending;
  final bool isFailed;
  final bool isDeleted;

  /// When its author last changed the text.
  final DateTime? editedAt;
  final DateTime? deletedAt;

  MessageEntity copyWith({
    MessageDelivery? delivery,
    UserEntity? sender,
    String? replyToContent,
    String? replyToAuthor,
    bool? isPending,
    bool? isFailed,
  }) => MessageEntity(
    id: id,
    conversationId: conversationId,
    senderId: senderId,
    content: content,
    type: type,
    delivery: delivery ?? this.delivery,
    sentAt: sentAt,
    sender: sender ?? this.sender,
    receipts: receipts,
    replyToId: replyToId,
    replyToContent: replyToContent ?? this.replyToContent,
    replyToAuthor: replyToAuthor ?? this.replyToAuthor,
    attachments: attachments,
    attachmentMediaIds: attachmentMediaIds,
    attachmentDetails: attachmentDetails,
    reaction: reaction,
    isPending: isPending ?? this.isPending,
    isFailed: isFailed ?? this.isFailed,
    isDeleted: isDeleted,
    editedAt: editedAt,
    deletedAt: deletedAt,
  );

  /// The deleted record retains its place in the thread without the payload.
  MessageEntity asDeleted({DateTime? at}) => MessageEntity(
    id: id,
    conversationId: conversationId,
    senderId: senderId,
    content: '',
    type: MessageType.text,
    delivery: delivery,
    sentAt: sentAt,
    sender: sender,
    isDeleted: true,
    deletedAt: at ?? deletedAt,
  );

  bool get hasAttachments => attachments.isNotEmpty;

  /// Un message émis par le compte connecté.
  ///
  /// Comparé à l'identifiant plutôt qu'au nom : plusieurs admins peuvent
  /// répondre dans le même fil, et deux homonymes ne sont pas impossibles.
  bool isMine(String? currentUserId) =>
      currentUserId != null && senderId == currentUserId;

  String get authorName => sender?.displayName ?? '';
}
