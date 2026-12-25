import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';

import '../../../../config/theme/design_tokens.dart';
import '../../../../core/utils/localization_helper.dart';

/// The pinned message, under the header: a tap goes to it.
class PinnedMessageBar extends StatelessWidget {
  const PinnedMessageBar({
    super.key,
    required this.text,
    required this.onOpen,
    required this.onUnpin,
  });

  final String text;
  final VoidCallback onOpen;
  final VoidCallback onUnpin;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.primary.withValues(alpha: 0.06),
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.only(left: 16),
          child: Row(
            children: [
              Icon(
                CupertinoIcons.pin_fill,
                size: 16,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium,
                ),
              ),
              IconButton(
                tooltip: LocalizationHelper.of(context).threadToolsUnpin,
                icon: const Icon(CupertinoIcons.pin_slash, size: 17),
                onPressed: onUnpin,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Goes from one search result to the next inside the thread.
class SearchHitBar extends StatelessWidget {
  const SearchHitBar({
    super.key,
    required this.index,
    required this.count,
    required this.onSelect,
    required this.onSearch,
    required this.onClose,
  });

  final int index;
  final int count;
  final ValueChanged<int> onSelect;
  final VoidCallback onSearch;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final l = LocalizationHelper.of(context);
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      child: Row(
        children: [
          IconButton(
            onPressed: onClose,
            tooltip: l.cancel,
            icon: const Icon(Icons.close),
          ),
          Expanded(
            child: Text('${index + 1} / $count', textAlign: TextAlign.center),
          ),
          IconButton(
            onPressed: index + 1 < count ? () => onSelect(index + 1) : null,
            tooltip: l.threadToolsPrevious,
            icon: const Icon(Icons.keyboard_arrow_up),
          ),
          IconButton(
            onPressed: index > 0 ? () => onSelect(index - 1) : null,
            tooltip: l.threadToolsNext,
            icon: const Icon(Icons.keyboard_arrow_down),
          ),
          IconButton(
            onPressed: onSearch,
            tooltip: l.threadToolsSearch,
            icon: const Icon(Icons.search),
          ),
        ],
      ),
    );
  }
}

/// Marks where the messages not read yet start.
class UnreadDivider extends StatelessWidget {
  const UnreadDivider({super.key, required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final line = Expanded(
      child: Divider(color: theme.colorScheme.onSurface.withValues(alpha: .16)),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
      child: Row(
        children: [
          line,
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Text(
              '${LocalizationHelper.of(context).threadToolsUnread} · $count',
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.primary,
              ),
            ),
          ),
          line,
        ],
      ),
    );
  }
}

/// Back to the newest message, with what arrived meanwhile.
class JumpToLatestButton extends StatelessWidget {
  const JumpToLatestButton({
    super.key,
    required this.newCount,
    required this.onPressed,
  });

  final int newCount;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      shape: const CircleBorder(),
      color: colors.surface.withValues(alpha: .72),
      surfaceTintColor: Colors.transparent,
      elevation: 2,
      shadowColor: Colors.black.withValues(alpha: .18),
      child: Badge(
        isLabelVisible: newCount > 0,
        label: Text(newCount > 99 ? '99+' : '$newCount'),
        backgroundColor: colors.primary,
        textColor: colors.onPrimary,
        child: IconButton(
          tooltip: LocalizationHelper.of(context).threadToolsBottom,
          icon: const Icon(Icons.keyboard_arrow_down_rounded),
          onPressed: onPressed,
        ),
      ),
    );
  }
}

/// Points out the message the reader was taken to.
class HighlightedMessage extends StatelessWidget {
  const HighlightedMessage({
    super.key,
    required this.child,
    required this.active,
  });

  final Widget child;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: DesignTokens.durationSlow,
      curve: Curves.easeOut,
      decoration: BoxDecoration(
        color: active
            ? Theme.of(context).colorScheme.primary.withValues(alpha: 0.14)
            : Colors.transparent,
        borderRadius: DesignTokens.borderRadiusM,
      ),
      child: child,
    );
  }
}
