import '../../../domain/entity/messaging/message_attachment_entity.dart';
import '../../../domain/entity/messaging/message_entity.dart';
import '../auth/user_model.dart';

/// Représentation JSON d'un message.
class MessageModel {
  const MessageModel({
    required this.id,
    required this.conversationId,
    required this.senderId,
    required this.content,
    required this.type,
    required this.status,
    required this.createdAt,
    this.sender,
    this.receipts = const [],
    this.replyTo,
    this.replyToMessage,
    this.attachments = const [],
    this.attachmentMediaIds = const [],
    this.attachmentDetails = const [],
    this.reactions = const [],
    this.isDeleted = false,
    this.editedAt,
    this.deletedAt,
  });

  final String id;
  final String conversationId;
  final String senderId;
  final String content;
  final String type;
  final String status;
  final String createdAt;
  final UserModel? sender;
  final List<MessageReceipt> receipts;
  final String? replyTo;
  final Map<String, dynamic>? replyToMessage;
  final List<String> attachments;
  final List<String> attachmentMediaIds;
  final List<MessageAttachmentEntity> attachmentDetails;
  final List<Map<String, dynamic>> reactions;
  final bool isDeleted;
  final DateTime? editedAt;
  final DateTime? deletedAt;

  factory MessageModel.fromJson(Map<String, dynamic> json) {
    final metadata = json['metadata'];
    final details = metadata is Map ? metadata : const <Object?, Object?>{};
    final deletedFor = details['deletedFor'];
    final deleted =
        json['isDeleted'] == true ||
        (deletedFor is List && deletedFor.isNotEmpty);
    // The first of these the server knows. A deletion is not dated yet: the
    // last change of the message is the closest to it.
    DateTime? moment(List<Object?> values) => values
        .map((value) => DateTime.tryParse(value?.toString() ?? ''))
        .nonNulls
        .firstOrNull
        ?.toLocal();
    final rawSender = (json['sender'] as Map?)?.cast<String, dynamic>();
    return MessageModel(
      id: (json['id'] ?? json['_id'] ?? json['messageId'] ?? '').toString(),
      conversationId: (json['conversationId'] ?? '').toString(),
      // `senderId` peut arriver à plat ou n'exister que dans l'objet `sender`.
      senderId: (json['senderId'] ?? rawSender?['id'] ?? '').toString(),
      content: (json['content'] ?? '').toString(),
      type: (json['type'] ?? 'text').toString(),
      status: (json['status'] ?? 'sent').toString(),
      createdAt: (json['createdAt'] ?? '').toString(),
      receipts: [
        if (json['receipts'] case final List items)
          for (final item in items.whereType<Map>())
            if (item['userId'] is String && item['userId'] != '')
              MessageReceipt(
                userId: item['userId'] as String,
                deliveredAt: DateTime.tryParse(
                  item['deliveredAt'].toString(),
                )?.toLocal(),
                readAt: DateTime.tryParse(item['readAt'].toString())?.toLocal(),
              ),
      ],
      sender: rawSender == null ? null : UserModel.fromJson(rawSender),
      replyTo: (json['replyTo'] ?? json['replyToId'])?.toString(),
      replyToMessage: (json['replyToMessage'] as Map?)?.cast<String, dynamic>(),
      attachments: _parseAttachments(json),
      attachmentMediaIds: _parseAttachmentMediaIds(json),
      attachmentDetails: parseAttachmentDetails(json),
      isDeleted: deleted,
      editedAt:
          !deleted && (details['isEdited'] == true || json['editedAt'] != null)
          ? moment([
              json['editedAt'],
              details['editedAt'],
              json['updatedAt'],
              json['createdAt'],
            ])
          : null,
      deletedAt: deleted
          ? moment([json['deletedAt'], details['deletedAt'], json['updatedAt']])
          : null,
      reactions:
          (json['reactions'] as List?)
              ?.whereType<Map>()
              .map((e) => e.cast<String, dynamic>())
              .toList() ??
          const [],
    );
  }

  static Map<String, Object?> toSnapshot(MessageEntity message) {
    final sender = message.sender;
    return {
      'id': message.id,
      'conversationId': message.conversationId,
      'senderId': message.senderId,
      'content': message.content,
      if (message.isDeleted) 'isDeleted': true,
      if (message.deletedAt case final at?)
        'deletedAt': at.toUtc().toIso8601String(),
      if (message.editedAt case final at?)
        'editedAt': at.toUtc().toIso8601String(),
      'type': message.type.wireName,
      'status': message.delivery.wireName,
      if (message.receipts.isNotEmpty)
        'receipts': [
          for (final receipt in message.receipts)
            {
              'userId': receipt.userId,
              'deliveredAt': receipt.deliveredAt?.toUtc().toIso8601String(),
              'readAt': receipt.readAt?.toUtc().toIso8601String(),
            },
        ],
      'createdAt': message.sentAt.toUtc().toIso8601String(),
      if (sender != null)
        'sender': {
          'id': sender.id,
          'email': sender.email,
          'firstName': sender.firstName,
          'lastName': sender.lastName,
          // Every role, primary first: a driver who was a client must still
          // read as a driver from the local cache.
          'role': sender.role == null || sender.roles.isEmpty
              ? sender.role?.wireName
              : [for (final role in sender.roles) role.wireName],
          'avatar': sender.avatarUrl,
        },
      'replyTo': message.replyToId,
      if (message.replyToContent != null || message.replyToAuthor != null)
        'replyToMessage': {
          'content': message.replyToContent,
          if (message.replyToAuthor != null)
            'sender': {'firstName': message.replyToAuthor},
        },
      'attachments': message.attachments,
      'attachmentMediaIds': message.attachmentMediaIds,
      'attachmentMedia': [
        for (final attachment in message.attachmentDetails)
          {
            'id': attachment.mediaId,
            'url': attachment.url,
            'originalName': attachment.name,
            'size': attachment.size,
            'mimeType': attachment.mimeType,
            'fileType': attachment.fileType,
            'unavailable': attachment.unavailable,
          },
      ],
      if (message.reaction != null)
        'reactions': [
          {'emoji': message.reaction},
        ],
    };
  }

  /// Les pièces jointes arrivent soit en URL brutes, soit en objets média.
  ///
  /// Le serveur renseigne **les deux** champs avec les mêmes fichiers :
  /// `attachments` et `attachmentMedia` portent des URL identiques. Sans
  /// déduplication, une photo envoyée seule s'affichait en pile de deux, avec
  /// un compteur annonçant « 2 photos » pour une seule image.
  static List<String> _parseAttachments(Map<String, dynamic> json) {
    final urls = <String>{};
    for (final key in ['attachments', 'attachmentMedia']) {
      final raw = json[key];
      if (raw is! List) continue;
      for (final e in raw) {
        if (e is String && e.isNotEmpty) {
          urls.add(e);
        } else if (e is Map) {
          final u = e['url'] ?? e['secureUrl'] ?? e['path'];
          if (u is String && u.isNotEmpty) urls.add(u);
        }
      }
    }
    return urls.toList();
  }

  /// Merges `attachmentMedia` (resolved media assets) and the legacy
  /// `attachments` objects into one description per file.
  ///
  /// Without this metadata every attachment was treated as a photo: a PDF was
  /// handed to the image decoder, rendered as a broken thumbnail, and its tap
  /// opened the photo viewer instead of the document.
  static List<MessageAttachmentEntity> parseAttachmentDetails(
    Map<String, dynamic> json,
  ) {
    final byUrl = <String, MessageAttachmentEntity>{};
    final unavailable = <MessageAttachmentEntity>[];

    int? asInt(Object? value) => switch (value) {
      num() => value.toInt(),
      String() => int.tryParse(value),
      _ => null,
    };
    String? asText(Object? value) {
      final text = value?.toString().trim() ?? '';
      return text.isEmpty ? null : text;
    }

    // The server fills a missing legacy `name` with the media id: an id is
    // not a file name, the URL file name reads better.
    String? legacyName(Map item, String? mediaId) {
      final name = asText(item['name'] ?? item['originalName']);
      final id = mediaId ?? asText(item['id'] ?? item['_id']);
      return name != null && name == id ? null : name;
    }

    final media = json['attachmentMedia'];
    if (media is List) {
      for (final item in media.whereType<Map>()) {
        final id = asText(item['id'] ?? item['_id'] ?? item['mediaId']);
        if (item['unavailable'] == true) {
          unavailable.add(
            MessageAttachmentEntity(
              url: '',
              mediaId: id,
              mimeType: asText(item['mimeType']),
              fileType: asText(item['fileType']),
              unavailable: true,
            ),
          );
          continue;
        }
        final url = asText(item['url'] ?? item['secureUrl'] ?? item['path']);
        if (url == null) continue;
        byUrl[url] = MessageAttachmentEntity(
          url: url,
          mediaId: id,
          name: asText(item['originalName'] ?? item['name']),
          size: asInt(item['size']),
          mimeType: asText(item['mimeType']),
          fileType: asText(item['fileType']),
        );
      }
    }

    final legacy = json['attachments'];
    if (legacy is List) {
      for (final item in legacy) {
        if (item is String && item.isNotEmpty) {
          byUrl.putIfAbsent(item, () => MessageAttachmentEntity(url: item));
        } else if (item is Map) {
          final url = asText(item['url'] ?? item['secureUrl'] ?? item['path']);
          if (url == null) continue;
          final known = byUrl[url];
          // Legacy `type` holds a MIME type (`application/pdf`).
          final legacyType = asText(item['type'] ?? item['mimeType']);
          byUrl[url] = MessageAttachmentEntity(
            url: url,
            mediaId: known?.mediaId ?? asText(item['id'] ?? item['_id']),
            name: known?.name ?? legacyName(item, known?.mediaId),
            size: known?.size ?? asInt(item['size']),
            mimeType:
                known?.mimeType ??
                (legacyType != null && legacyType.contains('/')
                    ? legacyType
                    : null),
            fileType: known?.fileType,
          );
        }
      }
    }
    return [...byUrl.values, ...unavailable];
  }

  static List<String> _parseAttachmentMediaIds(Map<String, dynamic> json) {
    final ids = <String>{};
    final explicit = json['attachmentMediaIds'];
    if (explicit is List) {
      for (final value in explicit.whereType<String>()) {
        if (value.isNotEmpty) ids.add(value);
      }
    }
    for (final key in ['attachmentMedia', 'attachments']) {
      final media = json[key];
      if (media is! List) continue;
      for (final item in media.whereType<Map>()) {
        final value = item['id'] ?? item['_id'];
        if (value is String && value.isNotEmpty) ids.add(value);
      }
    }
    return ids.toList();
  }

  MessageEntity toEntity() {
    final reply = replyToMessage;
    final replyAuthor = (reply?['sender'] as Map?)?.cast<String, dynamic>();

    final message = MessageEntity(
      id: id,
      conversationId: conversationId,
      senderId: senderId,
      content: content,
      type: MessageType.fromWire(type),
      delivery: MessageDelivery.fromWire(status),
      sentAt: DateTime.tryParse(createdAt)?.toLocal() ?? DateTime.now(),
      sender: sender?.toEntity(),
      receipts: receipts,
      replyToId: replyTo ?? reply?['id']?.toString(),
      replyToContent: reply?['content']?.toString(),
      replyToAuthor: replyAuthor == null
          ? null
          : UserModel.fromJson(replyAuthor).toEntity().displayName,
      attachments: attachments,
      attachmentMediaIds: attachmentMediaIds,
      attachmentDetails: attachmentDetails,
      // Une seule réaction est affichée par la bulle : la première posée.
      reaction: reactions.isEmpty ? null : reactions.first['emoji']?.toString(),
      editedAt: editedAt,
      deletedAt: deletedAt,
    );
    return isDeleted ? message.asDeleted() : message;
  }
}
