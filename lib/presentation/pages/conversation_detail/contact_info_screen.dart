import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:iconsax/iconsax.dart';

import '../../../core/constants/app_ui_route.dart';
import '../../../core/platform/platform_ui_provider.dart';
import '../../../core/providers/directory/directory_provider.dart';
import '../../../core/providers/messaging/inbox_tools_provider.dart';
import '../../../core/providers/messaging/message_provider.dart';
import '../../../core/providers/messaging/support_provider.dart';
import '../../../core/providers/messaging/thread_marks_provider.dart';
import '../../../core/utils/localization_helper.dart';
import '../../../domain/entity/messaging/conversation_list_entry.dart';
import '../../desktop/widgets/presence_avatar.dart';
import '../../widgets/profile_photo/tappable_avatar.dart';
import '../call/widgets/support_callback_button.dart';
import '../search/search_screen.dart';
import 'thread_media.dart';
import 'widgets/chat_phone_actions.dart';
import 'widgets/private_note_sheet.dart';
import 'widgets/support_ticket_sheet.dart';
import 'widgets/thread_reminder.dart';

class ContactInfoArgs {
  const ContactInfoArgs({
    required this.conversationId,
    required this.name,
    required this.entry,
    required this.allowReminders,
  });

  final String conversationId;
  final String name;
  final ConversationListEntry? entry;

  /// Local reminders exist on phones only.
  final bool allowReminders;
}

/// What the thread does once the contact screen closes.
sealed class ContactInfoOutcome {
  const ContactInfoOutcome();
}

/// Search the thread, among the messages [filter] keeps.
class ContactInfoSearch extends ContactInfoOutcome {
  const ContactInfoSearch([this.filter = MessageFilter.all]);
  final MessageFilter filter;
}

/// Scroll the thread to one message.
class ContactInfoJump extends ContactInfoOutcome {
  const ContactInfoJump(this.messageId);
  final String messageId;
}

/// The person on the other side of a thread, on a screen of its own.
///
/// Only what the app manages is shown: identity and numbers, the callback,
/// what the thread has shared, and the personal tools of the agent.
class ContactInfoScreen extends ConsumerWidget {
  const ContactInfoScreen({super.key, required this.args});

  final ContactInfoArgs args;

  String get _id => args.conversationId;

  Set<String> _phones(WidgetRef ref) {
    final peer = args.entry?.peerId;
    final phones = <String>{};
    if (peer == null || peer.isEmpty) return phones;
    for (final c in ref.watch(contactDirectoryProvider).contacts) {
      if (c.userId == peer) phones.addAll(c.phones);
    }
    final state = ref.watch(threadProvider(_id)).value;
    if (state is ThreadMessages) {
      for (final m in state.messages) {
        if (m.sender?.id == peer) phones.addAll(m.sender!.phones);
      }
    }
    phones.removeWhere((p) => p.trim().isEmpty);
    return phones;
  }

  Map<String, ConversationListEntry> _orders(WidgetRef ref) {
    final peer = args.entry?.peerId;
    final orders = <String, ConversationListEntry>{};
    if (peer == null || peer.isEmpty) return orders;
    final tools = ref.watch(inboxToolsProvider);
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
    return orders;
  }

  Future<void> _openMedia(BuildContext context) async {
    final id = await context.push<String>(
      AppUiRoute.threadMedia,
      extra: ThreadMediaArgs(conversationId: _id),
    );
    if (id != null && context.mounted) context.pop(ContactInfoJump(id));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = LocalizationHelper.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final muted = colors.onSurface.withValues(alpha: .55);
    final e = args.entry;
    final owner = ref.watch(currentUserIdProvider);
    final phones = _phones(ref);
    final orders = _orders(ref);
    final stars = ref.watch(threadMarksProvider(_id)).stars.length;
    final isMuted = ref.watch(inboxToolsProvider).muted.contains(_id);
    final state = ref.watch(threadProvider(_id)).value;
    final media = collectThreadMedia(
      state is ThreadMessages ? state.messages : const [],
    );
    final visuals = media.where((m) => m.isVisual).take(8).toList();
    final canCall = supportCallbackAvailable(
      ref,
      eligible:
          (e?.isSupport == true || e?.ticketId != null) &&
          e?.peerRole?.canBeCalledBySupport == true,
    );
    final ui = ref.watch(platformUiProvider);

    Widget divider() => Divider(
      height: 1,
      indent: 60,
      color: colors.onSurface.withValues(alpha: .08),
    );

    return ui.shell.buildPage(
      title: l.contactInfoTitle,
      backgroundColor: dark ? const Color(0xFF121211) : const Color(0xFFF4F4F2),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 32),
        children: [
          _Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
              child: Column(
                children: [
                  TappableAvatar(
                    photoUrl: e?.avatarUrl,
                    name: args.name,
                    roleLabel: e?.peerRoleLabel,
                    heroTag: 'contact-info:$_id',
                    child: PresenceAvatar(
                      name: args.name,
                      avatarUrl: e?.avatarUrl,
                      size: 112,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    args.name,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: colors.onSurface,
                    ),
                  ),
                  for (final phone in phones)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: () => showChatPhoneActions(
                          context,
                          phone,
                          Uri(scheme: 'tel', path: phone),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          child: Text(
                            phone,
                            style: theme.textTheme.bodyLarge?.copyWith(
                              color: muted,
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (e?.peerRoleLabel case final role?)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        role,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: muted,
                        ),
                      ),
                    ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      if (canCall) ...[
                        Expanded(
                          child: _ActionButton(
                            icon: Iconsax.call,
                            label: l.contactCall,
                            onTap: () =>
                                startSupportCallback(context, ref, _id),
                          ),
                        ),
                        const SizedBox(width: 10),
                      ],
                      Expanded(
                        child: _ActionButton(
                          icon: Iconsax.search_normal_1,
                          label: l.threadToolsSearch,
                          onTap: () => context.pop(const ContactInfoSearch()),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          _Card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                InkWell(
                  onTap: () => _openMedia(context),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            l.threadToolsMedia,
                            style: theme.textTheme.bodyLarge?.copyWith(
                              fontWeight: FontWeight.w500,
                              color: colors.onSurface,
                            ),
                          ),
                        ),
                        Text(
                          '${media.length}',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: muted,
                          ),
                        ),
                        Icon(Icons.chevron_right_rounded, color: muted),
                      ],
                    ),
                  ),
                ),
                if (visuals.isNotEmpty)
                  SizedBox(
                    height: 92,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                      itemCount: visuals.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 6),
                      itemBuilder: (context, index) {
                        final item = visuals[index];
                        return ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: SizedBox.square(
                            dimension: 78,
                            child: ThreadMediaTile(
                              item: item,
                              onTap: () => item.kind == ThreadMediaKind.photo
                                  ? openThreadPhoto(context, media, item)
                                  : context.pop(
                                      ContactInfoJump(item.message.id),
                                    ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _Card(
            child: Column(
              children: [
                _Row(
                  icon: Iconsax.star,
                  label: l.threadToolsFavorites,
                  trailing: Text(
                    stars == 0 ? '' : '$stars',
                    style: theme.textTheme.bodyMedium?.copyWith(color: muted),
                  ),
                  onTap: () =>
                      context.pop(const ContactInfoSearch(MessageFilter.stars)),
                ),
                if (owner != null) ...[
                  divider(),
                  _Row(
                    icon: Iconsax.notification_bing,
                    label: l.threadToolsMute,
                    trailing: ui.controls.switchToggle(
                      value: isMuted,
                      onChanged: (value) => _setMuted(context, ref, value),
                    ),
                    onTap: () => _setMuted(context, ref, !isMuted),
                  ),
                  divider(),
                  _Row(
                    icon: Iconsax.lock_1,
                    label: l.threadToolsNote,
                    onTap: () => showModalBottomSheet<void>(
                      context: context,
                      isScrollControlled: true,
                      useSafeArea: true,
                      showDragHandle: true,
                      builder: (_) =>
                          PrivateNoteSheet(owner: owner, thread: _id),
                    ),
                  ),
                  if (args.allowReminders) ...[
                    divider(),
                    _Row(
                      icon: Iconsax.alarm,
                      label: l.threadToolsReminder,
                      onTap: () => showThreadReminder(
                        context,
                        owner: owner,
                        conversationId: _id,
                      ),
                    ),
                  ],
                ],
              ],
            ),
          ),
          if (e != null &&
              ((e.assigneeName?.isNotEmpty ?? false) ||
                  e.ticketId != null ||
                  orders.isNotEmpty)) ...[
            const SizedBox(height: 12),
            _Card(
              child: Column(
                children: [
                  if (e.assigneeName case final agent? when agent.isNotEmpty)
                    _Row(
                      icon: Iconsax.user_tick,
                      label: l.threadToolsAgent,
                      subtitle: agent,
                    ),
                  if (e.ticketId != null) ...[
                    if (e.assigneeName?.isNotEmpty ?? false) divider(),
                    _Row(
                      icon: Iconsax.task_square,
                      label: l.threadToolsTicket,
                      onTap: () => showSupportTicketSheet(context, e),
                    ),
                  ],
                  for (final order in orders.entries) ...[
                    divider(),
                    _Row(
                      icon: Iconsax.box,
                      label: order.key,
                      subtitle: l.threadToolsOrders,
                      onTap: () => showSupportTicketSheet(context, order.value),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _setMuted(
    BuildContext context,
    WidgetRef ref,
    bool value,
  ) async {
    final ok = await ref.read(inboxToolsProvider.notifier).setMuted([
      _id,
    ], value);
    if (!ok && context.mounted) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          content: Text(LocalizationHelper.of(context).threadToolsSaveFailed),
        ),
      );
    }
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Material(
      color: dark ? const Color(0xFF242422) : Colors.white,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }
}

/// A large, quiet action under the name, as Call or Search.
class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Material(
      color: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: colors.onSurface.withValues(alpha: .12)),
      ),
      child: InkWell(
        customBorder: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(
            children: [
              Icon(
                icon,
                color: theme.brightness == Brightness.dark
                    ? const Color(0xFFA6A6A3)
                    : const Color(0xFF6B6B69),
                size: 22,
              ),
              const SizedBox(height: 6),
              Text(
                label,
                style: theme.textTheme.labelLarge?.copyWith(
                  color: colors.onSurface,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.icon,
    required this.label,
    this.subtitle,
    this.trailing,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final muted = colors.onSurface.withValues(alpha: .55);
    return ListTile(
      onTap: onTap,
      contentPadding: const EdgeInsets.only(left: 18, right: 12),
      leading: Icon(icon, color: muted, size: 22),
      title: Text(
        label,
        style: theme.textTheme.bodyLarge?.copyWith(color: colors.onSurface),
      ),
      subtitle: subtitle == null
          ? null
          : Text(
              subtitle!,
              style: theme.textTheme.bodyMedium?.copyWith(color: muted),
            ),
      trailing: trailing,
    );
  }
}
