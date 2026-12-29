import 'dart:async';

import 'package:flutter_callkit_incoming/entities/android_params.dart';
import 'package:flutter_callkit_incoming/entities/call_event.dart';
import 'package:flutter_callkit_incoming/entities/call_kit_params.dart';
import 'package:flutter_callkit_incoming/entities/notification_params.dart';
import 'package:flutter_callkit_incoming/flutter_callkit_incoming.dart';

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

  /// Stops ringing, or closes the call.
  Future<void> end(String id);
  Future<void> connected(String id);
  Future<void> mute(String id, bool muted);
  Future<bool> speaker(String id, bool on);
}

/// Marks our calls among the support calls, which ring the same way.
const _mark = 'whatsapp';

/// Android only. On iOS a call may only ring that way from a VoIP push, which
/// Wattisend cannot send: the notification rings instead.
class AndroidPhoneCalls implements PhoneCalls {
  const AndroidPhoneCalls();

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
      .cast();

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
      extra: const {_mark: true},
      android: const AndroidParams(
        isCustomNotification: true,
        isShowFullLockedScreen: true,
        isShowCallID: true,
        isFullScreen: false,
        incomingCallNotificationChannelName: 'Appels WhatsApp',
        textAccept: 'Répondre',
        // The customer still rings for the colleagues.
        textDecline: 'Ignorer',
        ringtonePath: 'system_ringtone_default',
      ),
    ),
  );

  @override
  Future<void> end(String id) => FlutterCallkitIncoming.endCall(id);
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

/// Rings, or stops ringing, for an announcement received while 01 Chat is
/// closed or behind. Answers false when this is not about a call for [account].
Future<bool> ringForAnnouncedCall(
  Map<String, dynamic> data, {
  required String? account,
  PhoneCalls phone = const AndroidPhoneCalls(),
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
