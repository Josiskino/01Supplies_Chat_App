import 'package:flutter/material.dart';

import '../../../config/theme/design_tokens.dart';
import '../../../core/l10n/generated/app_localizations.dart';
import '../../../core/utils/chat_contact_message.dart';
import '../../desktop/widgets/presence_avatar.dart';

/// What the reader of a contact card can do with it.
enum ChatContactAction { message, call }

/// Contact cards inside a chat bubble, as WhatsApp shows them: the person,
/// their number, and what can be done with it under a thin line.
class ChatContactCards extends StatelessWidget {
  const ChatContactCards({
    super.key,
    required this.contacts,
    required this.textColor,
    this.meta,
    this.onAction,
    this.width = 240,
  });

  final List<ChatContact> contacts;
  final Color textColor;

  /// Time and status ticks, under the last number.
  final Widget? meta;

  /// Null leaves the cards inert (e.g. the context menu preview).
  final void Function(ChatContact contact, ChatContactAction action)? onAction;
  final double width;

  @override
  Widget build(BuildContext context) {
    final line = Divider(
      height: 1,
      thickness: DesignTokens.borderWidthThin,
      color: textColor.withValues(alpha: 0.2),
    );
    return SizedBox(
      width: width,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (index, contact) in contacts.indexed) ...[
            if (index > 0) line,
            _person(context, contact, last: index == contacts.length - 1),
            line,
            _actions(context, contact),
          ],
        ],
      ),
    );
  }

  Widget _person(
    BuildContext context,
    ChatContact contact, {
    required bool last,
  }) {
    final theme = Theme.of(context);
    final muted = textColor.withValues(alpha: 0.68);
    final name = contact.displayName;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // On a violet bubble, the tint of the initials needs a light ground.
          DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: theme.brightness == Brightness.dark
                  ? Colors.black26
                  : Colors.white,
            ),
            child: PresenceAvatar(name: name, size: 44),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: textColor,
                    fontSize: 16,
                    height: 1.2,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                for (final phone in contact.phones)
                  if (ChatContact.phoneLabel(phone) case final label
                      when label != name)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: muted,
                          fontSize: 13,
                        ),
                      ),
                    ),
                if (last && meta != null)
                  Align(alignment: AlignmentDirectional.centerEnd, child: meta),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _actions(BuildContext context, ChatContact contact) {
    final l10n = AppLocalizations.of(context);
    Widget button(String label, ChatContactAction action) => Expanded(
      child: TextButton(
        onPressed: onAction == null ? null : () => onAction!(contact, action),
        style: TextButton.styleFrom(
          foregroundColor: textColor,
          disabledForegroundColor: textColor,
          minimumSize: const Size(0, 42),
          padding: const EdgeInsets.symmetric(horizontal: 6),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(12)),
          ),
          textStyle: Theme.of(context).textTheme.labelLarge?.copyWith(
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
        child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
    );
    return SizedBox(
      height: 42,
      child: Row(
        children: [
          button(
            l10n?.contactCardMessage ?? 'Message',
            ChatContactAction.message,
          ),
          VerticalDivider(
            width: 1,
            thickness: DesignTokens.borderWidthThin,
            color: textColor.withValues(alpha: 0.2),
          ),
          button(l10n?.contactCardCall ?? 'Appeler', ChatContactAction.call),
        ],
      ),
    );
  }
}
