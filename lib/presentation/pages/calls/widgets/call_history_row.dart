import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:supplies_calls/support.dart';

import '../../../../config/theme/apple_type.dart';
import '../../../../config/theme/design_tokens.dart';
import '../../../../core/utils/localization_helper.dart';
import '../../../../core/whatsapp/whatsapp_store.dart';
import '../../../../domain/entity/auth/user_role.dart';
import '../../../widgets/inbox/conversation_title.dart';
import '../../../widgets/inbox/inbox_avatar.dart';
import '../../whatsapp/whatsapp_message_view.dart'
    show whatsAppDate, whatsAppName;
import '../call_copy.dart';

/// One support call of the history.
class SupportCallHistoryRow extends StatelessWidget {
  const SupportCallHistoryRow({
    super.key,
    required this.call,
    this.viewerId,
    this.onOpenConversation,
    this.onCallback,
    this.reserveCallbackSlot = false,
    this.appleTypography = false,
    this.now,
  });

  final SupportCall call;
  final String? viewerId;
  final VoidCallback? onOpenConversation;

  /// Calls the participant back on the same support conversation.
  final VoidCallback? onCallback;
  final bool reserveCallbackSlot;
  final bool appleTypography;
  final DateTime? now;

  static UserRole? roleOf(String role) => switch (role.split('.').last) {
    'client' || 'customer' => UserRole.client,
    'driver' || 'delivery' => UserRole.delivery,
    'vendor' => UserRole.vendor,
    _ => null,
  };

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationHelper.of(context);
    final kind = CallCopy.historyKind(call, viewerId: viewerId);
    final agent = switch (kind) {
      CallHistoryKind.incoming ||
      CallHistoryKind.outgoing ||
      CallHistoryKind.ongoing ||
      CallHistoryKind.noAnswer => _agentLabel(l10n.callsByYou),
      _ => null,
    };
    return CallHistoryRow(
      id: call.id,
      name: call.caller.name,
      avatarUrl: call.caller.avatarUrl,
      role: roleOf(call.caller.role),
      reference: call.context.reference.trim(),
      kind: kind,
      at: call.createdAt,
      detail: [
        CallCopy.historyLabel(l10n, call, viewerId: viewerId),
        if (call.connectedAt != null && call.endedAt != null)
          CallCopy.duration(l10n, call.durationAt(call.endedAt!)),
        ?agent,
      ].join(' · '),
      onOpenConversation: onOpenConversation,
      onCallback: onCallback,
      reserveCallbackSlot: reserveCallbackSlot,
      appleTypography: appleTypography,
      now: now,
    );
  }

  /// Agent who answered (incoming) or launched (callback) the call.
  String? _agentLabel(String you) {
    final name = call.agentName?.trim();
    if (viewerId != null && call.agentId == viewerId) return you;
    if (name == null || name.isEmpty) return null;
    return name;
  }
}

/// One WhatsApp call of the history: the same row, with the Wattisend badge.
class WhatsAppCallHistoryRow extends StatelessWidget {
  const WhatsAppCallHistoryRow({
    super.key,
    required this.call,
    this.onOpenConversation,
    this.onCallback,
    this.reserveCallbackSlot = false,
    this.appleTypography = false,
  });

  final WhatsAppRow call;
  final VoidCallback? onOpenConversation;
  final VoidCallback? onCallback;
  final bool reserveCallbackSlot;
  final bool appleTypography;

  static String nameOf(WhatsAppRow call) =>
      whatsAppName((call['name'] ?? call['phone'])?.toString() ?? 'WhatsApp');

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationHelper.of(context);
    final kind = CallCopy.whatsAppKind(call);
    final seconds = call['duration_seconds'];
    return CallHistoryRow(
      id: call['id'] as String,
      name: nameOf(call),
      whatsapp: true,
      kind: kind,
      at: whatsAppDate(call['at']) ?? DateTime.now(),
      detail: [
        CallCopy.kindLabel(l10n, kind),
        if (call['answered_at'] != null && seconds is int)
          CallCopy.duration(l10n, Duration(seconds: seconds)),
        // Nobody took a missed call.
        if (call['mine'] == true && kind != CallHistoryKind.missed)
          l10n.callsByYou,
      ].join(' · '),
      onOpenConversation: onOpenConversation,
      onCallback: onCallback,
      reserveCallbackSlot: reserveCallbackSlot,
      appleTypography: appleTypography,
    );
  }
}

/// One call of the history, laid out like an inbox conversation row.
///
/// - avatar with its role badge (the same [InboxAvatar] as the inbox);
/// - name, then the order reference in grey, then the time;
/// - one muted line: direction icon, short status, duration when answered,
///   and the agent who answered or launched the call;
/// - a round call-back button on the trailing edge.
///
/// Missed calls are the only ones painted red, iOS style.
class CallHistoryRow extends StatelessWidget {
  const CallHistoryRow({
    super.key,
    required this.id,
    required this.name,
    required this.kind,
    required this.detail,
    required this.at,
    this.avatarUrl,
    this.role,
    this.whatsapp = false,
    this.reference = '',
    this.onOpenConversation,
    this.onCallback,
    this.reserveCallbackSlot = false,
    this.appleTypography = false,
    this.now,
  });

  final String id;
  final String name;
  final String? avatarUrl;
  final UserRole? role;
  final bool whatsapp;

  /// Order the call is about, if any.
  final String reference;
  final CallHistoryKind kind;
  final String detail;
  final DateTime at;
  final VoidCallback? onOpenConversation;
  final VoidCallback? onCallback;

  /// Keeps the call-back column even on rows that cannot call back, so the
  /// times of every row stay aligned.
  final bool reserveCallbackSlot;

  /// Uses the iOS type ramp, like the inbox rows on Apple platforms.
  final bool appleTypography;

  /// Clock used for the time column; defaults to now.
  final DateTime? now;

  static const double callbackButtonSize = 40;

  static const Color _answeredColor = Color(0xFF2EB872);

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationHelper.of(context);
    final theme = Theme.of(context);
    final missed = kind == CallHistoryKind.missed;
    final muted = DesignTokens.getTextColorWithOpacity(
      context,
      DesignTokens.inboxMutedOpacity,
    );

    final base = theme.textTheme.bodyMedium ?? const TextStyle();
    final nameStyle = base
        .merge(
          appleTypography
              ? AppleType.headline.copyWith(fontSize: 16, height: 21 / 16)
              : null,
        )
        .copyWith(
          fontSize: 16,
          height: 21 / 16,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.2,
          color: missed ? theme.colorScheme.error : theme.colorScheme.onSurface,
        );
    final referenceStyle = nameStyle.copyWith(
      fontSize: 13,
      fontWeight: FontWeight.w400,
      letterSpacing: 0,
      color: muted,
    );
    final detailStyle = base
        .merge(appleTypography ? AppleType.subheadline : null)
        .copyWith(
          fontSize: 14,
          height: 20 / 14,
          fontWeight: FontWeight.w400,
          letterSpacing: 0,
          color: muted,
        );
    final timeStyle = base.copyWith(
      fontSize: 12.5,
      height: 1.3,
      fontWeight: FontWeight.w400,
      letterSpacing: 0,
      fontFeatures: const [FontFeature.tabularFigures()],
      color: DesignTokens.getTextColorWithOpacity(
        context,
        DesignTokens.inboxFaintOpacity,
      ),
    );

    final (icon, iconColor) = switch (kind) {
      CallHistoryKind.ongoing => (Icons.phone_in_talk_rounded, _answeredColor),
      CallHistoryKind.incoming => (Icons.call_received_rounded, _answeredColor),
      CallHistoryKind.outgoing => (
        Icons.call_made_rounded,
        theme.colorScheme.primary,
      ),
      CallHistoryKind.missed => (
        Icons.call_missed_rounded,
        theme.colorScheme.error,
      ),
      CallHistoryKind.declined => (
        Icons.call_end_rounded,
        theme.colorScheme.error,
      ),
      CallHistoryKind.noAnswer => (Icons.call_missed_outgoing_rounded, muted),
    };

    final content = Row(
      children: [
        InboxAvatar(
          name: name,
          avatarUrl: avatarUrl,
          role: role,
          whatsapp: whatsapp,
          size: DesignTokens.inboxAvatarMobile,
          badgeSize: DesignTokens.inboxRoleBadgeMobile,
          ringColor: theme.scaffoldBackgroundColor,
        ),
        const SizedBox(width: DesignTokens.spaceM),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Expanded(
                    child: ConversationTitle(
                      name: name,
                      orderNumber: reference.isEmpty ? null : reference,
                      nameStyle: nameStyle,
                      orderStyle: referenceStyle,
                      // Narrow phones keep more room for the name.
                      maxOrderShare: MediaQuery.sizeOf(context).width < 375
                          ? 0.45
                          : 0.6,
                    ),
                  ),
                  const SizedBox(width: DesignTokens.spaceS),
                  Text(
                    CallCopy.historyTime(l10n, at, now: now),
                    key: ValueKey('call-time-$id'),
                    style: timeStyle,
                    maxLines: 1,
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Text.rich(
                TextSpan(
                  children: [
                    WidgetSpan(
                      alignment: PlaceholderAlignment.middle,
                      child: Padding(
                        padding: const EdgeInsetsDirectional.only(end: 4),
                        child: Icon(
                          icon,
                          key: ValueKey('call-kind-${kind.name}'),
                          size: 15,
                          color: iconColor,
                        ),
                      ),
                    ),
                    TextSpan(text: detail),
                  ],
                ),
                key: ValueKey('call-detail-$id'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: detailStyle,
              ),
            ],
          ),
        ),
        if (onCallback != null || reserveCallbackSlot) ...[
          const SizedBox(width: DesignTokens.spaceS),
          SizedBox.square(
            dimension: callbackButtonSize,
            child: onCallback == null
                ? null
                : _CallbackButton(
                    key: ValueKey('callback-$id'),
                    tooltip: l10n.callCallback,
                    onPressed: onCallback!,
                  ),
          ),
        ],
      ],
    );

    // Explicit `Material`: `InkWell` needs one to paint, and the Cupertino
    // shell provides none.
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onOpenConversation,
        splashFactory: appleTypography ? NoSplash.splashFactory : null,
        highlightColor: DesignTokens.getTextColorWithOpacity(context, 0.06),
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(
            DesignTokens.spaceL,
            DesignTokens.spaceS + 2,
            DesignTokens.spaceM,
            DesignTokens.spaceS + 2,
          ),
          child: content,
        ),
      ),
    );
  }
}

/// Round, brand-tinted phone button. The label lives in the tooltip and the
/// semantics, not on screen.
class _CallbackButton extends StatelessWidget {
  const _CallbackButton({
    super.key,
    required this.tooltip,
    required this.onPressed,
  });

  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    return Tooltip(
      message: tooltip,
      excludeFromSemantics: true,
      child: Semantics(
        container: true,
        button: true,
        label: tooltip,
        onTap: onPressed,
        excludeSemantics: true,
        child: Material(
          color: primary.withValues(alpha: isDark ? 0.22 : 0.1),
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onPressed,
            child: Center(
              child: Icon(CupertinoIcons.phone_fill, size: 18, color: primary),
            ),
          ),
        ),
      ),
    );
  }
}
