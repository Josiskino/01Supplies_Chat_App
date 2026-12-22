import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/platform/platform_ui_provider.dart';
import '../../../../core/providers/messaging/message_provider.dart';
import '../../../../core/services/push_local_notifications.dart';
import '../../../../core/services/push_session_store.dart';
import '../../../../core/services/thread_reminder_service.dart';
import '../../../../core/utils/localization_helper.dart';
import '../../../widgets/common/app_date_picker.dart';

enum _Choice { short, hour, tomorrow, custom, clear }

// Use the application's shared native response callback so taps keep going
// through the authenticated push router on both cold and warm launches.
final _notifications = NativePushLocalNotifications();

Future<void> showThreadReminder(
  BuildContext context, {
  required String owner,
  required String conversationId,
}) async {
  final container = ProviderScope.containerOf(context, listen: false);
  final l10n = LocalizationHelper.of(context);
  final overlays = container.read(platformUiProvider).overlays;
  void notify(String message, {bool error = false}) {
    if (context.mounted) {
      overlays.notify(context: context, message: message, isError: error);
    }
  }

  if (!Platform.isAndroid && !Platform.isIOS) {
    notify(l10n.composeToolsReminderUnavailable);
    return;
  }
  final sessions = SharedPreferencesPushSessionStore();
  Future<bool> current() async =>
      await sessions.readAccount() == owner &&
      container.read(currentUserIdProvider) == owner;
  final reminders = ThreadReminderService(
    owner: owner,
    conversationId: conversationId,
    isCurrent: current,
  );
  try {
    await _notifications.initialize();
    final pending = await reminders.pending();
    final active = await current();
    if (!context.mounted) return;
    if (!active) {
      notify(l10n.threadToolsReminderError, error: true);
      return;
    }
    final choice = await showModalBottomSheet<_Choice>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheet) {
        final material = MaterialLocalizations.of(sheet);
        return SafeArea(
          top: false,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  l10n.threadToolsReminder,
                  style: Theme.of(sheet).textTheme.titleMedium,
                ),
                if (pending != null)
                  Text(
                    '${material.formatMediumDate(pending)} · ${material.formatTimeOfDay(TimeOfDay.fromDateTime(pending))}',
                  ),
                for (final (value, label, icon) in [
                  (
                    _Choice.short,
                    l10n.composeToolsReminderShort,
                    Icons.timer_outlined,
                  ),
                  (
                    _Choice.hour,
                    l10n.composeToolsReminderHour,
                    Icons.access_time,
                  ),
                  (
                    _Choice.tomorrow,
                    l10n.composeToolsReminderTomorrow,
                    Icons.wb_sunny_outlined,
                  ),
                  (
                    _Choice.custom,
                    l10n.composeToolsReminderCustom,
                    Icons.event_outlined,
                  ),
                  if (pending != null)
                    (
                      _Choice.clear,
                      l10n.threadToolsClearReminder,
                      Icons.notifications_off_outlined,
                    ),
                ])
                  ListTile(
                    leading: Icon(icon),
                    title: Text(label),
                    onTap: () => Navigator.of(sheet).pop(value),
                  ),
              ],
            ),
          ),
        );
      },
    );
    if (choice == null || !context.mounted) return;
    if (choice == _Choice.clear) {
      final cleared = await reminders.cancel();
      notify(
        cleared
            ? l10n.composeToolsReminderCleared
            : l10n.threadToolsReminderError,
        error: !cleared,
      );
      return;
    }
    final now = DateTime.now();
    final DateTime? due = switch (choice) {
      _Choice.short => now.add(const Duration(minutes: 15)),
      _Choice.hour => now.add(const Duration(hours: 1)),
      _Choice.tomorrow => DateTime(now.year, now.month, now.day + 1, 9),
      _Choice.custom => await _chooseDateTime(context, now),
      _Choice.clear => null,
    };
    if (due == null || !context.mounted) return;
    final result = await reminders.schedule(
      due,
      title: l10n.appTitle,
      body: l10n.threadToolsReminderBody,
      channelName: l10n.composeToolsReminderChannel,
    );
    switch (result) {
      case ReminderResult.saved:
        notify(l10n.threadToolsReminderSet);
      case ReminderResult.denied:
        notify(l10n.composeToolsReminderPermission, error: true);
      case ReminderResult.invalidTime:
        notify(l10n.threadToolsReminderError, error: true);
      case ReminderResult.stale:
        return;
    }
  } catch (_) {
    notify(l10n.threadToolsReminderError, error: true);
  }
}

Future<DateTime?> _chooseDateTime(BuildContext context, DateTime now) async {
  final initial = now.add(const Duration(hours: 1));
  final date = await showAppDatePicker(
    context,
    firstDate: now,
    initialDate: initial,
    lastDate: DateTime(now.year + 5, now.month, now.day),
  );
  if (date == null || !context.mounted) return null;
  final time = await showTimePicker(
    context: context,
    initialTime: TimeOfDay.fromDateTime(initial),
  );
  return time == null
      ? null
      : DateTime(date.year, date.month, date.day, time.hour, time.minute);
}
