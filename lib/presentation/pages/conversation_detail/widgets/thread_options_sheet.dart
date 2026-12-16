import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/providers/directory/directory_provider.dart';
import '../../../../core/providers/messaging/inbox_tools_provider.dart';
import '../../../../core/providers/messaging/message_provider.dart';
import '../../../../core/providers/messaging/support_provider.dart';
import '../../../../core/utils/localization_helper.dart';
import '../../../../domain/entity/messaging/conversation_list_entry.dart';
import '../../../desktop/widgets/presence_avatar.dart';
import '../../../widgets/profile_photo/tappable_avatar.dart';
import '../../call/widgets/support_callback_button.dart';

enum ThreadOption {
  profile,
  search,
  media,
  stars,
  mute,
  note,
  reminder,
  ticket,
  refresh,
}

class ThreadOptionsSheet extends ConsumerWidget {
  const ThreadOptionsSheet({
    super.key,
    required this.name,
    required this.id,
    required this.entry,
    required this.profile,
    required this.allowReminders,
  });
  final ConversationListEntry? entry;
  final String id, name;
  final bool profile, allowReminders;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = LocalizationHelper.of(context);
    final theme = Theme.of(context);
    final muted = ref.watch(inboxToolsProvider).muted.contains(id);
    final owner = ref.watch(currentUserIdProvider);
    final e = entry;
    final peer = e?.peerId;
    final tools = ref.watch(inboxToolsProvider);
    final orders = <String, ConversationListEntry>{};
    final phones = <String>{};
    if (profile && peer != null && peer.isNotEmpty) {
      final contacts = ref
          .watch(contactDirectoryProvider)
          .contacts
          .where((c) => c.userId == peer);
      for (final c in contacts) {
        phones.addAll(c.phones);
      }
      final state = ref.watch(threadProvider(id)).value;
      if (state is ThreadMessages) {
        for (final m in state.messages) {
          if (m.sender?.id == peer) phones.addAll(m.sender!.phones);
        }
      }
      for (final item
          in ref.watch(supportQueueProvider).value ??
              const <ConversationListEntry>[]) {
        if (item.peerId != peer ||
            tools.isHidden(item) ||
            item.ticketId == null) {
          continue;
        }
        if (item.orderNumber case final number? when number.trim().isNotEmpty) {
          orders.putIfAbsent(number, () => item);
        }
      }
    }
    Widget option(IconData icon, String label, ThreadOption action) => ListTile(
      leading: Icon(icon, color: theme.colorScheme.onSurfaceVariant, size: 22),
      title: Text(label),
      onTap: () => Navigator.of(context).pop(action),
    );
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(left: 6, right: 6, bottom: 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (profile) ...[
              TappableAvatar(
                photoUrl: e?.avatarUrl,
                name: name,
                roleLabel: e?.peerRoleLabel,
                heroTag: 'contact-sheet:$id',
                child: PresenceAvatar(
                  name: name,
                  avatarUrl: e?.avatarUrl,
                  size: 80,
                ),
              ),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Text(
                  name,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleLarge,
                ),
              ),
              if (e?.peerRoleLabel case final role?)
                Text(role, style: theme.textTheme.bodyMedium),
              for (final phone in phones.where((p) => p.trim().isNotEmpty))
                TextButton.icon(
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: phone));
                    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                      SnackBar(content: Text(l.threadToolsCopied)),
                    );
                  },
                  icon: const Icon(Icons.copy_outlined, size: 16),
                  label: Text(phone),
                ),
              SupportCallbackButton(
                conversationId: id,
                eligible:
                    (e?.isSupport == true || e?.ticketId != null) &&
                    e?.peerRole?.canBeCalledBySupport == true,
              ),
              if (e?.assigneeName case final agent? when agent.isNotEmpty)
                ListTile(
                  leading: const Icon(Icons.support_agent),
                  title: Text(l.threadToolsAgent),
                  subtitle: Text(agent),
                ),
              const Divider(),
            ] else
              option(
                Icons.person_outline,
                l.threadToolsProfile,
                ThreadOption.profile,
              ),
            option(Icons.search, l.threadToolsFind, ThreadOption.search),
            option(
              Icons.photo_library_outlined,
              l.threadToolsMedia,
              ThreadOption.media,
            ),
            option(
              Icons.star_border_rounded,
              l.threadToolsFavorites,
              ThreadOption.stars,
            ),
            if (owner != null)
              option(
                muted
                    ? Icons.notifications_active_outlined
                    : Icons.notifications_off_outlined,
                muted ? l.threadToolsUnmute : l.threadToolsMute,
                ThreadOption.mute,
              ),
            if (owner != null)
              option(Icons.lock_outline, l.threadToolsNote, ThreadOption.note),
            if (owner != null && allowReminders)
              option(
                Icons.alarm_add_outlined,
                l.threadToolsReminder,
                ThreadOption.reminder,
              ),
            if (e?.ticketId != null)
              option(
                Icons.support_agent,
                l.threadToolsTicket,
                ThreadOption.ticket,
              ),
            if (!profile)
              option(Icons.refresh, l.threadToolsRefresh, ThreadOption.refresh),
            if (orders.isNotEmpty) ...[
              const Divider(),
              ListTile(
                title: Text(
                  l.threadToolsOrders,
                  style: theme.textTheme.titleSmall,
                ),
              ),
              for (final item in orders.entries)
                ListTile(
                  leading: const Icon(Icons.inventory_2_outlined),
                  title: Text(item.key),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).pop(item.value),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
