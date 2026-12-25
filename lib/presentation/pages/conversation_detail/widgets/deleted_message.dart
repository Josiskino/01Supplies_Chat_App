import 'package:flutter/material.dart';

import '../../../../config/theme/design_tokens.dart';
import '../../../../core/utils/chat_date_formatter.dart';
import '../../../../core/utils/localization_helper.dart';

/// What stays of a deleted message: its place, and when it was removed.
class DeletedMessage extends StatelessWidget {
  const DeletedMessage({
    super.key,
    required this.outgoing,
    required this.sentAt,
    this.deletedAt,
  });

  final bool outgoing;
  final DateTime? sentAt;
  final DateTime? deletedAt;

  @override
  Widget build(BuildContext context) {
    final muted = DesignTokens.getTextColorWithOpacity(context, 0.55);
    final style = Theme.of(context).textTheme.bodySmall?.copyWith(color: muted);
    return Align(
      alignment: outgoing ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: DesignTokens.getTextColorWithOpacity(context, 0.12),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.block, size: 14, color: muted),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                LocalizationHelper.of(context).chatMessageDeleted,
                style: style?.copyWith(fontStyle: FontStyle.italic),
              ),
            ),
            if (_time() case final time?) ...[
              const SizedBox(width: 10),
              Text(time, style: style?.copyWith(fontSize: 11)),
            ],
          ],
        ),
      ),
    );
  }

  /// The day too, when the message was removed later than the day it shows in.
  String? _time() {
    final at = deletedAt;
    if (at == null) return null;
    final time = ChatDateFormatter.timeLabel(at);
    final sent = sentAt;
    if (sent == null ||
        ChatDateFormatter.dayKey(sent) == ChatDateFormatter.dayKey(at)) {
      return time;
    }
    String two(int value) => value.toString().padLeft(2, '0');
    return '${two(at.day)}/${two(at.month)} $time';
  }
}
