import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import '../../domain/entity/messaging/conversation_list_entry.dart';
import 'push_message.dart';
import 'push_picture.dart';
import 'push_read_receipts.dart';

abstract interface class PushLocalNotifications {
  Future<void> initialize();
  Future<void> show(PushMessage message);
  Future<void> cancelAll();
  Future<void> cancelMessages(Iterable<String> messageIds);
  Stream<PushMessage> get openedMessages;
  Future<PushMessage?> getInitialMessage();
  Future<void> dispose();
}

/// What a notification replaces: one per WhatsApp conversation, whose messages
/// pile up in it, and one per message elsewhere.
String pushNotificationKey(PushMessage message) {
  final conversation = message.data['conversationId']?.toString() ?? '';
  if (conversation.startsWith(ConversationListEntry.whatsAppPrefix)) {
    return conversation;
  }
  return message.dedupeId ??
      '${message.data['type']}:${message.data['conversationId']}:${message.data['createdAt']}';
}

/// Messages ring with the melody of 01 Chat (`tool/generate_sounds.py`).
///
/// Android keeps the sound of a channel for ever: another melody needs another
/// id here, and the previous one in [_formerMessageChannel].
const _messageChannel = '01chat_messages_v2';
const _formerMessageChannel = '01chat_messages';
const _messageSound = RawResourceAndroidNotificationSound('chat_message');

/// Same file in the iOS app; Wattisend names it in its notifications.
const _messageSoundOnIos = 'chat_message.wav';

class NativePushLocalNotifications implements PushLocalNotifications {
  NativePushLocalNotifications({this.picture = downloadPushPicture});

  /// Brings the picture of a message on the device.
  final Future<File?> Function(String path) picture;
  final _plugin = FlutterLocalNotificationsPlugin();
  Future<void>? _initializing;
  bool _disposed = false;

  /// Taps are published on one stream per isolate, not per instance.
  ///
  /// `FlutterLocalNotificationsPlugin` is a process-wide singleton and every
  /// `initialize` call replaces its single tap callback. On iOS the Firebase
  /// background handler runs in the main isolate and builds its own instance
  /// to display a data-only push: its `initialize` used to steal the callback,
  /// so taps were published on a stream nobody listened to and the
  /// conversation never opened. Android runs that handler in a separate
  /// isolate, which is why it kept working there. A shared stream makes the
  /// last `initialize` irrelevant.
  static final _sharedOpened = StreamController<PushMessage>.broadcast();

  static void _handleResponse(NotificationResponse response) {
    final message = decodePayload(response.payload);
    if (message != null) _sharedOpened.add(message);
  }

  @override
  Stream<PushMessage> get openedMessages =>
      _sharedOpened.stream.where((_) => !_disposed);
  @override
  Future<void> initialize() => _initializing ??= _initialize();
  Future<void> _initialize() async {
    await _plugin.initialize(
      const InitializationSettings(
        android: AndroidInitializationSettings('ic_stat_chat'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
      onDidReceiveNotificationResponse: _handleResponse,
    );
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android == null) return;
    await android.createNotificationChannel(
      const AndroidNotificationChannel(
        '01supplies_default',
        'Notifications',
        importance: Importance.high,
      ),
    );
    await _createMessageChannel(android);
  }

  /// Someone who had silenced the messages in the settings of the phone does
  /// not hear them ring again because the channel changed.
  static Future<void> _createMessageChannel(
    AndroidFlutterLocalNotificationsPlugin android,
  ) async {
    AndroidNotificationChannel? former;
    try {
      former = (await android.getNotificationChannels())
          ?.where((channel) => channel.id == _formerMessageChannel)
          .firstOrNull;
    } catch (_) {
      // Unreadable settings: the messages ring.
    }
    await android.createNotificationChannel(
      AndroidNotificationChannel(
        _messageChannel,
        'Messages',
        description: 'Messages 01 Chat',
        importance: former?.importance ?? Importance.high,
        playSound: former?.playSound ?? true,
        sound: _messageSound,
      ),
    );
    if (former != null) {
      await android.deleteNotificationChannel(_formerMessageChannel);
    }
  }

  static PushMessage? decodePayload(String? payload) {
    if (payload == null) {
      return null;
    }
    try {
      final data = jsonDecode(payload);
      return data is Map ? PushMessage(Map<String, dynamic>.from(data)) : null;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<PushMessage?> getInitialMessage() async {
    await initialize();
    final details = await _plugin.getNotificationAppLaunchDetails();
    return details?.didNotificationLaunchApp == true
        ? decodePayload(details?.notificationResponse?.payload)
        : null;
  }

  @override
  Future<void> show(PushMessage message) async {
    await initialize();
    final key = pushNotificationKey(message);
    final identifier = pushNotificationIdentifier(key);
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android != null &&
        key.startsWith(ConversationListEntry.whatsAppPrefix)) {
      return _showConversation(android, identifier, key, message);
    }
    await _plugin.show(
      identifier,
      message.title,
      message.body,
      const NotificationDetails(
        android: AndroidNotificationDetails(
          _messageChannel,
          'Messages',
          channelDescription: 'Messages 01 Chat',
          sound: _messageSound,
          importance: Importance.high,
          priority: Priority.high,
          icon: 'ic_stat_chat',
        ),
        iOS: DarwinNotificationDetails(
          presentAlert: true,
          presentSound: true,
          sound: _messageSoundOnIos,
        ),
      ),
      payload: jsonEncode(message.data),
    );
  }

  static AndroidNotificationDetails _details(
    StyleInformation style, {
    AndroidBitmap<Object>? largeIcon,
    bool silent = false,
  }) => AndroidNotificationDetails(
    _messageChannel,
    'Messages',
    channelDescription: 'Messages 01 Chat',
    sound: _messageSound,
    importance: Importance.high,
    priority: Priority.high,
    icon: 'ic_stat_chat',
    category: AndroidNotificationCategory.message,
    styleInformation: style,
    largeIcon: largeIcon,
    silent: silent,
    onlyAlertOnce: silent,
  );

  /// The last messages of a customer, then the picture when there is one.
  Future<void> _showConversation(
    AndroidFlutterLocalNotificationsPlugin android,
    int identifier,
    String conversation,
    PushMessage message,
  ) async {
    MessagingStyleInformation? shown;
    try {
      shown = await android.getActiveNotificationMessagingStyle(identifier);
    } catch (_) {
      // An old Android cannot tell: the new message shows alone.
    }
    final earlier = shown?.messages ?? const <Message>[];
    final payload = jsonEncode(message.data);
    await android.show(
      identifier,
      message.title,
      message.body,
      notificationDetails: _details(
        MessagingStyleInformation(
          const Person(name: 'Vous', key: 'me'),
          messages: [
            ...earlier.skip(earlier.length > 5 ? earlier.length - 5 : 0),
            Message(
              message.body,
              DateTime.tryParse('${message.data['createdAt']}')?.toLocal() ??
                  DateTime.now(),
              Person(name: message.title, key: conversation),
            ),
          ],
        ),
      ),
      payload: payload,
    );
    final path = message.data['image'];
    if (path is! String) return;
    // The text is there already: a picture that does not come changes nothing.
    final file = await picture(path);
    if (file == null) return;
    try {
      final active = await android.getActiveNotifications();
      // Opened or swiped away meanwhile: it does not come back.
      if (!active.any((notification) => notification.id == identifier)) return;
      final bitmap = FilePathAndroidBitmap(file.path);
      await android.show(
        identifier,
        message.title,
        message.body,
        notificationDetails: _details(
          BigPictureStyleInformation(
            bitmap,
            contentTitle: message.title,
            summaryText: message.body,
            hideExpandedLargeIcon: true,
          ),
          largeIcon: bitmap,
          silent: true,
        ),
        payload: payload,
      );
    } finally {
      // Android keeps its own copy.
      if (await file.exists()) await file.delete();
    }
  }

  @override
  Future<void> cancelAll() async {
    await initialize();
    await _plugin.cancelAll();
  }

  @override
  Future<void> cancelMessages(Iterable<String> messageIds) async {
    await initialize();
    for (final id in messageIds.toSet()) {
      if (id.isNotEmpty) await _plugin.cancel(pushNotificationIdentifier(id));
    }
  }

  @override
  Future<void> dispose() async {
    _disposed = true;
  }
}
