import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../flavors.dart';
import '../providers/realtime/push_provider.dart';
import '../services/push_notification_service.dart';
import '../services/push_picture.dart';
import '../services/wattisend_session.dart';
import 'whatsapp_incoming.dart';
import 'whatsapp_phone_calls.dart';

/// Tells Wattisend on which phone the agent wants the messages of customers.
/// Watched by the application itself: the tab does not have to be open.
final whatsAppPhoneProvider = Provider<WhatsAppPhone>((ref) {
  final phone = WhatsAppPhone(
    ref.watch(pushNotificationsProvider),
    () => ref.mounted ? ref.read(wattisendSessionProvider) : null,
    apple:
        defaultTargetPlatform == TargetPlatform.iOS &&
            ref.watch(whatsAppPhoneCallsProvider) != null
        ? const AppleCallTokens()
        : null,
  );
  ref.listen(
    whatsappPermissionsProvider,
    (_, access) => phone.sync(allowed: access.value?.contains('read') == true),
    fireImmediately: true,
  );
  ref.onDispose(phone.dispose);
  return phone;
});

class WhatsAppPhone {
  WhatsAppPhone(
    this._push,
    this._session, {
    this.retry = const Duration(seconds: 30),
    AppleCallTokens? apple,
  }) : _apple = apple {
    _push.phoneToken.addListener(_tokenChanged);
    _callToken = apple?.changes.listen((_) => _tokenChanged());
  }

  final PushNotificationService _push;
  final WattisendSession? Function() _session;
  final Duration retry;

  /// An iPhone needs a second token to open its call screen.
  final AppleCallTokens? _apple;
  StreamSubscription<void>? _callToken;
  bool _allowed = false;
  bool _disposed = false;
  Timer? _timer;
  int _failures = 0;

  /// The session and the tokens Wattisend already knows.
  (WattisendSession, String, AppleCallToken?)? _registered;
  Future<void> _work = Future.value();

  void dispose() {
    _disposed = true;
    _timer?.cancel();
    unawaited(_callToken?.cancel());
    _push.phoneToken.removeListener(_tokenChanged);
  }

  void _tokenChanged() => sync(allowed: _allowed);

  void sync({required bool allowed}) {
    _allowed = allowed;
    _timer?.cancel();
    _work = _work.then((_) => _register()).catchError((Object _) {});
  }

  Future<void> _register() async {
    final token = _push.phoneToken.value;
    final session = _session();
    if (_disposed || !_allowed || session == null || token == null) return;
    AppleCallToken? callToken;
    try {
      callToken = await _apple?.read();
    } catch (_) {
      // The notification that rings stays.
    }
    if (_registered == (session, token, callToken)) return;
    final done = await session.registerPhone(
      deviceId: await _push.deviceId,
      platform: _push.platform,
      token: token,
      callToken: callToken,
    );
    if (done) {
      _failures = 0;
      await rememberPushPictureOrigin(FlavorConfig.wattisendOrigin);
      _registered = (session, token, callToken);
    } else if (!_disposed) {
      // Less and less often: a server may refuse for good.
      _timer = Timer(
        retry * (1 << math.min(_failures++, 6)),
        () => sync(allowed: _allowed),
      );
    }
  }

  /// The agent signs out: nothing of the customers may show here any more.
  Future<void> forget() async {
    final session = _session();
    final registered = _registered;
    _allowed = false;
    _registered = null;
    _timer?.cancel();
    if (session == null || registered == null) return;
    await session.forgetPhone(await _push.deviceId);
  }
}
