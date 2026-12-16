import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/generated/app_localizations.dart';
import 'chat_link_preview.dart';

/// A phone link never places a call or sends a message on its own.
Future<void> showChatPhoneActions(
  BuildContext context,
  String label,
  Uri phone,
) async {
  final l10n = AppLocalizations.of(context)!;
  final number = phone.path;
  final target = await showModalBottomSheet<Uri>(
    context: context,
    showDragHandle: true,
    useSafeArea: true,
    builder: (sheet) => SafeArea(
      top: false,
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.only(bottom: 8),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: Text(
              label,
              textAlign: TextAlign.center,
              textDirection: TextDirection.ltr,
              style: Theme.of(sheet).textTheme.titleMedium,
            ),
          ),
          if (number.startsWith('+'))
            ListTile(
              leading: const Icon(Icons.chat_outlined),
              title: Text(l10n.chatPhoneWhatsApp),
              onTap: () =>
                  sheet.pop(Uri.https('wa.me', '/${number.substring(1)}')),
            ),
          ListTile(
            leading: const Icon(Icons.phone_outlined),
            title: Text(l10n.chatPhoneDialer),
            onTap: () => sheet.pop(phone),
          ),
        ],
      ),
    ),
  );
  if (target != null && context.mounted) await openChatLink(context, target);
}
