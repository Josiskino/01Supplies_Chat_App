import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supplies_chat_app/core/services/push_local_notifications.dart';
import 'package:supplies_chat_app/core/services/push_message.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const native = MethodChannel('dexterous.com/flutter/local_notifications');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final calls = <MethodCall>[];
  var channels = <Map<String, Object?>>[];

  setUp(() {
    calls.clear();
    channels = [];
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    messenger.setMockMethodCallHandler(native, (call) async {
      calls.add(call);
      return switch (call.method) {
        'initialize' => true,
        'getNotificationChannels' => channels,
        _ => null,
      };
    });
  });
  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    messenger.setMockMethodCallHandler(native, null);
  });

  Map<String, Object?> formerChannel({
    int importance = 4,
    bool playSound = true,
  }) => {
    'id': '01chat_messages',
    'name': 'Messages',
    'description': 'Messages 01 Chat',
    'groupId': null,
    'showBadge': true,
    'importance': importance,
    'bypassDnd': false,
    'playSound': playSound,
    'enableLights': false,
    'enableVibration': true,
    'vibrationPattern': null,
    'ledColor': 0,
    'audioAttributesUsage': 5,
  };

  Map<dynamic, dynamic> messageChannel() => calls
      .where((call) => call.method == 'createNotificationChannel')
      .map((call) => call.arguments as Map)
      .singleWhere((channel) => channel['name'] == 'Messages');

  test('a message rings with the melody of 01 Chat', () async {
    final notifications = NativePushLocalNotifications();
    for (final conversation in ['wa:a', 'direct']) {
      await notifications.show(
        PushMessage({
          'type': 'message.new',
          'messageId': 'in $conversation',
          'conversationId': conversation,
        }),
      );
    }
    final channel = messageChannel();
    expect(channel['sound'], 'chat_message');
    expect(channel['playSound'], isTrue);
    expect(channel['importance'], Importance.high.value);
    final shown = calls.where((call) => call.method == 'show').toList();
    expect(shown, hasLength(2));
    for (final call in shown) {
      final android = (call.arguments as Map)['platformSpecifics'] as Map;
      expect(android['channelId'], channel['id']);
      expect(android['sound'], 'chat_message');
      expect(android['silent'], isFalse);
    }
  });

  test('the former channel leaves the settings of the phone', () async {
    channels = [formerChannel()];
    await NativePushLocalNotifications().initialize();
    expect(messageChannel()['id'], isNot('01chat_messages'));
    expect(
      calls
          .singleWhere((call) => call.method == 'deleteNotificationChannel')
          .arguments,
      '01chat_messages',
    );
  });

  test('messages silenced in the settings of the phone stay silent', () async {
    channels = [formerChannel(importance: 2, playSound: false)];
    await NativePushLocalNotifications().initialize();
    expect(messageChannel()['importance'], Importance.low.value);
    expect(messageChannel()['playSound'], isFalse);
  });

  test('both apps carry the same melody, kept by the release build', () {
    const android = 'android/app/src/main/res/raw';
    expect(
      File('$android/chat_message.wav').readAsBytesSync(),
      File('ios/Runner/chat_message.wav').readAsBytesSync(),
    );
    expect(
      File('$android/keep.xml').readAsStringSync(),
      contains('@raw/chat_message'),
    );
    expect(
      File('ios/Runner.xcodeproj/project.pbxproj').readAsStringSync(),
      contains('chat_message.wav in Resources'),
    );
  });
}
