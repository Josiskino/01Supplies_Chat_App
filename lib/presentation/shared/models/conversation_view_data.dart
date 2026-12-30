import '../../../core/utils/demo_data.dart';
import 'package:flutter/widgets.dart';

import '../../../domain/entity/auth/user_entity.dart';
import '../../../domain/entity/auth/user_role.dart';
import '../../../core/utils/chat_date_formatter.dart';
import '../../../core/utils/chat_contact_message.dart';
import '../../../core/utils/chat_location_message.dart';
import '../../../domain/entity/messaging/message_attachment_entity.dart';
import '../../../domain/entity/messaging/message_entity.dart';
import '../../../domain/entity/messaging/conversation_list_entry.dart';

/// Modèles de **présentation** de l'espace de travail desktop.
///
/// Volontairement séparés des entités du domaine, qui n'existent pas encore : les
/// widgets desktop prennent ces types en paramètre, si bien que brancher la
/// feature messagerie consistera à mapper `ConversationEntity` vers
/// [ConversationListItemData] sans toucher à l'interface.
///
/// C'est aussi ce qui permet à la maquette statique de vivre dans un fichier de
/// fixtures au lieu d'être codée dans les widgets.

/// Statut de présence d'un interlocuteur.
enum PresenceStatus {
  online,
  away,
  offline;

  bool get isVisible => this != offline;
}

/// Ownership of the support request behind a conversation row.
enum InboxTicketState {
  /// Direct conversation: there is no request to own.
  none,

  /// Waiting in the shared queue: nobody has claimed it.
  unclaimed,

  /// Claimed by the signed-in agent.
  mine,

  /// Claimed by another agent.
  assigned,
}

/// Une entrée de la liste des conversations (colonne 3).
class ConversationListItemData {
  const ConversationListItemData({
    required this.id,
    required this.name,
    required this.preview,
    required this.timeLabel,
    this.avatarUrl,
    this.kindLabel,
    this.peerRole,
    this.presence = PresenceStatus.offline,
    this.hasUnread = false,
    this.unreadCount = 0,
    this.isStarred = false,
    this.isMissedCall = false,
    this.orderNumber,
    this.ticketState = InboxTicketState.none,
    this.assigneeName,
    this.whatsapp = false,
    this.waitingSince,
  });

  /// When the customer last wrote, while nobody answers them.
  final DateTime? waitingSince;

  /// The conversation comes from WhatsApp, through Wattisend.
  final bool whatsapp;

  final String id;
  final String name;

  /// Aperçu du dernier message, préfixé de son auteur (« Vous : … »).
  final String preview;

  /// Heure ou date déjà formatée. Le formatage relève de la couche appelante.
  final String timeLabel;

  final String? avatarUrl;
  final String? kindLabel;
  final UserRole? peerRole;
  final PresenceStatus presence;
  final bool hasUnread;
  final int unreadCount;
  final bool isStarred;

  /// Un appel manqué s'affiche avec une icône dédiée à la place de l'aperçu.
  final bool isMissedCall;

  /// Linked order reference. It is not part of the contact name.
  final String? orderNumber;

  /// Who owns the support request, rendered as a discreet pill.
  final InboxTicketState ticketState;

  /// Agent holding the request when [ticketState] is
  /// [InboxTicketState.assigned]; `null` when the API did not name them.
  final String? assigneeName;

  /// Projette une entrée de la liste — demande de support ou conversation
  /// directe — dans une ligne affichable.
  factory ConversationListItemData.fromEntry(
    ConversationListEntry entry, {
    required String timeLabel,
    bool showPeerRole = false,
    String? currentUserId,
  }) {
    final isSupport = entry.isSupport || entry.ticketId != null;
    final assignee = entry.assigneeId;
    return ConversationListItemData(
      // L'identifiant de **conversation**, pas celui du ticket : c'est lui qui
      // ouvre le fil et sert de canal temps réel.
      id: entry.conversationId,
      peerRole: entry.peerRole,
      whatsapp: entry.isWhatsApp,
      waitingSince: entry.waiting ? entry.date : null,
      kindLabel: entry.isWhatsApp
          ? 'WhatsApp'
          : showPeerRole
          ? entry.peerRoleLabel
          : [
              isSupport ? 'Support' : 'Direct',
              // Written to support without an order: agents must not look
              // for one.
              if (isSupport && entry.isGeneralSupport) 'Hors commande',
              if (entry.peerRoleLabel != null) entry.peerRoleLabel!,
            ].join(' · '),
      name: entry.title,
      preview: entry.preview,
      timeLabel: timeLabel,
      avatarUrl: entry.avatarUrl,
      unreadCount: entry.unreadCount,
      hasUnread: entry.unreadCount > 0,
      // L'étoile marque les demandes que personne n'a encore prises : c'est
      // l'information qui décide de l'action dans une file partagée.
      isStarred: entry.isUnclaimed,
      orderNumber: entry.orderNumber,
      ticketState: entry.isWhatsApp
          ? (currentUserId != null && assignee == currentUserId
                ? InboxTicketState.mine
                : InboxTicketState.none)
          : !isSupport
          ? InboxTicketState.none
          : entry.isUnclaimed
          ? InboxTicketState.unclaimed
          : assignee == null || assignee.isEmpty
          // A closed or resolved request without an owner: nothing to act on.
          ? InboxTicketState.none
          : currentUserId != null && assignee == currentUserId
          ? InboxTicketState.mine
          : InboxTicketState.assigned,
      assigneeName: entry.assigneeName,
    );
  }
}

/// Tracé neutre d'une note vocale dont l'API ne donne pas la forme d'onde.
const List<double> flatWaveform = [
  0.35,
  0.5,
  0.65,
  0.45,
  0.7,
  0.55,
  0.4,
  0.6,
  0.75,
  0.5,
  0.45,
  0.65,
  0.55,
  0.7,
  0.4,
  0.6,
  0.5,
  0.35,
  0.55,
  0.45,
];

/// Un message du fil de discussion (colonne 4).
enum ChatChoiceKind { reply, link, list, location, form, catalog }

/// One line at the bottom of a bubble: a button of the message.
class ChatChoice {
  const ChatChoice(this.kind, this.label, {this.uri});

  final ChatChoiceKind kind;
  final String label;

  /// Where a link leads; null for what only the customer can press.
  final Uri? uri;
}

typedef ChatChoiceRow = ({String title, String? description});
typedef ChatChoiceSection = ({String? title, List<ChatChoiceRow> rows});

/// What a WhatsApp message offers the customer under its text.
class ChatChoices {
  const ChatChoices({
    required this.actions,
    this.header,
    this.footer,
    this.sections = const [],
  });

  final List<ChatChoice> actions;
  final String? header;
  final String? footer;

  /// Content of the list a [ChatChoiceKind.list] button opens.
  final List<ChatChoiceSection> sections;
}

class ChatMessageData {
  const ChatMessageData({
    required this.id,
    required this.text,
    required this.timeLabel,
    required this.isMine,
    bool? isOutgoing,
    this.senderId,
    this.sentAt,
    this.senderName,
    this.avatarUrl,
    this.senderRole,
    this.reaction,
    this.replyTo,
    this.voice,
    this.attachments = const [],
    this.documents = const [],
    this.status = MessageStatus.read,
    this.isTyping = false,
    this.edited = false,
    this.choices,
    this.isSticker = false,
  }) : isOutgoing = isOutgoing ?? isMine;

  final String id;
  final String text;
  final String timeLabel;

  /// Propriété du compte connecté, utilisée pour les actions et les statuts.
  final bool isMine;

  /// Côté visuel : toute l’équipe de support répond à droite.
  final bool isOutgoing;
  final String? senderId;

  /// Nom de l'auteur, affiché au-dessus de la première bulle d'une série.
  ///
  /// iOS l'affiche systématiquement en conversation de groupe et le masque sur les
  /// messages consécutifs du même auteur.
  final String? senderName;

  final String? avatarUrl;

  /// Backend role of the author (`client`, `delivery`…), shown in the
  /// profile photo viewer.
  final String? senderRole;

  /// Emoji de réaction affiché sous la bulle.
  final String? reaction;

  /// Acheminement du message. N'a de sens que sur les messages émis.
  final MessageStatus status;

  /// Its author changed the text after sending it.
  final bool edited;

  /// Bulle d'indicateur de saisie, sans texte.
  final bool isTyping;

  /// Its picture is a sticker: shown alone, without a frame.
  final bool isSticker;

  /// Buttons, link or list the message came with.
  final ChatChoices? choices;

  /// Horodatage réel, qui sert au regroupement par jour.
  ///
  /// Distinct de [timeLabel], déjà formaté : un libellé ne permet ni de trier ni
  /// de décider où insérer un séparateur, et « Hier » cesse d'être vrai à
  /// minuit. Nullable le temps que les fixtures migrent.
  final DateTime? sentAt;

  /// Message cité, quand celui-ci est une réponse.
  final ChatReplyPreview? replyTo;

  /// Contenu audio, si le message est une note vocale.
  final VoiceNoteData? voice;

  /// Images joints au message — URL distantes ou chemins locaux.
  ///
  /// La liste porte **toutes** les images, même quand l'aperçu n'en montre que
  /// deux : c'est elle qui alimente la visionneuse plein écran, et le compteur
  /// affiché doit refléter ce qui sera réellement feuilletable.
  final List<String> attachments;

  /// Non-image files (PDF, Office documents, videos…), shown as document
  /// tiles that download and open the file instead of the photo viewer.
  final List<ChatDocumentData> documents;

  bool get isVoice => voice != null;
  bool get hasAttachments => attachments.isNotEmpty;
  bool get hasDocuments => documents.isNotEmpty;

  /// Position shared by this message, rendered as a location card; null for
  /// any other message (media messages never carry one).
  ChatLocation? get location => isVoice || hasAttachments || hasDocuments
      ? null
      : ChatLocation.tryParse(text);

  /// Contact cards shared by this message, empty for any other message.
  List<ChatContact> get contacts => isVoice || hasAttachments || hasDocuments
      ? const []
      : ChatContact.parse(text);

  /// Projette un message de l'API dans le modèle de vue du fil.
  ///
  /// [currentUserId] décide de la propriété du message. Comparé à l'identifiant et non
  /// au nom : plusieurs admins répondent dans le même fil, et deux homonymes
  /// enverraient leurs messages du mauvais côté.
  /// [peerName] n'est lu qu'en mode captures : voir [DemoData]. Il porte le nom
  /// d'exemple de l'interlocuteur, pour que le fil et son en-tête concordent.
  factory ChatMessageData.fromMessage(
    MessageEntity message, {
    required String? currentUserId,
    bool isSupport = false,
    String? peerName,
  }) {
    // Les clients envoient leurs images avec le nom du fichier pour contenu :
    // l'afficher en légende donne « scaled_1002322126.jpg » sous la photo, ce
    // qui n'apprend rien et ressemble à un défaut.
    final isVoice = message.type == MessageType.audio;
    // Older payloads only carry URLs: classify them from their extension.
    final details = message.attachmentDetails.isNotEmpty
        ? message.attachmentDetails
        : [
            for (final url in message.attachments)
              MessageAttachmentEntity(url: url),
          ];
    final images = isVoice
        ? const <String>[]
        : [
            for (final file in details)
              if (file.isImage && !file.unavailable) file.url,
          ];
    final documents = isVoice
        ? const <ChatDocumentData>[]
        : [
            for (final file in details)
              if (!file.isImage) ChatDocumentData.fromAttachment(file),
          ];

    final content = message.content.trim();
    final looksLikeFileName =
        (message.type != MessageType.text || details.isNotEmpty) &&
        (RegExp(
              r'\.(jpe?g|png|gif|webp|heic|mp4|mov|m4a|aac|wav|pdf|docx?|xlsx?|pptx?|csv|txt)$',
              caseSensitive: false,
            ).hasMatch(content) ||
            documents.any((d) => d.name == content));

    final isMine = message.isMine(currentUserId);

    return ChatMessageData(
      id: message.id,
      text: looksLikeFileName ? '' : message.content,
      timeLabel: ChatDateFormatter.timeLabel(message.sentAt),
      isMine: isMine,
      isOutgoing:
          isMine ||
          (isSupport &&
              const {
                UserRole.admin,
                UserRole.support,
                UserRole.superAdmin,
              }.contains(message.sender?.role)),
      senderId: message.senderId,
      sentAt: message.sentAt,
      senderName: DemoData.enabled
          ? (isMine ? null : peerName)
          : (message.authorName.isEmpty ? null : message.authorName),
      avatarUrl: DemoData.enabled ? null : message.sender?.avatarUrl,
      senderRole: message.sender?.contactRole?.wireName,
      reaction: message.reaction,
      edited: message.editedAt != null,
      replyTo: message.replyToId == null
          ? null
          : ChatReplyPreview(
              messageId: message.replyToId!,
              author: DemoData.enabled
                  ? (isMine ? (peerName ?? '') : DemoData.agentName)
                  : (message.replyToAuthor ?? ''),
              // A quoted location or contact reads as its label.
              text:
                  chatCardLabel(message.replyToContent) ??
                  message.replyToContent ??
                  '',
            ),
      attachments: images,
      documents: documents,
      // Une note vocale se reconnaît à son type, pas à sa pièce jointe : un
      // message audio rendu comme du texte n'afficherait qu'une bulle vide.
      //
      // ⚠️ Durée et forme d'onde ne sont pas transmises par l'API : la bulle
      // s'affiche avec un tracé neutre, et la durée réelle apparaîtra à la
      // lecture. Mieux vaut cela qu'un message invisible.
      voice: message.type == MessageType.audio
          ? VoiceNoteData(
              duration: Duration.zero,
              waveform: flatWaveform,
              source: message.attachments.firstOrNull,
            )
          : null,
      status: message.isFailed
          ? MessageStatus.failed
          : message.isPending
          ? MessageStatus.sending
          : switch (message.delivery) {
              MessageDelivery.sent => MessageStatus.sent,
              MessageDelivery.delivered => MessageStatus.delivered,
              MessageDelivery.read => MessageStatus.read,
            },
    );
  }
}

/// A document attached to a message, as the thread displays it.
class ChatDocumentData {
  const ChatDocumentData({
    required this.name,
    required this.source,
    this.mediaId,
    this.sizeBytes,
    this.mimeType,
    this.isVideo = false,
    this.unavailable = false,
  });

  factory ChatDocumentData.fromAttachment(MessageAttachmentEntity file) =>
      ChatDocumentData(
        name: file.displayName,
        source: file.url,
        mediaId: file.mediaId,
        sizeBytes: file.size,
        mimeType: file.mimeType,
        isVideo: file.kind == AttachmentKind.video,
        unavailable: file.unavailable || file.url.isEmpty,
      );

  /// Original file name, as chosen by the sender.
  final String name;

  /// Signed remote URL, or a local path while the file uploads.
  final String source;

  /// Media id used to renew an expired signed URL.
  final String? mediaId;
  final int? sizeBytes;
  final String? mimeType;
  final bool isVideo;

  /// The server cannot serve this file any more.
  final bool unavailable;
}

/// Étapes d'acheminement d'un message émis.
///
/// iOS n'affiche l'état que sous le **dernier** message envoyé, et sous forme de
/// libellé : « Distribué », « Lu », et rien du tout tant que c'est simplement
/// parti. Les coches de WhatsApp répondent à la même question, mais les répéter
/// sur chaque bulle encombre le fil sans rien apprendre — l'état d'un message
/// plus ancien se déduit de celui du dernier.
enum MessageStatus {
  /// Remis à la file d'envoi, pas encore acquitté par le serveur.
  sending,

  /// Accepté par le serveur.
  sent,

  /// Arrivé sur l'appareil du destinataire.
  delivered,

  /// Ouvert par le destinataire.
  read,

  /// L'envoi a échoué — le seul état qui mérite d'être signalé en rouge, et sur
  /// la bulle concernée plutôt que sur la dernière.
  failed,
}

/// Extrait du message auquel on répond, affiché en tête de bulle.
///
/// Une copie figée plutôt qu'une référence vers le message d'origine : celui-ci
/// peut être supprimé ou modifié, et la citation doit rester ce qu'elle était au
/// moment de la réponse — c'est aussi le comportement de WhatsApp.
class ChatReplyPreview {
  const ChatReplyPreview({
    required this.author,
    required this.text,
    this.messageId,
    this.isVoice = false,
  });

  /// Identifiant du message cité, pour pouvoir y remonter d'un tap.
  ///
  /// Nullable : le message d'origine peut avoir été supprimé, et la citation
  /// reste alors affichée mais devient inerte.
  final String? messageId;

  final String author;
  final String text;
  final bool isVoice;
}

/// Note vocale.
class VoiceNoteData {
  const VoiceNoteData({
    required this.duration,
    required this.waveform,
    this.source,
  });

  /// Remote signed URL or an outgoing local temporary recording.
  final String? source;

  final Duration duration;

  /// Amplitudes normalisées entre 0 et 1, une par barre de la forme d'onde.
  ///
  /// Pré-calculées côté données : les recalculer au rendu obligerait à décoder
  /// l'audio pour dessiner une liste, ce qui bloquerait le défilement.
  final List<double> waveform;

  String get durationLabel {
    final m = duration.inMinutes;
    final s = duration.inSeconds % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }
}

/// Séparateur de jour inséré dans le fil.
class ChatDaySeparator {
  const ChatDaySeparator(this.label);

  final String label;
}

/// Entrée du fil : soit un message, soit un séparateur de date.
///
/// Une liste hétérogène typée évite de recalculer les ruptures de jour à chaque
/// rendu, et laisse la couche de données décider où les insérer.
sealed class ChatThreadEntry {
  const ChatThreadEntry();
}

class ChatMessageEntry extends ChatThreadEntry {
  const ChatMessageEntry(this.message);
  final ChatMessageData message;
}

class ChatSeparatorEntry extends ChatThreadEntry {
  const ChatSeparatorEntry(this.separator);
  final ChatDaySeparator separator;
}

/// En-tête du fil et contenu du panneau de profil (colonnes 4 et 5).
class ContactProfileData {
  const ContactProfileData({
    required this.name,
    this.userId,
    required this.role,
    this.avatarUrl,
    this.presence = PresenceStatus.offline,
    this.phone,
    this.email,
    this.location,
    this.memberSince,
    this.website,
  });

  final String name;

  /// Identifiant du compte, nécessaire pour ouvrir une conversation avec lui.
  final String? userId;

  final String role;
  final String? avatarUrl;
  final PresenceStatus presence;
  final String? phone;
  final String? email;
  final String? location;
  final String? memberSince;
  final String? website;

  /// Projette un compte de l'API dans le modèle de vue du répertoire.
  ///
  /// Les champs que l'API ne fournit pas restent nuls plutôt que d'être
  /// approximés : une ville inventée dans une fiche contact se lit comme une
  /// donnée vérifiée.
  factory ContactProfileData.fromUser(UserEntity user) => ContactProfileData(
    name: user.displayName,
    userId: user.id,
    role: user.contactRole?.label ?? '',
    avatarUrl: user.avatarUrl,
    phone: user.phones.isEmpty ? null : user.phones.first,
    email: user.email,
    // La présence n'est pas exposée par l'API : afficher tout le monde comme
    // « hors ligne » serait faux, mais moins trompeur qu'un point vert inventé.
    presence: PresenceStatus.offline,
  );
}

/// Section de la colonne de navigation (colonne 2).
class WorkspaceSectionData {
  const WorkspaceSectionData({
    required this.id,
    required this.icon,
    required this.label,
    this.badgeCount = 0,
    this.badgeLabel,
  });

  final String id;
  final IconData icon;
  final String label;

  /// Compteur numérique (« 32 »). Ignoré si [badgeLabel] est fourni.
  final int badgeCount;

  /// Badge textuel (« New »), prioritaire sur le compteur.
  final String? badgeLabel;
}

/// Contact épinglé dans la section Favoris.
class WorkspaceFavoriteData {
  const WorkspaceFavoriteData({
    required this.name,
    this.avatarUrl,
    this.badgeCount = 0,
    this.presence = PresenceStatus.offline,
  });

  final String name;
  final String? avatarUrl;
  final int badgeCount;
  final PresenceStatus presence;
}

/// Raccourci vers un dossier ou une collection.
class WorkspaceShortcutData {
  const WorkspaceShortcutData({required this.label, required this.icon});

  final String label;
  final IconData icon;
}
