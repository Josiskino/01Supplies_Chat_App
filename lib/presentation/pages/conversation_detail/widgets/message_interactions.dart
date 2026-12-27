import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:iconsax/iconsax.dart';
import '../../../../config/theme/design_tokens.dart';
import '../../../../core/constants/app_ui_route.dart';
import '../../../../core/platform/platform_ui.dart';
import '../../../../core/utils/localization_helper.dart';
import '../../../shared/models/conversation_view_data.dart';
import '../forward_messages_screen.dart';
import '../message_info_screen.dart';
import 'chat_bubble.dart';
import 'swipe_to_reply.dart';

ChatReplyPreview replyPreview(ChatMessageData message, String contact) =>
    ChatReplyPreview(
      messageId: message.id,
      author: message.isMine ? 'Vous' : (message.senderName ?? contact),
      text: message.isVoice ? 'Note vocale' : message.text,
      isVoice: message.isVoice,
    );

Widget messageGestures({
  required Widget child,
  required VoidCallback? onReply,
  required VoidCallback onLongPress,
  VoidCallback? onDoubleTap,
}) {
  final target = GestureDetector(
    onLongPress: onLongPress,
    onDoubleTap: onDoubleTap,
    child: child,
  );
  return onReply == null
      ? target
      : SwipeToReply(onReply: onReply, child: target);
}

/// What a long press on a message offers, the same for 01 Chat and WhatsApp.
List<PlatformMenuAction> threadMessageActions(
  BuildContext context,
  ChatMessageData message, {
  required bool star,
  required bool pinned,

  /// Null for what cannot be sent again: it cannot be picked either.
  required VoidCallback? onForward,
  required VoidCallback onSelect,
  required VoidCallback onReply,
  required VoidCallback onStar,
  required VoidCallback onPin,
  required VoidCallback onInfo,
}) {
  final l = LocalizationHelper.of(context);
  return [
    if (onForward != null) ...[
      PlatformMenuAction(
        label: l.chatForward,
        icon: ForwardMessagesScreen.forwardIcon,
        sfSymbol: 'arrowshape.turn.up.right.fill',
        onPressed: onForward,
      ),
      PlatformMenuAction(
        label: l.chatForwardSelect,
        icon: Icons.check_circle_outline,
        sfSymbol: 'checkmark.circle',
        onPressed: onSelect,
      ),
    ],
    PlatformMenuAction(
      label: l.threadToolsReply,
      icon: Iconsax.undo,
      sfSymbol: 'arrowshape.turn.up.left',
      onPressed: onReply,
    ),
    PlatformMenuAction(
      label: l.threadToolsCopy,
      icon: Iconsax.copy,
      sfSymbol: 'doc.on.doc',
      onPressed: () {
        // A location copies as "lat, lng", which any map search accepts.
        Clipboard.setData(
          ClipboardData(
            text: message.location?.coordinatesText ?? message.text,
          ),
        );
      },
    ),
    PlatformMenuAction(
      label: star ? l.threadToolsUnstar : l.threadToolsStar,
      icon: star ? Icons.star : Icons.star_outline,
      sfSymbol: star ? 'star.fill' : 'star',
      onPressed: onStar,
    ),
    PlatformMenuAction(
      label: pinned ? l.threadToolsUnpin : l.threadToolsPin,
      icon: pinned ? CupertinoIcons.pin_slash : CupertinoIcons.pin_fill,
      sfSymbol: pinned ? 'pin.slash' : 'pin.fill',
      onPressed: onPin,
    ),
    PlatformMenuAction(
      label: l.threadToolsInfo,
      icon: Icons.info_outline,
      sfSymbol: 'info.circle',
      onPressed: onInfo,
    ),
  ];
}

/// Shows when [message] was sent, and delivered and read when it is
/// [outgoing].
void showMessageInfo(
  BuildContext context,
  ChatMessageData message, {
  required bool outgoing,
  required DateTime? sentAt,
  required DateTime? deliveredAt,
  required DateTime? readAt,
}) {
  final l = LocalizationHelper.of(context);
  final muted = DesignTokens.getTextColorWithOpacity(context, 0.55);
  context.push(
    AppUiRoute.messageInfo,
    extra: MessageInfoArgs(
      preview: ChatBubble(
        isPreview: true,
        message: message,
        isFirstOfGroup: true,
        isLastOfGroup: true,
        avatarTappable: false,
      ),
      steps: [
        if (outgoing) ...[
          MessageInfoStep(
            icon: Icons.done_all_rounded,
            label: l.threadToolsRead,
            color: const Color(0xFF34A5E0),
            at: readAt,
          ),
          MessageInfoStep(
            icon: Icons.done_all_rounded,
            label: l.threadToolsDelivered,
            color: muted,
            at: deliveredAt,
          ),
        ],
        MessageInfoStep(
          icon: Icons.done_rounded,
          label: l.threadToolsSent,
          color: muted,
          at: sentAt,
        ),
      ],
    ),
  );
}

void openThreadGallery(BuildContext context, List<String> images) {
  context.push(
    AppUiRoute.imageViewer,
    extra: {'images': images, 'initialIndex': 0, 'downloadable': true},
  );
}
