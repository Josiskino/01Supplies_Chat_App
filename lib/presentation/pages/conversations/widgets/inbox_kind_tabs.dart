import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../../../config/theme/design_tokens.dart';
import '../../../../core/utils/localization_helper.dart';

/// Matches the sliding segmented control used by the client app's favorites.
class InboxKindTabs extends StatelessWidget {
  const InboxKindTabs({
    super.key,
    required this.supportSelected,
    this.onWhatsApp,
    this.whatsappSelected = false,
    this.whatsappUnread = false,
    required this.supportUnread,
    required this.directUnread,
    required this.onChanged,
  });

  final VoidCallback? onWhatsApp;
  final bool whatsappSelected;
  final bool whatsappUnread;
  final bool? supportSelected;
  final bool supportUnread;
  final bool directUnread;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = LocalizationHelper.of(context);
    Widget label(bool? support, bool selected) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Flexible(
            child: Text(
              support == null
                  ? 'Wattisend'
                  : support
                  ? l10n.inboxSupportTab
                  : l10n.inboxDirectTab,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: selected
                    ? theme.colorScheme.onPrimary
                    : theme.colorScheme.onSurface,
              ),
            ),
          ),
          if (switch (support) {
            null => whatsappUnread,
            true => supportUnread,
            false => directUnread,
          }) ...[
            const SizedBox(width: 6),
            _UnreadDot(
              key: ValueKey(switch (support) {
                null => 'whatsapp-unread',
                true => 'support-unread',
                false => 'direct-unread',
              }),
            ),
          ],
        ],
      ),
    );
    Widget control<T extends Object>(
      T? value,
      Map<T, Widget> children,
      ValueChanged<T> change,
    ) => CupertinoSlidingSegmentedControl<T>(
      groupValue: value,
      backgroundColor: DesignTokens.getSubtleBackground(context, opacity: 0.12),
      thumbColor: theme.colorScheme.primary,
      padding: const EdgeInsets.all(4),
      children: children,
      onValueChanged: (v) {
        if (v != null) change(v);
      },
    );
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: DesignTokens.spaceL,
        vertical: DesignTokens.spaceM,
      ),
      child: SizedBox(
        width: double.infinity,
        child: onWhatsApp == null
            ? control<bool>(supportSelected, {
                for (final v in [true, false])
                  v: label(v, v == supportSelected),
              }, onChanged)
            : control<int>(
                whatsappSelected
                    ? 2
                    : supportSelected == true
                    ? 0
                    : 1,
                {
                  2: label(null, whatsappSelected),
                  0: label(true, !whatsappSelected && supportSelected == true),
                  1: label(
                    false,
                    !whatsappSelected && supportSelected == false,
                  ),
                },
                (v) {
                  if (v == 2) {
                    onWhatsApp!();
                  } else {
                    onChanged(v == 0);
                  }
                },
              ),
      ),
    );
  }
}

class _UnreadDot extends StatefulWidget {
  const _UnreadDot({super.key});
  @override
  State<_UnreadDot> createState() => _UnreadDotState();
}

class _UnreadDotState extends State<_UnreadDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 850),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.stop();
      _controller.value = 1;
    } else {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: LocalizationHelper.of(context).inboxUnreadMessages,
    child: FadeTransition(
      opacity: Tween<double>(begin: .35, end: 1).animate(_controller),
      child: Container(
        width: 7,
        height: 7,
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.error,
          shape: BoxShape.circle,
        ),
      ),
    ),
  );
}
