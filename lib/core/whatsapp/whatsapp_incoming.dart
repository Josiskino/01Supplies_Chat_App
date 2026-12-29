import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../calls/agent_calls.dart';
import '../calls/desktop_call_alerts.dart';
import '../providers/realtime/push_provider.dart';
import 'whatsapp_call.dart';
import 'whatsapp_phone_calls.dart';
import 'whatsapp_repository.dart';
import 'whatsapp_store.dart';

final whatsAppPhoneCallsProvider = Provider<PhoneCalls?>(
  (_) => !kIsWeb && defaultTargetPlatform == TargetPlatform.android
      ? const AndroidPhoneCalls()
      : null,
);

/// What rings where the phone does not do it itself: the computers, and an
/// iPhone with 01 Chat on screen.
final whatsAppRingerProvider = Provider<DesktopCallAlerts?>((ref) {
  if (defaultTargetPlatform != TargetPlatform.iOS) {
    return ref.watch(desktopCallAlertsProvider);
  }
  final ringer = _InAppRinger();
  ref.onDispose(ringer.dispose);
  return ringer;
});

/// Read by the bootstrap: a call answered on the lock screen starts before
/// any screen exists.
final whatsAppIncomingProvider = Provider<WhatsAppIncoming>((ref) {
  final incoming = WhatsAppIncoming(
    phone: ref.watch(whatsAppPhoneCallsProvider),
    ringer: ref.watch(whatsAppRingerProvider),
    silent: () => ref.read(desktopRingtoneMutedProvider),
    busy: () => ref.read(agentCallsProvider).active?.isActive == true,
  );
  ref.listen(
    whatsAppRepositoryProvider,
    (_, repository) => incoming.attach(repository),
    fireImmediately: true,
  );
  // Announced by Firebase as well: the connection may be asleep.
  final announced = ref.watch(pushNotificationsProvider).foregroundMessages;
  final subscription = announced.listen((message) {
    if ('${message.data['type']}'.startsWith('whatsapp.call')) {
      unawaited(ref.read(whatsAppRepositoryProvider)?.refresh());
    }
  });
  ref.onDispose(() {
    unawaited(subscription.cancel());
    incoming.dispose();
  });
  return incoming;
});

/// The customers who call the team, and the call this agent answered.
class WhatsAppIncoming extends ChangeNotifier {
  WhatsAppIncoming({
    PhoneCalls? phone,
    DesktopCallAlerts? ringer,
    bool Function()? silent,
    bool Function()? busy,
    this.expiry = const Duration(seconds: 75),
    this.answers = WhatsAppCall.incoming,
  }) : _phone = phone,
       _ringer = ringer,
       _silent = silent ?? _no,
       _busy = busy ?? _no {
    _actions = phone?.actions.listen(_acted);
  }

  static bool _no() => false;

  final PhoneCalls? _phone;
  final DesktopCallAlerts? _ringer;
  final bool Function() _silent;
  final bool Function() _busy;

  /// Without news from the server, a call stops ringing after this time.
  final Duration expiry;
  final WhatsAppCall Function(WhatsAppRepository repository, String id) answers;

  WhatsAppRepository? _repository;
  StreamSubscription<(String, PhoneCallAction)>? _actions;
  final _expiries = <String, Timer>{};

  /// Refused here, answered here or too old: they do not ring again.
  final _silenced = <String>{};
  final _rung = <String>{};
  bool _disposed = false;

  /// The calls to show, from the oldest.
  List<WhatsAppRow> get calls => List.unmodifiable(_calls);
  List<WhatsAppRow> _calls = const [];

  /// The call this agent answered, until it is over.
  WhatsAppCall? get current => _current;
  WhatsAppCall? _current;
  String get customer => _customer;
  String _customer = '';

  /// The phone itself carries the current call.
  bool _carried = false;
  bool _announced = false;
  bool _muted = false;

  /// Answered from the phone before the account was read.
  ({String id, String name})? _waiting;

  void attach(WhatsAppRepository? repository) {
    if (identical(repository, _repository)) return;
    // Another account, or none: its calls end with it.
    if (_repository != null) _current?.hangUp();
    _repository?.removeListener(_changed);
    _repository = repository;
    repository?.addListener(_changed);
    _changed();
    if (repository == null) return;
    final waiting = _waiting;
    _waiting = null;
    if (waiting != null) {
      answer(waiting.id, name: waiting.name, fromPhone: true);
    } else {
      unawaited(_resume());
    }
  }

  /// The phone started 01 Chat because the agent answered.
  Future<void> _resume() async {
    try {
      final call = await _phone?.answered();
      if (call == null || _disposed || _current != null) return;
      if (_silenced.contains(call.id)) return;
      answer(call.id, name: call.name, fromPhone: true);
    } catch (_) {
      // Unreadable: the call keeps ringing for the others.
    }
  }

  void _changed() {
    if (_disposed) return;
    final repository = _repository;
    final ringing = repository?.allows('call_answer') == true
        ? repository!.ringing
        : const <WhatsAppRow>[];
    final ids = {for (final call in ringing) call['id'] as String};
    for (final id in _expiries.keys.toList()) {
      if (!ids.contains(id)) _expiries.remove(id)?.cancel();
    }
    for (final id in ids) {
      _expiries.putIfAbsent(id, () => Timer(expiry, () => ignore(id)));
    }
    // One call at a time: the next customer rings for the colleagues.
    final taken = WhatsAppCall.ongoing != null || _busy();
    final calls = [
      if (!taken)
        for (final call in ringing)
          if (!_silenced.contains(call['id'])) call,
    ]..sort((a, b) => '${a['at']}'.compareTo('${b['at']}'));
    final shown = {for (final call in calls) call['id'] as String};
    for (final id in _rung.difference(shown)) {
      _rung.remove(id);
      if (id != _current?.id) unawaited(_quietly(_phone?.end(id)));
    }
    for (final call in calls) {
      final id = call['id'] as String;
      if (!_rung.add(id)) continue;
      unawaited(
        _quietly(
          _phone?.ring(
            id: id,
            name: nameOf(call),
            phone: '${call['phone'] ?? ''}',
          ),
        ),
      );
      unawaited(
        _quietly(
          _ringer?.ring(
            title: nameOf(call),
            body: 'Appel WhatsApp',
            silent: _silent(),
          ),
        ),
      );
    }
    if (calls.isEmpty && _calls.isNotEmpty) {
      unawaited(_quietly(_ringer?.stop()));
    }
    if (listEquals(
      [for (final call in calls) call['id']],
      [for (final call in _calls) call['id']],
    )) {
      return;
    }
    _calls = calls;
    notifyListeners();
  }

  static Future<void> _quietly(Future<void>? work) async {
    try {
      await work;
    } catch (_) {
      // A phone that does not ring still shows the call in 01 Chat.
    }
  }

  static String nameOf(WhatsAppRow call) {
    final name = '${call['name'] ?? ''}'.trim();
    if (name.isNotEmpty) return name;
    final phone = '${call['phone'] ?? ''}';
    return phone.isEmpty ? 'Client WhatsApp' : '+$phone';
  }

  void _acted((String, PhoneCallAction) event) {
    final (id, action) = event;
    final mine = _carried && _current?.id == id;
    switch (action) {
      case PhoneCallAction.answer:
        unawaited(_answeredOnPhone(id));
      case PhoneCallAction.ignore:
        if (!mine && _rung.contains(id)) ignore(id);
      case PhoneCallAction.end:
        if (mine) _current?.hangUp();
      case PhoneCallAction.mute || PhoneCallAction.unmute:
        if (!mine) return;
        _muted = action == PhoneCallAction.mute;
        if (_current!.muted != _muted) _current!.toggleMuted();
    }
  }

  Future<void> _answeredOnPhone(String id) async {
    final row = _calls.where((call) => call['id'] == id).firstOrNull;
    // Support calls are answered on the phone too: only ours carry the mark.
    final call = row == null
        ? await _phone?.answered()
        : (id: id, name: nameOf(row));
    if (_disposed || call == null || call.id != id) return;
    if (_repository == null) {
      _waiting = call;
    } else {
      answer(id, name: call.name, fromPhone: true);
    }
  }

  /// Stops ringing here. The customer keeps ringing for the colleagues.
  void ignore(String id) {
    if (_disposed) return;
    _silenced.add(id);
    _changed();
  }

  void answer(String id, {required String name, bool fromPhone = false}) {
    final repository = _repository;
    if (repository == null || _current?.id == id) return;
    // Answering another customer closes the call in progress.
    WhatsAppCall.ongoing?.hangUp();
    final call = answers(repository, id);
    _silenced.add(id);
    _current = call;
    _customer = name.isEmpty ? 'Client WhatsApp' : name;
    _carried = fromPhone && _phone != null;
    _announced = false;
    _muted = false;
    if (_carried) call.systemSpeaker = (on) => _phone!.speaker(id, on);
    call.addListener(() => _progressed(call));
    // The phone still rings for a call answered in 01 Chat.
    if (!fromPhone) _rung.remove(id);
    if (!fromPhone) unawaited(_quietly(_phone?.end(id)));
    _changed();
    notifyListeners();
    unawaited(_start(repository, call));
  }

  /// 01 Chat may have just been started by the answer: the access comes first.
  Future<void> _start(WhatsAppRepository repository, WhatsAppCall call) async {
    if (!repository.allows('call_answer')) {
      final ready = Completer<void>();
      void check() {
        if (repository.allows('call_answer') && !ready.isCompleted) {
          ready.complete();
        }
      }

      repository.addListener(check);
      await ready.future.timeout(const Duration(seconds: 20), onTimeout: () {});
      if (!_disposed) repository.removeListener(check);
    }
    if (!call.isOver) await call.start();
  }

  void _progressed(WhatsAppCall call) {
    if (_disposed) return;
    if (_carried && identical(call, _current)) {
      if (call.phase == WhatsAppCallPhase.active && !_announced) {
        _announced = true;
        unawaited(_quietly(_phone?.connected(call.id)));
      }
      if (call.muted != _muted) {
        _muted = call.muted;
        unawaited(_quietly(_phone?.mute(call.id, _muted)));
      }
    }
    if (!call.isOver) return;
    if (identical(call, _current)) {
      if (_carried) unawaited(_quietly(_phone?.end(call.id)));
      _carried = false;
      _current = null;
      notifyListeners();
    }
    _changed();
    // The call takes its place in the conversation and in the Calls tab.
    unawaited(_repository?.refresh());
  }

  @override
  void dispose() {
    _disposed = true;
    _current?.hangUp();
    unawaited(_actions?.cancel());
    for (final timer in _expiries.values) {
      timer.cancel();
    }
    _repository?.removeListener(_changed);
    super.dispose();
  }
}

/// An iPhone with 01 Chat on screen. Silent when the phone is.
class _InAppRinger implements DesktopCallAlerts {
  final _player = AudioPlayer(playerId: '01chat-whatsapp-call');
  bool _ringing = false;

  @override
  Future<void> ring({
    required String title,
    required String body,
    required bool silent,
  }) async {
    if (_ringing || silent) return;
    _ringing = true;
    await _player.setAudioContext(
      AudioContext(
        iOS: AudioContextIOS(category: AVAudioSessionCategory.ambient),
      ),
    );
    await _player.setReleaseMode(ReleaseMode.loop);
    // Answered while it was getting ready.
    if (!_ringing) return;
    await _player.play(AssetSource('sounds/incoming_call.wav'));
  }

  @override
  Future<void> stop() async {
    _ringing = false;
    await _player.stop();
  }

  void dispose() => unawaited(_player.dispose());
}
