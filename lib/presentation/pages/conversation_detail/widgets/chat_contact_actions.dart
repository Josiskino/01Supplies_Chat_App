import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_ui_route.dart';
import '../../../../core/utils/chat_contact_message.dart';
import '../../../../core/whatsapp/whatsapp_repository.dart';
import '../../../../domain/entity/messaging/conversation_list_entry.dart';
import '../../../widgets/chat/chat_contact_card.dart';
import 'chat_link_preview.dart';

/// Writes to someone from their contact card, or calls them.
///
/// Whoever already writes to the team is answered from their Wattisend
/// conversation. Anyone else opens in WhatsApp. Nothing is sent from here.
Future<void> runChatContactAction(
  BuildContext context,
  WidgetRef ref,
  ChatContact contact,
  ChatContactAction action, {
  String? currentThread,
}) async {
  final phone = ChatContact.phoneUri(
    ChatContact.phoneLabel(contact.phones.first),
  );
  if (action == ChatContactAction.call) return openChatLink(context, phone);

  final digits = phone.path.replaceFirst('+', '');
  final row = ref
      .read(whatsAppRepositoryProvider)
      ?.everyone
      .where((row) => row['phone'] == digits && row['id'] != currentThread)
      .firstOrNull;
  if (row == null) {
    return openChatLink(context, Uri.https('wa.me', '/$digits'));
  }
  await context.push(
    AppUiRoute.conversationDetailPath(
      '${ConversationListEntry.whatsAppPrefix}${row['id']}',
    ),
    extra: {'contactName': contact.name},
  );
}
