import 'package:supplies_calls/support.dart';

import '../../../core/calls/agent_calls.dart';
import '../../../core/l10n/generated/app_localizations.dart';
import '../../../core/whatsapp/whatsapp_repository.dart';
import '../../../core/whatsapp/whatsapp_store.dart';

/// How a call reads in the history list, relative to the viewer.
enum CallHistoryKind {
  /// Still ringing or in progress.
  ongoing,

  /// Customer call answered by an agent.
  incoming,

  /// Callback the customer picked up.
  outgoing,

  /// Customer call nobody answered (spec §1.5 predicate).
  missed,

  /// Declined: an offer the viewer turned down, or a callback the customer
  /// refused.
  declined,

  /// Callback the customer never picked up.
  noAnswer,
}

/// Agent-facing copy for support calls. Raw error codes and end reasons never
/// reach the screen: every value maps to a translated sentence.
abstract final class CallCopy {
  static String error(AppLocalizations l10n, String code) => switch (code) {
    'unauthorized' => l10n.callErrorUnauthorized,
    'forbidden' => l10n.callErrorForbidden,
    'unavailable' => l10n.callErrorUnavailable,
    'busy' => l10n.callErrorBusy,
    'already_taken' => l10n.callErrorAlreadyTaken,
    'not_found' => l10n.callErrorNotFound,
    'not_accepted' => l10n.callErrorNotAccepted,
    'network' => l10n.callErrorNetwork,
    'audio' => l10n.callErrorAudio,
    'microphone_permission' => l10n.callsMicrophoneRequired,
    'disabled' => l10n.callErrorDisabled,
    'rate_limited' => l10n.callErrorRateLimited,
    'other_device' => l10n.callErrorOtherDevice,
    _ => l10n.callErrorGeneric,
  };

  /// How a terminal call ended, relative to the viewer. Null while active or
  /// when the server gave no reason.
  static String? endReason(
    AppLocalizations l10n,
    SupportCall call, {
    String? viewerId,
  }) => switch (supportCallOutcome(call, viewerId)) {
    SupportCallOutcome.ongoing || SupportCallOutcome.unknown => null,
    SupportCallOutcome.endedByYou => l10n.callEndReasonEndedByYou,
    SupportCallOutcome.endedByPeer => l10n.callEndReasonEndedByPeer,
    SupportCallOutcome.peerLeft => l10n.callEndReasonPeerLeft,
    SupportCallOutcome.network => l10n.callEndReasonNetwork,
    SupportCallOutcome.audioFailed => l10n.callEndReasonAudioFailed,
    SupportCallOutcome.timeout => l10n.callEndReasonTimeout,
    SupportCallOutcome.noAgent => l10n.callEndReasonNoAgent,
    SupportCallOutcome.declined => l10n.callEndReasonDeclined,
    SupportCallOutcome.cancelled => l10n.callEndReasonCancelled,
    SupportCallOutcome.serverRestart => l10n.callEndReasonServerRestart,
    SupportCallOutcome.otherDevice => l10n.callEndReasonOtherDevice,
    SupportCallOutcome.revoked => l10n.callEndReasonRevoked,
    SupportCallOutcome.microphone => l10n.callEndReasonMicrophone,
  };

  static String role(AppLocalizations l10n, String role) =>
      switch (role.split('.').last) {
        'client' || 'customer' => l10n.callRoleClient,
        'driver' => l10n.callRoleDriver,
        'vendor' => l10n.callRoleVendor,
        final other => other,
      };

  static String duration(AppLocalizations l10n, Duration duration) {
    final seconds = duration.inSeconds < 0 ? 0 : duration.inSeconds;
    final minutes = seconds ~/ 60;
    return minutes == 0
        ? l10n.callDurationSeconds(seconds)
        : l10n.callDurationMinutes(minutes, seconds % 60);
  }

  /// Status as seen by an agent. [viewerId] decides whether an unanswered
  /// call counts as missed for this agent.
  static String status(
    AppLocalizations l10n,
    SupportCall call, {
    String? viewerId,
  }) => switch (call.status) {
    SupportCallStatus.ringing =>
      call.isCallback ? l10n.callStatusRinging : l10n.callStatusIncomingRinging,
    SupportCallStatus.accepted =>
      call.isCallback
          ? l10n.callStatusInProgress
          : l10n.callStatusIncomingInProgress,
    SupportCallStatus.rejected => l10n.callStatusDeclined,
    SupportCallStatus.cancelled => l10n.callStatusCancelled,
    SupportCallStatus.expired =>
      call.isCallback
          ? l10n.callStatusNoAnswer
          : call.acceptedAt == null && call.agentId == null
          ? l10n.callStatusMissed
          : l10n.callStatusAnswered,
    SupportCallStatus.unavailable => l10n.callStatusUnavailable,
    SupportCallStatus.ended =>
      call.connectedAt == null || call.isCallback
          ? l10n.callStatusEnded
          : l10n.callStatusIncomingEnded,
  };

  /// Classifies [call] for the history row.
  static CallHistoryKind historyKind(SupportCall call, {String? viewerId}) {
    if (call.isActive) return CallHistoryKind.ongoing;
    if (call.isCallback) {
      if (call.connectedAt != null || call.acceptedAt != null) {
        return CallHistoryKind.outgoing;
      }
      return call.status == SupportCallStatus.rejected
          ? CallHistoryKind.declined
          : CallHistoryKind.noAnswer;
    }
    if (supportCallMissedFor(call, viewerId)) return CallHistoryKind.missed;
    if (call.acceptedAt == null) return CallHistoryKind.declined;
    return CallHistoryKind.incoming;
  }

  /// Classifies a WhatsApp call as Wattisend reports it.
  static CallHistoryKind whatsAppKind(WhatsAppRow call) {
    if (call['ended_at'] == null) return CallHistoryKind.ongoing;
    final outgoing = call['direction'] == 'outbound';
    if (call['answered_at'] != null) {
      return outgoing ? CallHistoryKind.outgoing : CallHistoryKind.incoming;
    }
    if (WhatsAppRepository.isMissedCall(call)) return CallHistoryKind.missed;
    return call['state'] == 'declined'
        ? CallHistoryKind.declined
        : CallHistoryKind.noAnswer;
  }

  /// [kind] in one or two words.
  static String kindLabel(AppLocalizations l10n, CallHistoryKind kind) =>
      switch (kind) {
        CallHistoryKind.ongoing => l10n.callStatusInProgress,
        CallHistoryKind.incoming => l10n.callDirectionIncoming,
        CallHistoryKind.outgoing => l10n.callDirectionOutgoing,
        CallHistoryKind.missed => l10n.callStatusMissed,
        CallHistoryKind.declined => l10n.callStatusDeclined,
        CallHistoryKind.noAnswer => l10n.callStatusNoAnswer,
      };

  /// One or two words for the history row: verbose end reasons stay on the
  /// call screen.
  static String historyLabel(
    AppLocalizations l10n,
    SupportCall call, {
    String? viewerId,
  }) => switch (historyKind(call, viewerId: viewerId)) {
    CallHistoryKind.ongoing => status(l10n, call, viewerId: viewerId),
    final kind => kindLabel(l10n, kind),
  };

  /// Time column of the history: the hour today, "Yesterday", then the day
  /// and month (and the year when it is not the current one).
  static String historyTime(
    AppLocalizations l10n,
    DateTime createdAt, {
    DateTime? now,
  }) {
    final date = createdAt.toLocal();
    final current = (now ?? DateTime.now()).toLocal();
    final day = DateTime(date.year, date.month, date.day);
    final today = DateTime(current.year, current.month, current.day);
    String two(int value) => value.toString().padLeft(2, '0');
    if (day == today) return '${two(date.hour)}:${two(date.minute)}';
    if (day == DateTime(today.year, today.month, today.day - 1)) {
      return l10n.callsYesterday;
    }
    final base = '${two(date.day)}/${two(date.month)}';
    return date.year == current.year ? base : '$base/${two(date.year % 100)}';
  }
}
