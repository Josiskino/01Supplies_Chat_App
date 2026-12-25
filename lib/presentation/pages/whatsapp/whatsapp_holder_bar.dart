import 'package:flutter/material.dart';

import '../../../config/theme/design_tokens.dart';
import '../../../core/whatsapp/whatsapp_holder.dart';

/// Who answers the customer, and what the agent can do about it.
class WhatsAppHolderBar extends StatelessWidget {
  const WhatsAppHolderBar({
    super.key,
    required this.holder,
    required this.canTakeOver,
    required this.canResume,
    this.onTakeOver,
    this.onResume,
  });

  final WhatsAppHolder holder;
  final bool canTakeOver;
  final bool canResume;
  final VoidCallback? onTakeOver;
  final VoidCallback? onResume;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final waiting = holder.kind == WhatsAppHolderKind.waiting;
    final accent = waiting
        ? (colors.brightness == Brightness.dark
              ? const Color(0xFFFFB95C)
              : const Color(0xFF9A5B00))
        : DesignTokens.getTextColorWithOpacity(context, .7);
    final mine = holder.kind == WhatsAppHolderKind.me;
    final resume = canResume
        ? TextButton(
            onPressed: onResume,
            child: Text(mine ? 'Rendre la main à l’IA' : 'Rendre à l’IA'),
          )
        : null;
    return Semantics(
      container: true,
      liveRegion: true,
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, mine ? 4 : 10, 16, mine ? 0 : 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  switch (holder.kind) {
                    WhatsAppHolderKind.assistant => Icons.auto_awesome_outlined,
                    WhatsAppHolderKind.waiting => Icons.schedule,
                    WhatsAppHolderKind.closed => Icons.check_circle_outline,
                    WhatsAppHolderKind.me => Icons.pan_tool_outlined,
                    _ => Icons.person_outline,
                  },
                  size: 16,
                  color: accent,
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    mine ? holder.label : holder.sentence,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: accent,
                      fontWeight: waiting ? FontWeight.w600 : null,
                    ),
                  ),
                ),
                if (mine && resume != null) ...[
                  const SizedBox(width: 4),
                  resume,
                ],
              ],
            ),
            if (!mine && (canTakeOver || resume != null)) ...[
              const SizedBox(height: 8),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                runSpacing: 4,
                children: [
                  if (canTakeOver)
                    FilledButton.icon(
                      onPressed: onTakeOver,
                      icon: const Icon(Icons.pan_tool_outlined),
                      label: Text(holder.takeOver),
                    ),
                  ?resume,
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
