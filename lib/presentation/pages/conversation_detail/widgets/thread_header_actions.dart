import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/platform/platform_ui.dart';
import '../../../../core/platform/platform_ui_provider.dart';
import '../../../../core/providers/messaging/inbox_tools_provider.dart';
import '../../../../core/providers/messaging/message_provider.dart';
import '../../../../core/utils/localization_helper.dart';
import '../../search/search_screen.dart';
import 'private_note_sheet.dart';
import 'thread_reminder.dart';

/// The overflow menu of a thread, the same for 01 Chat and WhatsApp. [more]
/// holds what only one of them has.
List<PlatformMenuAction> threadHeaderActions(
  BuildContext context,
  WidgetRef ref, {
  required String threadId,
  required VoidCallback onProfile,
  required void Function([MessageFilter filter]) onFind,
  required VoidCallback onMedia,
  required VoidCallback onRefresh,
  List<PlatformMenuAction> more = const [],
}) {
  final l = LocalizationHelper.of(context);
  final owner = ref.read(currentUserIdProvider);
  final muted = ref.read(inboxToolsProvider).muted.contains(threadId);
  return [
    PlatformMenuAction(label: l.threadToolsProfile, onPressed: onProfile),
    PlatformMenuAction(label: l.threadToolsFind, onPressed: onFind),
    PlatformMenuAction(label: l.threadToolsMedia, onPressed: onMedia),
    PlatformMenuAction(
      label: l.threadToolsFavorites,
      onPressed: () => onFind(MessageFilter.stars),
    ),
    if (owner != null) ...[
      PlatformMenuAction(
        label: muted ? l.threadToolsUnmute : l.threadToolsMute,
        onPressed: () =>
            unawaited(setThreadMuted(context, ref, threadId, !muted)),
      ),
      PlatformMenuAction(
        label: l.threadToolsNote,
        onPressed: () => showPrivateNote(context, owner, threadId),
      ),
      if (Platform.isAndroid || Platform.isIOS)
        PlatformMenuAction(
          label: l.threadToolsReminder,
          onPressed: () => showThreadReminder(
            context,
            owner: owner,
            conversationId: threadId,
          ),
        ),
    ],
    ...more,
    PlatformMenuAction(label: l.threadToolsRefresh, onPressed: onRefresh),
  ];
}

Future<void> setThreadMuted(
  BuildContext context,
  WidgetRef ref,
  String threadId,
  bool value,
) async {
  final overlays = ref.read(platformUiProvider).overlays;
  final ok = await ref.read(inboxToolsProvider.notifier).setMuted([
    threadId,
  ], value);
  if (ok || !context.mounted) return;
  overlays.notify(
    context: context,
    message: LocalizationHelper.of(context).threadToolsSaveFailed,
    isError: true,
  );
}

Future<void> showPrivateNote(
  BuildContext context,
  String owner,
  String threadId,
) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (_) => PrivateNoteSheet(owner: owner, thread: threadId),
);
