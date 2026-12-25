import 'package:flutter/material.dart';

import '../../../../core/utils/localization_helper.dart';
import '../../../widgets/section_app_bar_title.dart';
import '../forward_messages_screen.dart';

/// Replaces the header of a thread while messages are being picked.
class SelectionHeader extends StatelessWidget {
  const SelectionHeader({
    super.key,
    required this.count,
    required this.onCancel,
  });

  final int count;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l = LocalizationHelper.of(context);
    return Material(
      color: theme.appBarTheme.backgroundColor,
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          height: kToolbarHeight,
          child: Row(
            children: [
              IconButton(
                tooltip: l.cancel,
                onPressed: onCancel,
                icon: Icon(Icons.close, color: theme.colorScheme.onSurface),
              ),
              Expanded(
                child: SectionAppBarTitle(title: l.chatForwardCount(count)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Replaces the composer: what to do with the picked messages.
class SelectionForwardBar extends StatelessWidget {
  const SelectionForwardBar({
    super.key,
    required this.count,
    required this.onForward,
    this.busy = false,
  });

  final int count;
  final VoidCallback onForward;

  /// The files of the messages are being fetched.
  final bool busy;

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      child: SizedBox(
        width: double.infinity,
        child: FilledButton.icon(
          onPressed: busy ? null : onForward,
          icon: busy
              ? const SizedBox.square(
                  dimension: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(ForwardMessagesScreen.forwardIcon, size: 18),
          label: Text('${LocalizationHelper.of(context).chatForward} ($count)'),
        ),
      ),
    ),
  );
}

/// A message that can be picked: the whole row answers the tap.
class SelectableMessage extends StatelessWidget {
  const SelectableMessage({
    super.key,
    required this.selected,
    required this.onToggle,
    required this.child,
  });

  final bool selected;
  final VoidCallback onToggle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onToggle,
        onLongPress: onToggle,
        child: ColoredBox(
          color: selected
              ? colors.primary.withValues(alpha: 0.11)
              : Colors.transparent,
          child: Row(
            children: [
              const SizedBox(width: 8),
              Icon(
                selected ? Icons.check_circle : Icons.radio_button_unchecked,
                color: selected ? colors.primary : colors.onSurfaceVariant,
                size: 20,
              ),
              Expanded(child: IgnorePointer(child: child)),
            ],
          ),
        ),
      ),
    );
  }
}
