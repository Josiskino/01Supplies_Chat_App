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
  final target = await showModalBottomSheet<Uri>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    constraints: const BoxConstraints(maxWidth: 480),
    backgroundColor: Colors.transparent,
    elevation: 0,
    showDragHandle: false,
    builder: (sheet) => _PhoneActions(label: label, phone: phone),
  );
  if (target != null && context.mounted) await openChatLink(context, target);
}

class _PhoneActions extends StatelessWidget {
  const _PhoneActions({required this.label, required this.phone});

  final String label;
  final Uri phone;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final number = phone.path;
    final green = dark ? const Color(0xFF6BD3A1) : const Color(0xFF168354);
    final blue = dark ? const Color(0xFF99BEF6) : const Color(0xFF3568B2);

    Widget action(String title, Widget icon, Color tint, Uri target) =>
        ListTile(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 20,
            vertical: 3,
          ),
          minTileHeight: 62,
          horizontalTitleGap: 14,
          leading: CircleAvatar(radius: 21, backgroundColor: tint, child: icon),
          title: Text(
            title,
            style: theme.textTheme.bodyLarge?.copyWith(
              color: colors.onSurface,
              fontWeight: FontWeight.w500,
            ),
          ),
          trailing: Icon(
            Icons.chevron_right_rounded,
            size: 21,
            color: colors.onSurface.withValues(alpha: 0.42),
          ),
          onTap: () => context.pop(target),
        );

    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(10, 0, 10, 10),
      child: Material(
        color:
            theme.appBarTheme.backgroundColor ?? colors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(24),
        clipBehavior: Clip.antiAlias,
        child: SingleChildScrollView(
          padding: const EdgeInsets.only(top: 10, bottom: 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: colors.onSurface.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 15, 20, 10),
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  textDirection: TextDirection.ltr,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: colors.onSurface,
                    fontSize: 19,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.2,
                  ),
                ),
              ),
              if (number.startsWith('+')) ...[
                action(
                  l10n.chatPhoneWhatsApp,
                  ImageIcon(
                    const AssetImage('assets/images/whatsapp.png'),
                    size: 25,
                    color: green,
                  ),
                  dark ? const Color(0xFF173D31) : const Color(0xFFE6F6EE),
                  Uri.https('wa.me', '/${number.substring(1)}'),
                ),
                Divider(
                  height: 1,
                  thickness: 0.7,
                  indent: 76,
                  endIndent: 20,
                  color: colors.onSurface.withValues(alpha: 0.10),
                ),
              ],
              action(
                l10n.chatPhoneDialer,
                Icon(Icons.phone_rounded, color: blue, size: 23),
                dark ? const Color(0xFF213450) : const Color(0xFFEAF1FD),
                phone,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
