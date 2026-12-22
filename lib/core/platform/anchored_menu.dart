import 'package:flutter/material.dart';

import 'platform_ui.dart';

/// Opens [actions] as a menu laid over the button that [anchor] belongs to.
///
/// The menu covers the button and lines up with its right edge, like the
/// overflow menu of a native messenger. Items are plain text: icons belong to
/// the long-press menu of a message, where they help to tell actions apart at
/// a glance; in an overflow menu they only lengthened every line.
Future<void> showAnchoredMenu({
  required BuildContext anchor,
  required List<PlatformMenuAction> actions,
}) async {
  final button = anchor.findRenderObject();
  final overlay = Overlay.of(anchor).context.findRenderObject();
  if (button is! RenderBox || overlay is! RenderBox || actions.isEmpty) return;
  final origin = button.localToGlobal(Offset.zero, ancestor: overlay);
  final theme = Theme.of(anchor);
  final selected = await showMenu<PlatformMenuAction>(
    context: anchor,
    position: RelativeRect.fromRect(
      origin & button.size,
      Offset.zero & overlay.size,
    ),
    constraints: const BoxConstraints(minWidth: 200, maxWidth: 280),
    items: [
      for (final action in actions)
        PopupMenuItem<PlatformMenuAction>(
          value: action,
          height: 48,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  action.label,
                  style: action.isDestructive
                      ? TextStyle(color: theme.colorScheme.error)
                      : null,
                ),
              ),
              if (action.isSelected)
                Icon(
                  Icons.check_rounded,
                  size: 20,
                  color: theme.colorScheme.onSurface,
                ),
            ],
          ),
        ),
    ],
  );
  selected?.onPressed();
}
