import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:iconsax/iconsax.dart';

import '../../../core/platform/platform_ui_provider.dart';
import '../../../core/utils/chat_date_formatter.dart';
import '../../../core/utils/localization_helper.dart';
import '../../../core/whatsapp/whatsapp_repository.dart';
import '../../../domain/entity/messaging/conversation_list_entry.dart';
import '../../widgets/inbox/inbox_avatar.dart';
import '../../widgets/profile_photo/avatar_card.dart';
import '../conversation_detail/contact_info_screen.dart';
import '../conversation_detail/widgets/chat_phone_actions.dart';
import 'whatsapp_call_screen.dart';
import 'whatsapp_message_view.dart';
import 'whatsapp_template_sheet.dart';

/// Opens the contact of a WhatsApp conversation, and tells what the thread
/// has to do next.
Future<ContactInfoOutcome?> showWhatsAppContact(
  BuildContext context,
  String thread,
  String name,
) => Navigator.of(context).push(
  MaterialPageRoute<ContactInfoOutcome>(
    builder: (_) => WhatsAppContactScreen(thread: thread, name: name),
  ),
);

/// The customer behind a WhatsApp conversation, laid out as the 01 Chat
/// contact screen.
class WhatsAppContactScreen extends ConsumerWidget {
  const WhatsAppContactScreen({
    super.key,
    required this.thread,
    required this.name,
  });

  final String thread;
  final String name;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repository = ref.watch(whatsAppRepositoryProvider);
    if (repository == null) return const Scaffold();
    return ListenableBuilder(
      listenable: repository,
      builder: (context, _) => _content(context, ref, repository),
    );
  }

  Widget _content(
    BuildContext context,
    WidgetRef ref,
    WhatsAppRepository repository,
  ) {
    final l = LocalizationHelper.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final muted = colors.onSurface.withValues(alpha: .55);
    final info = repository.thread(thread)?.info ?? const {};
    final contact = info['contact'];
    final phone =
        (contact is Map ? contact['phone'] : null) ??
        repository.conversation(thread)?['phone'];
    final number = phone is String && phone.isNotEmpty
        ? whatsAppName(phone)
        : null;
    final mine = info['mine'] == true && info['can_reply'] == true;
    final last = repository.lastWroteAt(thread)?.toLocal();
    final windowEnd = whatsAppDate(info['window_expires_at']);
    final open = windowEnd != null && windowEnd.isAfter(DateTime.now());
    const surface = Color(0xFF121211);
    final id = '${ConversationListEntry.whatsAppPrefix}$thread';

    Widget divider() => Divider(
      height: 1,
      indent: 60,
      color: colors.onSurface.withValues(alpha: .08),
    );
    String moment(DateTime at) =>
        '${ChatDateFormatter.dayLabel(at, now: DateTime.now())} à ${ChatDateFormatter.timeLabel(at)}';
    void call() =>
        unawaited(startWhatsAppCall(context, ref, repository, thread, name));

    return ref
        .watch(platformUiProvider)
        .shell
        .buildPage(
          title: l.contactInfoTitle,
          backgroundColor: dark ? surface : const Color(0xFFF4F4F2),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 32),
            children: [
              ContactCard(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
                  child: Column(
                    children: [
                      GestureDetector(
                        onTap: () => showAvatarCard(
                          context,
                          name: name,
                          roleLabel: 'WhatsApp',
                          heroTag: 'whatsapp-contact:$thread',
                          onMessage: () => Navigator.of(context).pop(),
                          onCall: call,
                        ),
                        child: InboxAvatar(
                          name: name,
                          size: 112,
                          badgeSize: 30,
                          whatsapp: true,
                          ringColor: dark
                              ? const Color(0xFF242422)
                              : Colors.white,
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        name,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: colors.onSurface,
                        ),
                      ),
                      if (number != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(8),
                            onTap: () => showChatPhoneActions(
                              context,
                              number,
                              Uri(scheme: 'tel', path: '+$phone'),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              child: Text(
                                number,
                                style: theme.textTheme.bodyLarge?.copyWith(
                                  color: muted,
                                ),
                              ),
                            ),
                          ),
                        ),
                      const SizedBox(height: 20),
                      Row(
                        children: [
                          Expanded(
                            child: ContactActionButton(
                              icon: Iconsax.call,
                              label: l.contactCall,
                              onTap: call,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: ContactActionButton(
                              icon: Iconsax.search_normal_1,
                              label: l.threadToolsSearch,
                              onTap: () => Navigator.of(
                                context,
                              ).pop(const ContactInfoSearch()),
                            ),
                          ),
                          if (mine) ...[
                            const SizedBox(width: 10),
                            Expanded(
                              child: ContactActionButton(
                                icon: Icons.dashboard_customize_outlined,
                                label: 'Modèle',
                                onTap: () => showWhatsAppTemplates(
                                  context,
                                  repository,
                                  thread,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              ContactCard(
                child: Column(
                  children: [
                    if (last != null)
                      ContactRow(
                        icon: Iconsax.message,
                        label: 'Dernier message du client',
                        subtitle: moment(last),
                      ),
                    if (last != null) divider(),
                    ContactRow(
                      icon: Iconsax.clock,
                      label: 'Réponse libre',
                      subtitle: open
                          ? windowEnd.day == DateTime.now().day
                                ? 'Possible aujourd’hui jusqu’à ${ChatDateFormatter.timeLabel(windowEnd)}'
                                : 'Possible jusqu’à demain, ${ChatDateFormatter.timeLabel(windowEnd)}'
                          : 'Fermée : un modèle permet de recontacter le client',
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              ThreadMediaCard(threadId: id),
              const SizedBox(height: 12),
              ThreadToolsCard(
                threadId: id,
                allowReminders: Platform.isAndroid || Platform.isIOS,
              ),
            ],
          ),
        );
  }
}
