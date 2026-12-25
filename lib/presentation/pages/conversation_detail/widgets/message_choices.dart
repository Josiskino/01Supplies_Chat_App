import 'package:flutter/material.dart';

import '../../../../config/theme/apple_type.dart';
import '../../../../config/theme/design_tokens.dart';
import '../../../shared/models/conversation_view_data.dart';
import 'chat_link_preview.dart';

/// What a message offers the customer, at the bottom of its bubble, laid out
/// as WhatsApp does: one line per button, across the whole bubble.
///
/// The team sees what the customer sees. Reply buttons are the customer's to
/// press, so they stay still here; a link opens, and a list shows its rows.
class MessageChoices extends StatelessWidget {
  const MessageChoices({
    super.key,
    required this.choices,
    required this.foreground,
    this.interactive = true,
  });

  final ChatChoices choices;
  final Color foreground;

  /// False in the copy shown by the context menu.
  final bool interactive;

  VoidCallback? _action(BuildContext context, ChatChoice choice) {
    if (!interactive) return null;
    if (choice.uri case final uri?) return () => openChatLink(context, uri);
    if (choice.kind == ChatChoiceKind.list && choices.sections.isNotEmpty) {
      return () => _showSections(context, choice.label);
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodyMedium!
        .merge(AppleType.subheadline)
        .copyWith(color: foreground, fontWeight: FontWeight.w600);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final choice in choices.actions)
          Semantics(
            button: true,
            enabled: _action(context, choice) != null,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _action(context, choice),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border(
                    top: BorderSide(
                      color: foreground.withValues(alpha: 0.2),
                      width: 0.8,
                    ),
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: DesignTokens.spaceM,
                    vertical: 11,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        switch (choice.kind) {
                          ChatChoiceKind.reply => Icons.reply_rounded,
                          ChatChoiceKind.link => Icons.open_in_new_rounded,
                          ChatChoiceKind.list =>
                            Icons.format_list_bulleted_rounded,
                          ChatChoiceKind.location => Icons.location_on_outlined,
                          ChatChoiceKind.form => Icons.assignment_outlined,
                          ChatChoiceKind.catalog => Icons.storefront_outlined,
                        },
                        size: 17,
                        color: foreground,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          choice.label,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: style,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Future<void> _showSections(BuildContext context, String title) {
    return showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * .8,
      ),
      builder: (context) {
        final theme = Theme.of(context);
        final muted = DesignTokens.getTextColorWithOpacity(context, 0.6);
        return SafeArea(
          top: false,
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            children: [
              Text(
                title,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium,
              ),
              for (final section in choices.sections) ...[
                const SizedBox(height: DesignTokens.spaceL),
                if (section.title case final name?)
                  Text(
                    name,
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: theme.colorScheme.primary,
                    ),
                  ),
                for (final row in section.rows)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(row.title, style: theme.textTheme.bodyLarge),
                        if (row.description case final description?)
                          Text(
                            description,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: muted,
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            ],
          ),
        );
      },
    );
  }
}
