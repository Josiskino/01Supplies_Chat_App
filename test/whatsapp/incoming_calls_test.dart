import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supplies_chat_app/core/calls/agent_calls.dart';
import 'package:supplies_chat_app/core/calls/desktop_call_alerts.dart';
import 'package:supplies_chat_app/core/l10n/generated/app_localizations.dart';
import 'package:supplies_chat_app/core/services/wattisend_session.dart';
import 'package:supplies_chat_app/core/utils/api_types.dart';
import 'package:supplies_chat_app/core/whatsapp/whatsapp_call.dart';
import 'package:supplies_chat_app/core/whatsapp/whatsapp_incoming.dart';
import 'package:supplies_chat_app/core/whatsapp/whatsapp_phone_calls.dart';
import 'package:supplies_chat_app/core/whatsapp/whatsapp_repository.dart';
import 'package:supplies_chat_app/core/whatsapp/whatsapp_store.dart';
import 'package:supplies_chat_app/presentation/pages/whatsapp/whatsapp_call_screen.dart';
import 'package:supplies_chat_app/presentation/pages/whatsapp/whatsapp_incoming_host.dart';

/// The part of WebRTC a call uses, without a network.
class FakeWebRtc {
  FakeWebRtc() {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger
      ..setMockMethodCallHandler(_channel, _answer)
      ..setMockStreamHandler(
        const EventChannel('FlutterWebRTC/peerConnectionEventpeer'),
        MockStreamHandler.inline(onListen: (_, events) => _events = events),
      );
    addTearDown(() => messenger.setMockMethodCallHandler(_channel, null));
  }

  static const _channel = MethodChannel('FlutterWebRTC.Method');
  final calls = <String>[];
  MockStreamHandlerEventSink? _events;
  Map<Object?, Object?>? remote;

  void connect() =>
      _events!.success({'event': 'peerConnectionState', 'state': 'connected'});

  Future<Object?> _answer(MethodCall call) async {
    calls.add(call.method);
    final data = call.arguments as Map<Object?, Object?>?;
    switch (call.method) {
      case 'getUserMedia':
        return {
          'streamId': 'microphone',
          'audioTracks': [
            {'id': 'track', 'label': '', 'kind': 'audio', 'enabled': true},
          ],
          'videoTracks': <Object?>[],
        };
      case 'createPeerConnection':
        return {'peerConnectionId': 'peer'};
      case 'setRemoteDescription':
        remote = data!['description'] as Map<Object?, Object?>;
      case 'addTrack':
        return {
          'senderId': 'sender',
          'track': <Object?, Object?>{},
          'ownsTrack': true,
          'rtpParameters': {
            'transactionId': '',
            'rtcp': {'cname': '', 'reducedSize': true},
            'headerExtensions': <Object?>[],
            'encodings': <Object?>[],
            'codecs': <Object?>[],
          },
        };
      case 'createAnswer' || 'getLocalDescription':
        return {'type': 'answer', 'sdp': 'v=0 answer'};
      case 'setLocalDescription':
        _events!.success({'event': 'iceGatheringState', 'state': 'complete'});
    }
    return null;
  }
}

class FakeRepository extends ChangeNotifier implements WhatsAppRepository {
  bool allowed = true;
  @override
  List<WhatsAppRow> ringing = [];
  final requests = <(String, ConnectJson?)>[];
  String state = 'ringing';
  int? refusal;

  Iterable<Object?> get operations =>
      requests.map((r) => r.$2?['operation']).nonNulls;

  void ring(List<WhatsAppRow> calls) {
    ringing = calls;
    notifyListeners();
  }

  @override
  bool allows(String operation, {bool attachment = false}) => allowed;
  @override
  Future<void> refresh() async {}
  @override
  Future<void> sync(String id) async {}
  @override
  WhatsAppThreadSnapshot? thread(String id) =>
      WhatsAppThreadSnapshot(info: {'mine': true});
  @override
  Future<ApiResult<ConnectJson>> request(
    String path, {
    ConnectJson? data,
    ConnectJson? query,
  }) async {
    requests.add((path, data));
    if (data != null && refusal != null) {
      return ApiError(message: 'no', statusCode: refusal);
    }
    switch (data?['operation']) {
      case 'call_answer':
        state = 'connecting';
      case 'call_accept':
        state = 'active';
      case 'call_end':
        state = 'ended';
    }
    return ApiSuccess(
      statusCode: 200,
      data: {
        'id': 'call',
        'can_call': true,
        'state': state,
        'remote_sdp': state == 'ringing' ? 'v=0 offer' : null,
      },
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakePhone implements PhoneCalls {
  final events = StreamController<(String, PhoneCallAction)>.broadcast();
  final log = <String>[];
  ({String id, String name})? taken;

  @override
  Stream<(String, PhoneCallAction)> get actions => events.stream;
  @override
  Future<({String id, String name})?> answered() async => taken;
  @override
  Future<void> ring({
    required String id,
    required String name,
    required String phone,
  }) async => log.add('ring $id $name $phone');
  String? started;
  @override
  Future<void> start({required String id, required String name}) async {
    started = id;
    log.add('start $name');
  }

  @override
  Future<void> forget() async => log.add('forget');
  @override
  Future<void> end(String id) async => log.add('end $id');
  @override
  Future<void> connected(String id) async => log.add('connected $id');
  @override
  Future<void> mute(String id, bool muted) async => log.add('mute $id $muted');
  @override
  Future<bool> speaker(String id, bool on) async {
    log.add('speaker $id $on');
    return true;
  }
}

class FakeRinger implements DesktopCallAlerts {
  final log = <String>[];
  @override
  Future<void> ring({
    required String title,
    required String body,
    required bool silent,
  }) async => log.add('ring $title');
  @override
  Future<void> stop() async => log.add('stop');
}

WhatsAppRow call(String id, {String? name = 'Afi Mensah', int minute = 0}) => {
  'id': id,
  'conversation_id': 'a',
  'name': name,
  'phone': '22890000000',
  'direction': 'inbound',
  'state': 'ringing',
  'mine': false,
  'at': '2026-12-29T09:0$minute:00+00:00',
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));
  Future<void> settle() => Future<void>.delayed(Duration.zero);
  Future<void> until(bool Function() done) async {
    for (var i = 0; i < 100 && !done(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(done(), isTrue);
  }

  group('answering', () {
    test('reserves the call, then accepts once the audio is there', () async {
      final rtc = FakeWebRtc();
      final repository = FakeRepository();
      final answered = WhatsAppCall.incoming(repository, 'call');
      addTearDown(answered.dispose);
      unawaited(answered.start());
      await until(() => repository.operations.contains('call_answer'));
      expect(rtc.remote, containsPair('sdp', 'v=0 offer'));
      expect(rtc.remote, containsPair('type', 'offer'));
      expect(
        rtc.calls.indexOf('setRemoteDescription'),
        lessThan(rtc.calls.indexOf('addTrack')),
      );
      final sent = repository.requests.last;
      expect(sent.$1, 'calls/call/actions');
      expect(sent.$2, containsPair('sdp', 'v=0 answer'));
      expect(answered.phase, WhatsAppCallPhase.connecting);
      expect(repository.operations, isNot(contains('call_accept')));
      expect(WhatsAppCall.ongoing, same(answered));

      rtc.connect();
      await until(() => answered.phase == WhatsAppCallPhase.active);
      expect(repository.operations.last, 'call_accept');
      expect(answered.connectedAt, isNotNull);

      answered.hangUp();
      await until(() => repository.operations.last == 'call_end');
      expect(repository.requests.last.$2, isNot(contains('call_id')));
      expect(WhatsAppCall.ongoing, isNull);
    });

    for (final (state, refusal, reason) in [
      ('active', null, 'Un collègue a déjà répondu.'),
      ('missed', null, 'Le client a raccroché.'),
      ('ringing', 409, 'Un collègue a déjà répondu.'),
      ('ringing', 404, 'Le client a raccroché.'),
    ]) {
      test('$state, $refusal: $reason', () async {
        FakeWebRtc();
        final repository = FakeRepository()
          ..state = state
          ..refusal = refusal;
        final answered = WhatsAppCall.incoming(repository, 'call');
        addTearDown(answered.dispose);
        await answered.start();
        expect(answered.ending, reason);
        await settle();
        // The call of a colleague is never hung up.
        expect(repository.operations, isNot(contains('call_end')));
      });
    }
  });

  group('ringing', () {
    test('a customer rings once, until somebody answers', () async {
      final phone = FakePhone();
      final ringer = FakeRinger();
      final repository = FakeRepository();
      final incoming = WhatsAppIncoming(phone: phone, ringer: ringer)
        ..attach(repository);
      addTearDown(incoming.dispose);
      repository.ring([call('b', name: null, minute: 1), call('a')]);
      repository.ring([call('b', name: null, minute: 1), call('a')]);
      await settle();
      expect(phone.log.removeAt(0), 'forget');
      expect(phone.log, [
        'ring a Afi Mensah 22890000000',
        'ring b +22890000000 22890000000',
      ]);
      expect(incoming.calls.map((c) => c['id']), ['a', 'b']);

      // Refused here: the colleagues still hear it, this phone does not.
      phone.events.add(('b', PhoneCallAction.ignore));
      await settle();
      expect(incoming.calls.map((c) => c['id']), ['a']);
      expect(ringer.log, isNot(contains('stop')));
      repository.ring([]);
      await settle();
      expect(phone.log.skip(2), ['end b', 'end a']);
      expect(ringer.log.last, 'stop');
      expect(repository.requests, isEmpty);
    });

    test('ignored on the phone before 01 Chat knew about it', () async {
      final phone = FakePhone();
      final repository = FakeRepository();
      final incoming = WhatsAppIncoming(phone: phone)..attach(repository);
      addTearDown(incoming.dispose);
      phone.events.add(('a', PhoneCallAction.ignore));
      await settle();
      repository.ring([call('a')]);
      await settle();
      expect(incoming.calls, isEmpty);
      expect(phone.log, ['forget']);
    });

    test('no right, or a call in progress: nothing rings', () async {
      final phone = FakePhone();
      final repository = FakeRepository()..allowed = false;
      var busy = false;
      final incoming = WhatsAppIncoming(phone: phone, busy: () => busy)
        ..attach(repository);
      addTearDown(incoming.dispose);
      repository.ring([call('a')]);
      expect(incoming.calls, isEmpty);
      repository.allowed = true;
      busy = true;
      repository.ring([call('a')]);
      expect(incoming.calls, isEmpty);
      busy = false;
      repository.ring([call('a')]);
      expect(incoming.calls, hasLength(1));
      await settle();
      expect(phone.log, ['forget', 'ring a Afi Mensah 22890000000']);
    });

    test('without news, a call stops ringing', () async {
      final phone = FakePhone();
      final repository = FakeRepository();
      final incoming = WhatsAppIncoming(
        phone: phone,
        expiry: const Duration(milliseconds: 10),
      )..attach(repository);
      addTearDown(incoming.dispose);
      repository.ring([call('a')]);
      await until(() => incoming.calls.isEmpty);
      expect(phone.log.last, 'end a');
    });
  });

  test('answered on the lock screen, before the account is read', () async {
    final rtc = FakeWebRtc();
    final phone = FakePhone()..taken = (id: 'call', name: 'Afi Mensah');
    final incoming = WhatsAppIncoming(phone: phone)..attach(null);
    addTearDown(incoming.dispose);
    phone.events.add(('call', PhoneCallAction.answer));
    await settle();
    expect(incoming.current, isNull);

    final repository = FakeRepository()..allowed = false;
    incoming.attach(repository);
    await settle();
    expect(incoming.current?.id, 'call');
    expect(incoming.customer, 'Afi Mensah');
    expect(repository.requests, isEmpty, reason: 'no access yet');
    repository
      ..allowed = true
      ..ring([call('call')]);
    await until(() => repository.operations.contains('call_answer'));
    expect(incoming.calls, isEmpty, reason: 'answered, not ringing');
    rtc.connect();
    await until(() => phone.log.contains('connected call'));
    // The phone carries the speaker, the mute and the end of the call.
    await incoming.current!.toggleSpeaker();
    expect(phone.log, contains('speaker call true'));
    phone.events.add(('call', PhoneCallAction.mute));
    await settle();
    expect(incoming.current!.muted, isTrue);
    incoming.current!.toggleMuted();
    expect(phone.log, contains('mute call false'));
    repository.ring([]);
    expect(phone.log, isNot(contains('end call')));
    phone.events.add(('call', PhoneCallAction.end));
    await until(() => incoming.current == null);
    expect(phone.log.last, 'end call');
    await until(() => repository.operations.last == 'call_end');
  });

  test('answered in 01 Chat, hung up from the status bar', () async {
    final rtc = FakeWebRtc();
    final phone = FakePhone();
    final repository = FakeRepository();
    final incoming = WhatsAppIncoming(phone: phone)..attach(repository);
    addTearDown(incoming.dispose);
    repository.ring([call('call')]);
    await settle();
    phone.log.clear();
    incoming.answer('call', name: 'Afi Mensah');
    // The phone refuses an identifier whose ringing ended.
    expect(phone.log, ['end call', 'start Afi Mensah']);
    final id = phone.started!;
    expect(id, isNot('call'));
    await until(() => repository.operations.contains('call_answer'));
    rtc.connect();
    await until(() => phone.log.contains('connected $id'));
    phone.events.add((id, PhoneCallAction.end));
    await until(() => repository.operations.last == 'call_end');
    expect(incoming.current, isNull);
    expect(phone.log.last, 'end $id');
  });

  test('a placed call is muted, then declined from the phone', () async {
    final phone = FakePhone();
    final placed = WhatsAppCall(FakeRepository(), 'a');
    addTearDown(placed.dispose);
    CarriedCall(phone, placed, name: 'Afi Mensah');
    final id = phone.started!;
    placed.toggleMuted();
    phone.events.add((id, PhoneCallAction.unmute));
    phone.events.add(('support', PhoneCallAction.end));
    await settle();
    expect(placed.muted, isFalse);
    expect(placed.isOver, isFalse);
    phone.events.add((id, PhoneCallAction.ignore));
    await settle();
    expect(placed.isOver, isTrue);
    expect(phone.log, ['start Afi Mensah', 'mute $id true', 'end $id']);
    expect(phone.events.hasListener, isFalse);
  });

  test('a support call answered on the phone is left alone', () async {
    final phone = FakePhone();
    final incoming = WhatsAppIncoming(phone: phone)..attach(FakeRepository());
    addTearDown(incoming.dispose);
    phone.events.add(('support', PhoneCallAction.answer));
    await settle();
    expect(incoming.current, isNull);
  });

  test('an iPhone never rings again for a call that ended', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final log = <String>[];
    for (final name in ['01calls/native', 'flutter_callkit_incoming']) {
      final channel = MethodChannel(name);
      messenger.setMockMethodCallHandler(channel, (call) async {
        log.add(call.method);
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    }
    await const SystemPhoneCalls().end('call');
    expect(log, ['callEnded', 'endCall']);
    log.clear();
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    await const SystemPhoneCalls().end('call');
    expect(log, ['endCall']);
  });

  test('the announcements ring for the right account only', () async {
    final phone = FakePhone();
    Future<bool> receive(Map<String, dynamic> data) =>
        ringForAnnouncedCall(data, account: 'agent', phone: phone);
    final ringing = {
      'type': 'whatsapp.call',
      'callId': 'call',
      'recipientId': 'agent',
      'title': 'Afi Mensah',
      'phone': '22890000000',
    };
    expect(await receive({...ringing, 'recipientId': 'other'}), isFalse);
    expect(await receive({...ringing, 'type': 'message.new'}), isFalse);
    expect(phone.log, isEmpty);
    expect(await receive(ringing), isTrue);
    await receive({...ringing, 'type': 'whatsapp.call.over'});
    expect(phone.log, ['ring call Afi Mensah 22890000000', 'end call']);
    // Answered here: the call goes on.
    phone.taken = (id: 'call', name: '');
    await receive({...ringing, 'type': 'whatsapp.call.over'});
    expect(phone.log, hasLength(2));
  });

  testWidgets('the phone knows about the call the agent places', (
    tester,
  ) async {
    final phone = FakePhone();
    final repository = FakeRepository();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          whatsAppPhoneCallsProvider.overrideWithValue(phone),
          agentCallActionsProvider.overrideWithValue(Microphone()),
        ],
        child: MaterialApp(
          locale: const Locale('fr'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Consumer(
            builder: (context, ref, _) => TextButton(
              onPressed: () =>
                  startWhatsAppCall(context, ref, repository, 'a', 'Afi'),
              child: const Text('Téléphone'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Téléphone'));
    await tester.pumpAndSettle();
    expect(phone.log, isEmpty);
    await tester.tap(find.text('Appeler'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(phone.log.first, 'start Afi');
    phone.events.add((phone.started!, PhoneCallAction.end));
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    expect(find.byType(WhatsAppCallScreen), findsNothing);
    expect(phone.log.last, 'end ${phone.started}');
  });

  testWidgets('the banner answers, and the call opens', (tester) async {
    final repository = FakeRepository();
    late FakeCall answered;
    final incoming = WhatsAppIncoming(
      answers: (repository, id) => answered = FakeCall(repository, id),
    )..attach(repository);
    final router = GoRouter(
      initialLocation: '/main',
      routes: [
        GoRoute(
          path: '/main',
          builder: (_, _) => const Scaffold(body: Text('Accueil')),
        ),
      ],
    );
    tester.view
      ..physicalSize = const Size(360, 640)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          whatsAppIncomingProvider.overrideWithValue(incoming),
          agentCallActionsProvider.overrideWithValue(Microphone()),
        ],
        child: MaterialApp.router(
          locale: const Locale('fr'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          routerConfig: router,
          builder: (_, child) =>
              WhatsAppIncomingHost(router: router, child: child!),
        ),
      ),
    );
    expect(find.text('Répondre'), findsNothing);
    repository.ring([
      call('a', name: 'Une boutique au nom vraiment très très long'),
      call('b', minute: 1),
    ]);
    await tester.pump();
    expect(find.text('Répondre'), findsNWidgets(2));
    expect(find.text('Appel WhatsApp · +22890000000'), findsNWidgets(2));
    await tester.tap(find.text('Ignorer').first);
    await tester.pump();
    expect(find.text('Afi Mensah'), findsOneWidget);
    await tester.tap(find.text('Répondre'));
    await tester.pumpAndSettle();
    expect(find.byType(WhatsAppCallScreen), findsOneWidget);
    expect(find.text('Répondre'), findsNothing);
    expect(answered.started, 1);

    answered.finish('Le client a raccroché.');
    await tester.pump();
    expect(find.text('Le client a raccroché.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.byType(WhatsAppCallScreen), findsNothing);
    expect(find.text('Accueil'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    incoming.dispose();
  });
}

class FakeCall extends WhatsAppCall {
  FakeCall(super.repository, super.id) : super.incoming();
  int started = 0;
  @override
  Future<void> start() async => started++;
}

class Microphone implements AgentCallActions {
  @override
  Future<bool?> microphoneGranted() async => true;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
