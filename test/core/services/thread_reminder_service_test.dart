import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supplies_chat_app/core/providers/realtime/push_provider.dart';
import 'package:supplies_chat_app/core/services/push_local_notifications.dart';
import 'package:supplies_chat_app/core/services/thread_reminder_service.dart';
import 'package:timezone/timezone.dart' as tz;

class _Notifications extends Fake implements FlutterLocalNotificationsPlugin {
  final pending = <int, PendingNotificationRequest>{
    123: const PendingNotificationRequest(123, 'Unrelated', null, 'other'),
  };
  final cancelled = <int>[];
  final dates = <tz.TZDateTime>[];
  void Function()? duringSchedule;

  @override
  Future<List<PendingNotificationRequest>>
  pendingNotificationRequests() async => pending.values.toList();

  @override
  Future<void> cancel(int id, {String? tag}) async {
    cancelled.add(id);
    pending.remove(id);
  }

  @override
  Future<void> zonedSchedule(
    int id,
    String? title,
    String? body,
    tz.TZDateTime scheduledDate,
    NotificationDetails details, {
    required AndroidScheduleMode androidScheduleMode,
    String? payload,
    DateTimeComponents? matchDateTimeComponents,
  }) async {
    expect(id, isNegative);
    expect(androidScheduleMode, AndroidScheduleMode.inexactAllowWhileIdle);
    expect(matchDateTimeComponents, isNull);
    expect(details.android?.visibility, NotificationVisibility.private);
    expect(details.iOS?.presentAlert, isTrue);
    dates.add(scheduledDate);
    pending[id] = PendingNotificationRequest(id, title, body, payload);
    duringSchedule?.call();
  }
}

void main() {
  late _Notifications plugin;
  late String? active;
  late bool enabled;
  setUp(() {
    plugin = _Notifications();
    active = 'agent-a';
    enabled = true;
  });
  ThreadReminderService reminder(String owner, String conversation) =>
      ThreadReminderService(
        owner: owner,
        conversationId: conversation,
        isCurrent: () async => active == owner,
        plugin: plugin,
        requestPermission: () async => enabled,
      );
  Future<ReminderResult> schedule(
    ThreadReminderService service,
    DateTime due,
  ) => service.schedule(
    due,
    title: 'Test',
    body: 'Review a conversation.',
    channelName: 'Follow-up',
  );

  test(
    'a follow-up is replaced by owner and conversation, and routes without customer data',
    () async {
      final first = reminder('agent-a', 'thread-1');
      final other = reminder('agent-a', 'thread-2');
      final due = DateTime.now().add(const Duration(hours: 2));
      expect(await schedule(first, due), ReminderResult.saved);
      expect(await first.pending(), due);
      expect(plugin.dates.single.isAtSameMomentAs(due), isTrue);
      expect(plugin.dates.single.location, tz.UTC);
      final alert = plugin.pending.values.last;
      final message = NativePushLocalNotifications.decodePayload(
        alert.payload,
      )!;
      expect(message.recipientId, 'agent-a');
      expect(PushRoute.fromData(message.data)?.conversationId, 'thread-1');
      expect(alert.body, 'Review a conversation.');
      expect(
        message.data.keys,
        unorderedEquals([
          'type',
          '_01chatAccountId',
          'conversationId',
          'notificationId',
          'dueAt',
        ]),
      );
      final later = due.add(const Duration(hours: 2));
      expect(await schedule(first, later), ReminderResult.saved);
      expect(await first.pending(), later);
      expect(plugin.pending, hasLength(2));
      expect(await schedule(other, due), ReminderResult.saved);
      active = 'agent-b';
      final anotherAccount = reminder('agent-b', 'thread-1');
      expect(await anotherAccount.pending(), isNull);
      expect(await first.cancel(), isFalse);
      expect(await schedule(anotherAccount, due), ReminderResult.saved);
      expect(plugin.pending, hasLength(4));
      expect(await anotherAccount.cancel(), isTrue);
      active = 'agent-a';
      expect(await first.pending(), later);
      expect(await first.cancel(), isTrue);
      expect(await first.pending(), isNull);
      expect(await other.pending(), due);
      expect(plugin.pending.containsKey(123), isTrue);
      expect(plugin.cancelled, hasLength(2));
    },
  );

  test(
    'denied permission, past date and stale sessions create no reminders',
    () async {
      final first = reminder('agent-a', 'thread-1');
      final now = DateTime.now();
      expect(await schedule(first, now), ReminderResult.invalidTime);
      enabled = false;
      final due = now.add(const Duration(hours: 2));
      expect(await schedule(first, due), ReminderResult.denied);
      active = null;
      expect(await schedule(first, due), ReminderResult.stale);
      expect(plugin.dates, isEmpty);
      expect(plugin.cancelled, isEmpty);
    },
  );

  test(
    'logout while scheduling retracts only the just-created reminder',
    () async {
      final first = reminder('agent-a', 'thread-1');
      plugin.duringSchedule = () => active = null;
      final due = DateTime.now().add(const Duration(minutes: 5));
      expect(await schedule(first, due), ReminderResult.stale);
      expect(plugin.pending.keys, [123]);
      expect(plugin.cancelled.single, isNegative);
    },
  );
}
