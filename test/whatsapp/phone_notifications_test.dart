import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supplies_chat_app/core/services/push_background_handler.dart';
import 'package:supplies_chat_app/core/services/push_local_notifications.dart';
import 'package:supplies_chat_app/core/services/push_message.dart';
import 'package:supplies_chat_app/core/services/push_notification_service.dart';
import 'package:supplies_chat_app/core/services/push_picture.dart';
import 'package:supplies_chat_app/core/services/push_read_receipts.dart';
import 'package:supplies_chat_app/core/services/push_session_store.dart';
import 'package:supplies_chat_app/core/services/wattisend_session.dart';
import 'package:supplies_chat_app/core/whatsapp/whatsapp_phone.dart';
import 'package:supplies_chat_app/core/whatsapp/whatsapp_phone_calls.dart';
import 'package:supplies_chat_app/flavors.dart';

/// Android, as the plugin sees it: what is on the screen by identifier.
class Phone {
  Phone() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, (call) async {
          final arguments = call.arguments;
          switch (call.method) {
            case 'initialize':
              return true;
            case 'show':
              shown.add(arguments as Map);
              active[arguments['id'] as int] = arguments;
            case 'cancel':
              active.remove((arguments as Map)['id']);
            case 'getActiveNotifications':
              return [
                for (final id in active.keys) {'id': id},
              ];
            case 'getActiveNotificationMessagingStyle':
              final style =
                  active[(arguments
                      as Map)['id']]?['platformSpecifics']['styleInformation'];
              return style?['messages'] == null ? null : style;
          }
          return null;
        });
  }

  static const _channel = MethodChannel(
    'dexterous.com/flutter/local_notifications',
  );
  final shown = <Map<dynamic, dynamic>>[];
  final active = <int, Map<dynamic, dynamic>>{};

  void dispose() => TestDefaultBinaryMessengerBinding
      .instance
      .defaultBinaryMessenger
      .setMockMethodCallHandler(_channel, null);
}

class Account implements PushSessionStore {
  @override
  Future<String?> readAccount() async => 'agent';
  @override
  Future<void> writeAccount(String? account) async {}
}

class FakePush implements PushNotificationService {
  @override
  final phoneToken = ValueNotifier<String?>(null);
  @override
  Future<String> get deviceId async => '01chat-installation';
  @override
  String get platform => 'android';
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeSession implements WattisendSession {
  final calls = <String>[];
  bool online = true;
  @override
  Future<bool> registerPhone({
    required String deviceId,
    required String platform,
    required String token,
    AppleCallToken? callToken,
  }) async {
    calls.add(['$deviceId $platform $token', ?callToken?.token].join(' '));
    return online;
  }

  @override
  Future<void> forgetPhone(String deviceId) async =>
      calls.add('forget $deviceId');
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeApple implements AppleCallTokens {
  final _changes = StreamController<void>.broadcast();
  String? token;
  void change(String value) {
    token = value;
    _changes.add(null);
  }

  @override
  Stream<void> get changes => _changes.stream;
  @override
  Future<AppleCallToken?> read() async => switch (token) {
    final value? => (token: value, sandbox: true),
    null => throw PlatformException(code: 'unavailable'),
  };
}

PushMessage message(
  String id,
  String content, {
  String thread = 'a',
  String? image,
}) => PushMessage({
  'type': 'message.new',
  'conversationId': 'wa:$thread',
  'messageId': id,
  'recipientId': 'agent',
  'title': 'Afi',
  'content': content,
  'createdAt': '2026-12-25T13:00:00+00:00',
  'image': ?image,
});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  FlavorConfig.flavor = Flavor.development;
  late Phone phone;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    phone = Phone();
  });
  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    phone.dispose();
  });

  Future<bool> receive(
    PushMessage message, {
    Future<File?> Function(String)? picture,
  }) => displayBackgroundPush(
    message,
    sessionStore: Account(),
    notifications: NativePushLocalNotifications(
      picture: picture ?? (_) async => fail('no picture expected'),
    ),
  );

  List<String> lines(Map<dynamic, dynamic> shown) => [
    for (final line
        in shown['platformSpecifics']['styleInformation']['messages'] as List)
      line['text'] as String,
  ];

  test('the messages of a customer pile up in one notification', () async {
    expect(await receive(message('1', 'cc')), isTrue);
    expect(await receive(message('2', '🎤 Message vocal')), isTrue);
    expect(await receive(message('3', 'Allô', thread: 'b')), isTrue);
    expect(phone.active, hasLength(2));
    expect(lines(phone.shown[1]), ['cc', '🎤 Message vocal']);
    expect(phone.shown[1]['title'], 'Afi');
    expect(lines(phone.shown[2]), ['Allô']);

    for (var i = 4; i < 12; i++) {
      await receive(message('$i', 'message $i'));
    }
    expect(lines(phone.shown.last), [
      for (var i = 6; i < 12; i++) 'message $i',
    ]);

    // Opening the conversation takes its notification away, and only it.
    final local = NativePushLocalNotifications();
    await local.cancelMessages(['wa:a']);
    expect(phone.active, hasLength(1));
  });

  test('a picture shows once it is there, without ringing twice', () async {
    final file = File('${Directory.systemTemp.createTempSync().path}/photo')
      ..writeAsStringSync('photo');
    final asked = <String>[];
    await receive(
      message('1', '📷 Photo', image: '/signed'),
      picture: (path) async {
        asked.add(path);
        expect(phone.shown, hasLength(1), reason: 'the text does not wait');
        return file;
      },
    );
    expect(asked, ['/signed']);
    final details = phone.shown.last['platformSpecifics'] as Map;
    expect(details['styleInformation']['bigPicture'], file.path);
    expect(details['largeIcon'], file.path);
    expect(details['silent'], isTrue);
    expect(phone.active, hasLength(1));
    expect(file.existsSync(), isFalse);
    expect(jsonDecode(phone.shown.last['payload'])['conversationId'], 'wa:a');

    // Read while the picture was coming: it does not come back.
    phone.active.clear();
    final late = File('${Directory.systemTemp.createTempSync().path}/photo')
      ..writeAsStringSync('photo');
    await receive(
      message('2', '📷 Photo', image: '/signed'),
      picture: (_) async {
        phone.active.clear();
        return late;
      },
    );
    expect(phone.active, isEmpty);
    expect(late.existsSync(), isFalse);

    // No network: the text stays.
    await receive(
      message('3', '📷 Photo', image: '/signed'),
      picture: (_) async => null,
    );
    expect(phone.active, hasLength(1));
  });

  test('a message read meanwhile takes its notification away', () async {
    await rememberReadPushMessages('agent', ['1']);
    expect(await receive(message('1', 'cc')), isFalse);
    expect(phone.shown, isEmpty);
    expect(
      await receive(
        message('2', '📷 Photo', image: '/signed'),
        picture: (_) async {
          await rememberReadPushMessages('agent', ['2']);
          return null;
        },
      ),
      isFalse,
    );
    expect(phone.active, isEmpty);
  });

  test('a picture only comes from the server of the installation', () async {
    expect(await downloadPushPicture('/api/v1/connect/alerts/x'), isNull);
    // The test binding answers 400 to every request: nothing may be kept.
    await rememberPushPictureOrigin('https://api-dev.wattisend.com');
    expect(await downloadPushPicture('https://example.com/x.png'), isNull);
    expect(await downloadPushPicture('/api/v1/connect/alerts/x'), isNull);
  });

  test('an iPhone also gives the address of its call screen', () async {
    final push = FakePush()..phoneToken.value = 'one';
    final session = FakeSession();
    final apple = FakeApple();
    final registration = WhatsAppPhone(push, () => session, apple: apple);
    addTearDown(registration.dispose);
    Future<void> settle() =>
        Future<void>.delayed(const Duration(milliseconds: 10));
    registration.sync(allowed: true);
    await settle();
    expect(session.calls, ['01chat-installation android one']);
    apple.change('abcd');
    await settle();
    apple.change('abcd');
    await settle();
    expect(session.calls.skip(1), ['01chat-installation android one abcd']);
  });

  test('the phone is known by Wattisend while the agent has access', () async {
    final push = FakePush();
    final session = FakeSession()..online = false;
    final registration = WhatsAppPhone(
      push,
      () => session,
      retry: const Duration(milliseconds: 20),
    );
    addTearDown(registration.dispose);
    Future<void> settle() =>
        Future<void>.delayed(const Duration(milliseconds: 60));
    registration.sync(allowed: true);
    await settle();
    expect(session.calls, isEmpty, reason: 'no token yet');
    push.phoneToken.value = 'one';
    await settle();
    expect(session.calls.length, greaterThan(1), reason: 'tried again');
    session
      ..online = true
      ..calls.clear();
    for (var i = 0; i < 20 && session.calls.isEmpty; i++) {
      await settle();
    }
    registration.sync(allowed: true);
    await settle();
    expect(session.calls, ['01chat-installation android one']);
    push.phoneToken.value = 'two';
    await settle();
    expect(session.calls.last, '01chat-installation android two');

    await registration.forget();
    push.phoneToken.value = null;
    await settle();
    expect(session.calls.last, 'forget 01chat-installation');
  });
}
