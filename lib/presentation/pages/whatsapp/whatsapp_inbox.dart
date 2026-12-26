import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../config/theme/design_tokens.dart';
import '../../../core/utils/localization_helper.dart';
import '../../../core/whatsapp/whatsapp_repository.dart';
import '../../../flavors.dart';
import '../conversations/conversations_screen.dart';
import 'whatsapp_entries.dart';
import 'whatsapp_thread_screen.dart';

/// The way to the WhatsApp conversations from the desktop workspace.
class WhatsAppEntry extends ConsumerWidget {
  const WhatsAppEntry({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!FlavorConfig.whatsappEnabled ||
        ref.watch(whatsAppAccessProvider).asData?.value != true ||
        ref.watch(whatsAppRepositoryProvider) == null) {
      return const SizedBox.shrink();
    }
    return ListTile(
      leading: const Icon(Icons.chat_outlined, color: Color(0xff128c65)),
      title: const Text('Wattisend'),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => const ConversationsScreen(whatsAppOnly: true),
        ),
      ),
    );
  }
}

/// One conversation, opened from the list or from a notification.
class WhatsAppThread extends ConsumerWidget {
  const WhatsAppThread({
    super.key,
    required this.thread,
    this.name,
    this.messageId,
  });

  final String thread;
  final String? name;

  /// The message to open at.
  final String? messageId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repository = ref.watch(whatsAppRepositoryProvider);
    if (repository == null ||
        !RegExp(r'^[0-9a-zA-Z-]{1,36}$').hasMatch(thread) ||
        ref.watch(whatsAppRefusedProvider)) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('Accès indisponible')),
      );
    }
    return WhatsAppThreadScreen(
      key: ValueKey((repository.owner, thread)),
      thread: thread,
      name: name,
      messageId: messageId,
    );
  }
}

/// Nothing stored and no answer: the only case where the inbox is empty.
class WhatsAppUnavailable extends StatelessWidget {
  const WhatsAppUnavailable({super.key, required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final muted = DesignTokens.getTextColorWithOpacity(
      context,
      DesignTokens.opacityMedium,
    );
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(DesignTokens.spaceL),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.cloud_off_outlined,
              size: DesignTokens.iconXxl,
              color: muted,
            ),
            const SizedBox(height: DesignTokens.spaceL),
            Text(
              'Connexion à WhatsApp indisponible.',
              textAlign: TextAlign.center,
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: muted, height: 1.5),
            ),
            const SizedBox(height: DesignTokens.spaceS),
            TextButton(
              onPressed: onRetry,
              child: Text(LocalizationHelper.of(context).retry),
            ),
          ],
        ),
      ),
    );
  }
}

/// The stored conversations stay readable; one grey line says that new ones
/// will wait.
class WhatsAppOfflineLine extends StatelessWidget {
  const WhatsAppOfflineLine({super.key, required this.onRetry, this.label});

  /// What is out of reach, where several sources share the list.
  final String? label;

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final muted = DesignTokens.getTextColorWithOpacity(
      context,
      DesignTokens.opacityMedium,
    );
    return InkWell(
      onTap: onRetry,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          vertical: DesignTokens.spaceS,
          horizontal: DesignTokens.spaceL,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.cloud_off_outlined, size: 14, color: muted),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label ?? 'Hors connexion · Toucher pour réessayer',
                textAlign: TextAlign.center,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: muted),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
