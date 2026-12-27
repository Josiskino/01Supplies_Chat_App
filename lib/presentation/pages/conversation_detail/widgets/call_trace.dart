import 'package:flutter/material.dart';
import 'package:supplies_calls/support.dart';

import '../../../../config/theme/design_tokens.dart';
import '../../../../core/utils/chat_date_formatter.dart';
import '../../../../core/utils/localization_helper.dart';
import '../../../../core/whatsapp/whatsapp_store.dart';
import '../../calls/call_copy.dart';
import 'sticky_date_list.dart';

/// A finished call, as a thread shows it between its messages.
class CallTrace {
  const CallTrace({
    required this.id,
    required this.at,
    required this.kind,
    required this.outgoing,
    this.duration,
  });

  factory CallTrace.support(SupportCall call, {String? viewerId}) => CallTrace(
    id: call.id,
    at: call.createdAt.toLocal(),
    kind: CallCopy.historyKind(call, viewerId: viewerId),
    outgoing: call.isCallback,
    duration: call.connectedAt == null || call.endedAt == null
        ? null
        : call.durationAt(call.endedAt!),
  );

  factory CallTrace.whatsapp(WhatsAppRow call) {
    final seconds = call['duration_seconds'];
    return CallTrace(
      id: call['id'] as String,
      at:
          DateTime.tryParse(call['at']?.toString() ?? '')?.toLocal() ??
          DateTime.now(),
      kind: CallCopy.whatsAppKind(call),
      outgoing: call['direction'] == 'outbound',
      duration: call['answered_at'] != null && seconds is int
          ? Duration(seconds: seconds)
          : null,
    );
  }

  final String id;
  final DateTime at;
  final CallHistoryKind kind;

  /// Placed by the team: shown on its side, like its messages.
  final bool outgoing;
  final Duration? duration;
}

/// Puts [calls] at their time between [messages], oldest first.
///
/// Calls older than what is loaded wait for these messages: [complete] tells
/// that the thread starts here.
List<DatedMessage> withCallTraces(
  List<DatedMessage> messages,
  Iterable<CallTrace> calls, {
  required bool complete,
  required Widget Function(CallTrace call) build,
}) {
  final first = messages.firstOrNull?.sentAt;
  final waiting = [
    for (final call in calls)
      if (complete || first == null || !call.at.isBefore(first)) call,
  ]..sort((a, b) => a.at.compareTo(b.at));
  if (waiting.isEmpty) return messages;
  final merged = <DatedMessage>[];
  var next = 0;
  void place(CallTrace call) =>
      merged.add(DatedMessage(sentAt: call.at, child: build(call)));
  for (final message in messages) {
    while (next < waiting.length && waiting[next].at.isBefore(message.sentAt)) {
      place(waiting[next++]);
    }
    merged.add(message);
  }
  waiting.skip(next).forEach(place);
  return merged;
}

/// The call bubble: what happened, how long it lasted, at what time.
class CallTraceBubble extends StatelessWidget {
  const CallTraceBubble({super.key, required this.call, this.onCall});

  final CallTrace call;

  /// Calls this person again.
  final VoidCallback? onCall;

  @override
  Widget build(BuildContext context) {
    final l = LocalizationHelper.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final missed = call.kind == CallHistoryKind.missed;
    final reached =
        call.kind == CallHistoryKind.incoming ||
        call.kind == CallHistoryKind.outgoing;
    final accent = missed
        ? colors.error
        : reached
        ? const Color(0xFF2EB872)
        : DesignTokens.getTextColorWithOpacity(context, 0.6);
    final muted = DesignTokens.getTextColorWithOpacity(context, 0.6);
    final detail = switch (call.kind) {
      CallHistoryKind.missed => onCall == null ? null : l.callTraceCallBack,
      CallHistoryKind.declined => l.callStatusDeclined,
      CallHistoryKind.noAnswer => l.callStatusNoAnswer,
      _ => switch (call.duration) {
        final duration? => CallCopy.duration(l, duration),
        null => null,
      },
    };
    return Align(
      alignment: call.outgoing ? Alignment.centerRight : Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: Material(
          color: dark ? const Color(0xFF2C2C34) : Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(
              color: DesignTokens.getTextColorWithOpacity(context, 0.08),
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onCall,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 14, 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircleAvatar(
                    radius: 18,
                    backgroundColor: accent.withValues(alpha: 0.14),
                    child: Icon(
                      missed
                          ? Icons.phone_missed_rounded
                          : call.outgoing
                          ? Icons.phone_forwarded_rounded
                          : Icons.phone_callback_rounded,
                      size: 18,
                      color: accent,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          missed ? l.callTraceMissed : l.callTraceVoice,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (detail != null)
                          Text(
                            detail,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: muted,
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 14),
                  Text(
                    ChatDateFormatter.timeLabel(call.at),
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 11,
                      color: muted,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
