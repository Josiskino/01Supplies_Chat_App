import 'dart:async';

import 'package:flutter_callkit_incoming/entities/android_params.dart';
import 'package:flutter_callkit_incoming/entities/call_event.dart';
import 'package:flutter_callkit_incoming/entities/call_kit_params.dart';
import 'package:flutter_callkit_incoming/entities/ios_params.dart';
import 'package:flutter_callkit_incoming/entities/notification_params.dart';
import 'package:flutter_callkit_incoming/flutter_callkit_incoming.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:uuid/uuid.dart';

import 'whatsapp_call.dart';

enum PhoneCallAction { answer, ignore, end, mute, unmute }

/// The calls of the phone itself: they ring over the lock screen and when 01
/// Chat is closed, then keep the microphone open behind another application.
abstract interface class PhoneCalls {
  Stream<(String id, PhoneCallAction action)> get actions;

  /// The WhatsApp call answered from the phone while 01 Chat was not running.
  Future<({String id, String name})?> answered();
  Future<void> ring({
    required String id,
    required String name,
    required String phone,
  });

  /// Shows a call that did not ring here: placed, or answered in 01 Chat.
  Future<void> start({required String id, required String name});

  /// Closes the calls [start] showed before 01 Chat was killed.
  Future<void> forget();

  /// Stops ringing, or closes the call.
  Future<void> end(String id);
  Future<void> connected(String id);
  Future<void> mute(String id, bool muted);
  Future<bool> speaker(String id, bool on);
}

/// Marks our calls among the support calls, which ring the same way.
const _mark = 'whatsapp';
const _started = 'started';

const _native = MethodChannel('01calls/native');

/// The calls of Android and of an iPhone. While 01 Chat is closed, Android
/// rings from the Firebase announcement and an iPhone from the VoIP push of
/// Wattisend (AppDelegate.swift).
class SystemPhoneCalls implements PhoneCalls {
  const SystemPhoneCalls();

  @override
  Stream<(String, PhoneCallAction)> get actions => FlutterCallkitIncoming
      .onEvent
      .map<(String, PhoneCallAction)?>(
        (event) => switch (event) {
          CallEventActionCallAccept(:final callKitParams) => (
            callKitParams.id,
            PhoneCallAction.answer,
          ),
          CallEventActionCallDecline(:final callKitParams) => (
            callKitParams.id,
            PhoneCallAction.ignore,
          ),
          CallEventActionCallEnded(:final callKitParams) => (
            callKitParams.id,
            PhoneCallAction.end,
          ),
          CallEventActionCallToggleMute(:final id, :final isMuted) => (
            id,
            isMuted ? PhoneCallAction.mute : PhoneCallAction.unmute,
          ),
          _ => null,
        },
      )
      .where((action) => action != null)
      // An iPhone writes some of them in capitals.
      .map((action) => (action!.$1.toLowerCase(), action.$2));

  @override
  Future<({String id, String name})?> answered() async {
    for (final call in await FlutterCallkitIncoming.activeCalls()) {
      if (call.isAccepted && call.extra?[_mark] == true) {
        return (id: call.id, name: call.nameCaller ?? '');
      }
    }
    return null;
  }

  @override
  Future<void> ring({
    required String id,
    required String name,
    required String phone,
  }) => FlutterCallkitIncoming.showCallkitIncoming(
    CallKitParams(
      id: id,
      nameCaller: name,
      appName: '01 Chat',
      handle: phone.isEmpty ? 'Appel WhatsApp' : 'WhatsApp · +$phone',
      type: 0,
      // WhatsApp gives up after a minute. The end of the call stops it sooner.
      duration: const Duration(seconds: 60).inMilliseconds,
      missedCallNotification: const NotificationParams(showNotification: false),
      callingNotification: _ongoing,
      extra: const {_mark: true},
      android: _android,
      ios: _ios,
    ),
  );

  static const _ongoing = NotificationParams(
    showNotification: true,
    subtitle: 'Appel WhatsApp',
    isShowCallback: true,
    callbackText: 'Raccrocher',
  );

  static const _android = AndroidParams(
    isCustomNotification: true,
    isShowFullLockedScreen: true,
    isShowCallID: true,
    isFullScreen: false,
    incomingCallNotificationChannelName: 'Appels WhatsApp',
    textAccept: 'Répondre',
    // The customer still rings for the colleagues.
    textDecline: 'Ignorer',
    ringtonePath: 'system_ringtone_default',
  );

  static const _ios = IOSParams(
    supportsVideo: false,
    supportsDTMF: false,
    supportsHolding: false,
    supportsGrouping: false,
    supportsUngrouping: false,
    // The customers stay out of the call history of the phone.
    includesCallsInRecents: false,
  );

  @override
  Future<void> start({required String id, required String name}) =>
      FlutterCallkitIncoming.startCall(
        CallKitParams(
          id: id,
          nameCaller: name,
          appName: '01 Chat',
          handle: 'WhatsApp',
          type: 0,
          missedCallNotification: const NotificationParams(
            showNotification: false,
          ),
          callingNotification: _ongoing,
          extra: const {_mark: _started},
          android: _android,
          ios: _ios,
        ),
      );

  @override
  Future<void> forget() async {
    for (final call in await FlutterCallkitIncoming.activeCalls()) {
      if (call.extra?[_mark] == _started) await end(call.id);
    }
  }

  @override
  Future<void> end(String id) async {
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      // The push may still be on its way: it must not ring again.
      await _native.invokeMethod<void>('callEnded', id);
    }
    await FlutterCallkitIncoming.endCall(id);
  }

  @override
  Future<void> connected(String id) =>
      FlutterCallkitIncoming.setCallConnected(id);
  @override
  Future<void> mute(String id, bool muted) =>
      FlutterCallkitIncoming.muteCall(id, isMuted: muted);
  @override
  Future<bool> speaker(String id, bool on) =>
      FlutterCallkitIncoming.setAudioRoute(id, speaker: on);
}

typedef AppleCallToken = ({String token, bool sandbox});

/// The address of an iPhone for the pushes that open its call screen.
class AppleCallTokens {
  const AppleCallTokens();

  Stream<void> get changes => FlutterCallkitIncoming.onEvent.where(
    (event) => event is CallEventActionDidUpdateDevicePushTokenVoip,
  );

  Future<AppleCallToken?> read() async {
    await _native.invokeMethod<void>('enableVoip');
    final token = await FlutterCallkitIncoming.getDevicePushTokenVoIP();
    if (token is! String || token.isEmpty) return null;
    final sandbox = await _native.invokeMethod<bool>('isSandbox');
    return (token: token, sandbox: sandbox ?? false);
  }
}

/// A WhatsApp call the phone carries: it stays alive behind another
/// application, and is hung up from the status bar.
class CarriedCall {
  /// [id] is the call that rang on the phone. Without it the phone learns about
  /// the call now, under a new identifier: it refuses one that already ended.
  CarriedCall(this._phone, this._call, {required String name, String? id})
    : id = id ?? const Uuid().v4() {
    _actions = _phone.actions.listen(_acted);
    _call
      ..systemSpeaker = ((on) => _phone.speaker(this.id, on))
      ..addListener(_progressed);
    if (id == null) unawaited(_quietly(_phone.start(id: this.id, name: name)));
  }

  final PhoneCalls _phone;
  final WhatsAppCall _call;
  final String id;
  late final StreamSubscription<(String, PhoneCallAction)> _actions;
  bool _announced = false;
  bool _muted = false;

  void _acted((String, PhoneCallAction) event) {
    if (event.$1 != id) return;
    switch (event.$2) {
      // The phone declines a call it does not know as answered yet.
      case PhoneCallAction.end || PhoneCallAction.ignore:
        _call.hangUp();
      case PhoneCallAction.mute || PhoneCallAction.unmute:
        _muted = event.$2 == PhoneCallAction.mute;
        if (_call.muted != _muted) _call.toggleMuted();
      case PhoneCallAction.answer:
        break;
    }
  }

  void _progressed() {
    if (_call.isOver) {
      _call.removeListener(_progressed);
      unawaited(_actions.cancel());
      unawaited(_quietly(_phone.end(id)));
      return;
    }
    if (_call.phase == WhatsAppCallPhase.active && !_announced) {
      _announced = true;
      unawaited(_quietly(_phone.connected(id)));
    }
    if (_call.muted != _muted) {
      _muted = _call.muted;
      unawaited(_quietly(_phone.mute(id, _muted)));
    }
  }

  static Future<void> _quietly(Future<void> work) async {
    try {
      await work;
    } catch (_) {
      // The call goes on in 01 Chat.
    }
  }
}

/// Rings, or stops ringing, for an announcement received while 01 Chat is
/// closed or behind. Answers false when this is not about a call for [account].
Future<bool> ringForAnnouncedCall(
  Map<String, dynamic> data, {
  required String? account,
  PhoneCalls phone = const SystemPhoneCalls(),
}) async {
  final type = data['type'];
  final id = data['callId'];
  if ((type != 'whatsapp.call' && type != 'whatsapp.call.over') ||
      id is! String ||
      id.isEmpty ||
      account == null ||
      data['recipientId'] != account) {
    return false;
  }
  if (type == 'whatsapp.call') {
    final name = data['title']?.toString() ?? '';
    await phone.ring(
      id: id,
      name: name.isEmpty ? 'Client WhatsApp' : name,
      phone: data['phone']?.toString() ?? '',
    );
    // Answered on this very phone: the call goes on.
  } else if ((await phone.answered())?.id != id) {
    // Also for a call that never rang here: a late announcement stays silent.
    await phone.end(id);
  }
  return true;
}
