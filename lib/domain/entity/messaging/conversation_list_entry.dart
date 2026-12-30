import '../../../core/utils/chat_contact_message.dart';
import '../auth/user_role.dart';
import '../auth/user_entity.dart';
import 'conversation_entity.dart';
import 'support_ticket_entity.dart';

/// Une ligne de l'onglet Conversations.
///
/// ## Pourquoi un type à part
///
/// La liste réunit deux choses de nature différente : les **demandes de
/// support**, qui existent avant tout échange et que l'équipe se répartit, et
/// les **conversations directes**, ouvertes depuis le répertoire et qui n'ont
/// pas de dossier derrière elles. Partir du ticket, comme on le faisait,
/// laissait les secondes entièrement hors de la liste.
class ConversationListEntry {
  const ConversationListEntry({
    required this.conversationId,
    required this.title,
    required this.preview,
    required this.date,
    this.avatarUrl,
    this.peerRole,
    this.peerId,
    this.unreadCount = 0,
    this.ticketId,
    this.assigneeId,
    this.assigneeName,
    this.isUnclaimed = false,
    this.isSupport = false,
    this.orderNumber,
    this.isGeneralSupport = false,
    this.isDirectCustomerSupport = false,
    this.phone,
    this.waiting = false,
  });

  /// Marks the conversations that live in WhatsApp, in every place where a
  /// thread is named by its identifier.
  static const whatsAppPrefix = 'wa:';

  bool get isWhatsApp => conversationId.startsWith(whatsAppPrefix);

  /// The assistant no longer answers this WhatsApp customer, and nobody does.
  final bool waiting;

  /// Number of a WhatsApp customer.
  final String? phone;

  /// Whether a search for [needle], in lower case, finds this conversation.
  /// A number is found however it is spaced.
  bool matches(String needle) =>
      [
        title,
        preview,
        peerRoleLabel ?? '',
        orderNumber ?? '',
      ].join(' ').toLowerCase().contains(needle) ||
      (phone != null &&
          RegExp(r'^[+0-9 ]*[0-9][+0-9 ]*$').hasMatch(needle) &&
          phone!.contains(needle.replaceAll(RegExp('[^0-9]'), '')));

  final String conversationId;
  final String title;
  final String preview;
  final DateTime date;
  final String? avatarUrl;
  final UserRole? peerRole;
  final String? peerId;

  String? get peerRoleLabel => switch (peerRole) {
    UserRole.client => 'Client',
    UserRole.delivery => 'Livreur',
    UserRole.vendor => 'Vendeur',
    _ => null,
  };
  final int unreadCount;

  /// Dossier de support correspondant. Nul pour une conversation directe.
  final String? ticketId;

  /// Conversation kind is independent of whether ticket linkage is available.
  /// Missing linkage must never turn a support conversation into a direct one.
  final bool isSupport;

  final String? assigneeId;
  final String? assigneeName;

  /// Demande que personne n'a encore prise. Toujours faux pour une directe :
  /// on est déjà participant d'une conversation qu'on a soi-même ouverte.
  final bool isUnclaimed;

  /// Human number of the order the support request is about, if known.
  final String? orderNumber;

  /// Support request with no order linked.
  final bool isGeneralSupport;

  /// Support request opened from the customer app's Messages tab.
  final bool isDirectCustomerSupport;

  bool get isInSupportInbox =>
      (isSupport || ticketId != null) && !isDirectCustomerSupport;

  /// Construit une ligne à partir d'une demande de support.
  factory ConversationListEntry.fromTicket(
    SupportTicketEntity ticket, {
    String? me,
    UserEntity? lastSender,
  }) {
    final hasNoOrder = ticket.orderId?.isEmpty ?? true;
    return ConversationListEntry(
      conversationId: ticket.conversationId,
      title: ticket.authorName,
      preview: formatPreview(ticket.preview, me: me, sender: lastSender),
      date: ticket.displayDate,
      avatarUrl: ticket.author?.avatarUrl,
      peerRole: ticket.author?.contactRole,
      peerId: ticket.author?.id,
      unreadCount: ticket.displayUnreadCount,
      ticketId: ticket.id,
      isSupport: true,
      assigneeId: ticket.assigneeId,
      assigneeName: ticket.assigneeName,
      isUnclaimed: ticket.isUnclaimed && ticket.status.isActive,
      orderNumber: ticket.orderNumber,
      isGeneralSupport: hasNoOrder,
      isDirectCustomerSupport:
          hasNoOrder && ticket.subject.trim() == _directCustomerSubject,
    );
  }

  // The customer app sets this subject when opening a ticket from Messages.
  static const _directCustomerSubject = 'Message direct client';

  /// Construit une ligne à partir d'une conversation sans dossier.
  ///
  /// [me] sert à nommer la ligne d'après **l'autre** participant : une
  /// conversation directe n'a pas de titre, seulement deux personnes.
  factory ConversationListEntry.fromConversation(
    ConversationEntity conversation, {
    required String? me,
  }) {
    final other = conversation.participants
        .where((p) => p.id != me)
        .firstOrNull;

    return ConversationListEntry(
      conversationId: conversation.id,
      title: conversationTitleFor(conversation, me: me),
      ticketId: conversation.supportTicketId,
      isSupport: conversation.isSupport,
      preview: formatPreview(
        _previewOf(conversation),
        me: me,
        sender: conversation.lastSender,
      ),
      date: conversation.sortDate,
      avatarUrl: other?.avatarUrl,
      peerRole: other?.contactRole,
      peerId: other?.id,
      unreadCount: conversation.unreadCount,
    );
  }

  /// Name of a conversation without a ticket, from [me]'s point of view.
  ///
  /// The messaging service embeds `participants[].user`, but falls back to a
  /// bare `{id}` when the user service does not answer in time: the row then
  /// read "Conversation" with a "C" avatar. The author of the last message,
  /// when it is not [me], names the thread instead, then the other person's
  /// role ("Livreur", "Client"…), before the generic label.
  static String conversationTitleFor(
    ConversationEntity conversation, {
    required String? me,
  }) {
    final others = conversation.participants.where((p) => p.id != me);
    for (final other in others) {
      final name = other.displayName.trim();
      if (name.isNotEmpty) return name;
    }
    final sender = conversation.lastSender;
    if (sender != null && sender.id != me) {
      final name = sender.displayName.trim();
      if (name.isNotEmpty) return name;
    }
    final role = others.map((p) => p.contactRole).nonNulls.firstOrNull;
    final roleLabel = switch (role) {
      UserRole.client => 'Client',
      UserRole.delivery => 'Livreur',
      UserRole.vendor => 'Vendeur',
      _ => null,
    };
    if (roleLabel != null) return roleLabel;
    return conversation.isSupport ? 'Demande de support' : 'Conversation';
  }

  /// Collapse message paragraphs before the row truncates its single line.
  static String formatPreview(
    String content, {
    String? me,
    UserEntity? sender,
    String? senderId,
  }) {
    // A shared location or contact reads as its label in the inbox.
    final text =
        chatCardLabel(content) ??
        content.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (me != null && (senderId ?? sender?.id) == me) return 'Vous : $text';
    if (sender != null &&
        const {
          UserRole.admin,
          UserRole.support,
          UserRole.superAdmin,
        }.contains(sender.role)) {
      final name = sender.displayName.trim();
      if (name.isNotEmpty) return '$name : $text';
    }
    return text;
  }

  static String _previewOf(ConversationEntity conversation) {
    final text = conversation.lastMessage?.trim();
    if (text != null && text.isNotEmpty) return text;
    return switch (conversation.lastMessageType) {
      'image' => '📷 Photo',
      'audio' => '🎤 Note vocale',
      'file' => '📎 Fichier',
      // Une conversation ouverte sans qu'un mot ait été échangé.
      _ => 'Aucun message',
    };
  }
}
