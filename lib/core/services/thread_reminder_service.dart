import 'dart:convert';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import 'push_local_notifications.dart';
import 'push_read_receipts.dart';

enum ReminderResult { saved, denied, stale, invalidTime }

class ThreadReminderService {
  ThreadReminderService({
    required this.owner,
    required this.conversationId,
    required this.isCurrent,
    FlutterLocalNotificationsPlugin? plugin,
    Future<bool> Function()? requestPermission,
  }) : _plugin = plugin ?? FlutterLocalNotificationsPlugin(),
       _permission = requestPermission;

  final String owner;
  final String conversationId;
  final Future<bool> Function() isCurrent;
  final FlutterLocalNotificationsPlugin _plugin;
  final Future<bool> Function()? _permission;
  static const _type = 'chat.followUp';

  Future<bool> _allowed() async {
    if (_permission case final request?) return request();
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android != null) {
      if (await android.areNotificationsEnabled() == true) return true;
      return await android.requestNotificationsPermission() == true;
    }
    final ios = _plugin
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >();
    if (ios == null) return false;
    final status = await ios.checkPermissions();
    if (status?.isEnabled == true || status?.isProvisionalEnabled == true) {
      return true;
    }
    return await ios.requestPermissions(alert: true, sound: true) == true;
  }

  // Match the account AND conversation instead of trusting a hash alone.
  (int, DateTime)? _existing(List<PendingNotificationRequest> pending) {
    for (final notification in pending) {
      final event = NativePushLocalNotifications.decodePayload(
        notification.payload,
      );
      if (event == null ||
          event.data['type'] != _type ||
          event.recipientId != owner ||
          event.data['conversationId'] != conversationId) {
        continue;
      }
      final date = DateTime.tryParse('${event.data['dueAt']}');
      if (date != null) return (notification.id, date.toLocal());
    }
    return null;
  }

  Future<DateTime?> pending() async {
    if (!await isCurrent()) return null;
    return _existing(await _plugin.pendingNotificationRequests())?.$2;
  }

  Future<bool> cancel() async {
    final notification = _existing(await _plugin.pendingNotificationRequests());
    if (notification == null || !await isCurrent()) return false;
    await _plugin.cancel(notification.$1);
    return true;
  }

  Future<ReminderResult> schedule(
    DateTime due, {
    required String title,
    required String body,
    required String channelName,
  }) async {
    if (owner.isEmpty || conversationId.isEmpty || !await isCurrent()) {
      return ReminderResult.stale;
    }
    if (!due.isAfter(DateTime.now())) return ReminderResult.invalidTime;
    if (!await _allowed()) return ReminderResult.denied;
    final pending = await _plugin.pendingNotificationRequests();
    final existing = _existing(pending);
    // Chat push IDs always use the positive half of the signed int range.
    // Replacing one reminder never cancels an unrelated notification.
    var id =
        existing?.$1 ??
        -1 - pushNotificationIdentifier(jsonEncode([owner, conversationId]));
    if (existing == null) {
      final used = pending.map((request) => request.id).toSet();
      while (used.contains(id)) {
        id = id == -0x80000000 ? -1 : id - 1;
      }
    }
    if (!await isCurrent()) return ReminderResult.stale;
    if (!due.isAfter(DateTime.now())) return ReminderResult.invalidTime;
    await _plugin.zonedSchedule(
      id,
      title,
      body,
      tz.TZDateTime.from(due, tz.UTC),
      NotificationDetails(
        android: AndroidNotificationDetails(
          '01chat_follow_up',
          channelName,
          icon: 'ic_stat_chat',
          importance: Importance.high,
          priority: Priority.high,
          visibility: NotificationVisibility.private,
        ),
        iOS: const DarwinNotificationDetails(
          presentAlert: true,
          presentSound: true,
        ),
      ),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      payload: jsonEncode({
        'type': _type,
        '_01chatAccountId': owner,
        'conversationId': conversationId,
        'dueAt': due.toUtc().toIso8601String(),
        'notificationId': 'follow-up-$id-${due.microsecondsSinceEpoch}',
      }),
    );
    if (!await isCurrent()) {
      // A sign-out during the platform call must not leave a pending alarm.
      final current = _existing(await _plugin.pendingNotificationRequests());
      if (current?.$1 == id && current!.$2.isAtSameMomentAs(due)) {
        await _plugin.cancel(id);
      }
      return ReminderResult.stale;
    }
    return ReminderResult.saved;
  }
}
