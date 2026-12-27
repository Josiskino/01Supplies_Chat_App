import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../../../config/theme/design_tokens.dart';
import '../../../../core/utils/localization_helper.dart';

enum InboxFilter {
  all,
  unread,
  mine,
  unclaimed,
  pinned,
  archived,
  drafts,
  muted;

  String label(AppLocalizations l10n) => switch (this) {
    all => l10n.inboxToolsAll,
    unread => l10n.inboxToolsUnread,
    mine => l10n.inboxToolsMine,
    unclaimed => l10n.inboxToolsUnclaimed,
    pinned => l10n.inboxPinnedSection,
    archived => l10n.inboxToolsArchived,
    drafts => l10n.inboxToolsDrafts,
    muted => l10n.inboxToolsMuted,
  };
}

/// Keep frequent filters one tap away and expose the entire list on both
/// platforms, including when text scaling pushes the last chips off screen.
class InboxFilters extends StatelessWidget {
  const InboxFilters({
    super.key,
    required this.support,
    this.whatsapp = false,
    required this.value,
    required this.onChanged,
  });

  final bool whatsapp;
  final bool support;
  final InboxFilter value;
  final ValueChanged<InboxFilter> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationHelper.of(context);
    final options = [
      for (final option in InboxFilter.values)
        if (switch (option) {
          InboxFilter.mine => support || whatsapp,
          InboxFilter.unclaimed => support && !whatsapp,
          _ => true,
        })
          option,
    ];
    final primary = options.take(3).toList();
    if (!primary.contains(value)) primary[2] = value;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    Widget label(InboxFilter filter, {bool menu = false}) {
      final selected = filter == value;
      final pinned = filter == InboxFilter.pinned;
      final text = Text(
        filter.label(l10n),
        style: menu
            ? (pinned ? TextStyle(color: colors.onSurface) : null)
            : theme.textTheme.labelMedium?.copyWith(
                color: selected && !pinned ? colors.primary : colors.onSurface,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              ),
      );
      if (!pinned) return text;
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            selected ? CupertinoIcons.pin_fill : CupertinoIcons.pin,
            size: DesignTokens.iconXs,
            color: colors.onSurface,
          ),
          const SizedBox(width: DesignTokens.spaceXs),
          text,
        ],
      );
    }

    Color background(InboxFilter filter) {
      if (filter != value) {
        return DesignTokens.getSubtleBackground(context, opacity: .065);
      }
      if (filter == InboxFilter.pinned) {
        return colors.onSurface.withValues(
          alpha: DesignTokens.opacityBackground20,
        );
      }
      return colors.primary.withValues(
        alpha: theme.brightness == Brightness.dark ? .21 : .12,
      );
    }

    return Padding(
      padding: const EdgeInsetsDirectional.only(
        start: DesignTokens.spaceL,
        end: DesignTokens.spaceS,
      ),
      child: Row(
        children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final filter in primary)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(
                        end: DesignTokens.spaceS,
                      ),
                      child: Semantics(
                        button: true,
                        selected: value == filter,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => onChanged(filter),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              vertical: DesignTokens.spaceS,
                            ),
                            child: AnimatedContainer(
                              duration: DesignTokens.durationFast,
                              padding: const EdgeInsets.symmetric(
                                horizontal: DesignTokens.spaceM,
                                vertical: 7,
                              ),
                              decoration: BoxDecoration(
                                color: background(filter),
                                borderRadius: DesignTokens.borderRadiusXl,
                              ),
                              child: label(filter),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          PopupMenuButton<InboxFilter>(
            tooltip: l10n.inboxToolsFilters,
            icon: const Icon(CupertinoIcons.slider_horizontal_3, size: 20),
            initialValue: value,
            onSelected: onChanged,
            itemBuilder: (context) => [
              for (final option in options)
                CheckedPopupMenuItem(
                  value: option,
                  checked: option == value,
                  child: label(option, menu: true),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
