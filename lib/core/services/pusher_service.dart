import 'dart:async';
import 'dart:convert';
import '../utils/app_logger.dart';
import 'pusher_transport.dart';

typedef PusherEventHandler = void Function(Map<String, dynamic> data);
typedef PusherAuthorizer =
    Future<Map<String, dynamic>?> Function(String channelName, String socketId);

enum RealtimeConnectionState {
  disconnected,
  connecting,
  connected,
  reconnecting,
}

/// Shared Pusher protocol connection with desired subscriptions retained across
/// network loss. Each callback and authorization is fenced by connection epoch.
class PusherService {
  PusherService({
    PusherTransport Function()? transportFactory,
    this.retryDelay = const Duration(seconds: 2),
    this.subscribeRetryDelay = const Duration(seconds: 2),
    this.subscribeAckTimeout = const Duration(seconds: 10),
    this.maxSubscribeAttempts = 4,
  }) : _transportFactory = transportFactory ?? WebSocketPusherTransport.new;
  final PusherTransport Function() _transportFactory;
  final Duration retryDelay;

  /// First delay before a failed channel subscription is attempted again;
  /// doubled on each further attempt of the same connection.
  final Duration subscribeRetryDelay;

  /// How long a `pusher:subscribe` may wait for its acknowledgement before the
  /// channel is considered failed. Pusher reports a rejected signature as a
  /// `pusher:error` without the channel name, so silence is the only signal.
  final Duration subscribeAckTimeout;

  /// Attempts per channel and per connection before giving up until the next
  /// reconnect or [ensureAlive].
  final int maxSubscribeAttempts;
  final _logger = AppLogger();
  final _states = StreamController<RealtimeConnectionState>.broadcast(
    sync: true,
  );
  Stream<RealtimeConnectionState> get connectionStates => _states.stream;
  RealtimeConnectionState _state = RealtimeConnectionState.disconnected;
  RealtimeConnectionState get connectionState => _state;
  bool get isConnected => _state == RealtimeConnectionState.connected;
  final Map<String, Map<String, Set<PusherEventHandler>>> _handlers = {};
  final Set<String> _subscribed = {};
  final Set<String> _subscribing = {};
  final Map<String, Timer> _subscribeRetries = {};
  final Map<String, Timer> _subscribeAcks = {};
  final Map<String, int> _subscribeAttempts = {};
  PusherTransport? _transport;
  StreamSubscription<Object>? _subscription;
  Timer? _retry;
  Timer? _heartbeat;
  Timer? _handshakeTimeout;
  Timer? _pongTimeout;
  Future<void>? _opening;
  bool _probing = false;
  int _epoch = 0;
  bool _wanted = false;
  String? _socketId;
  String _apiKey = '';
  String _cluster = '';
  PusherAuthorizer? _authorizer;

  void _setState(RealtimeConnectionState state) {
    if (_state == state) {
      return;
    }
    _logger.debug('State ${_state.name} -> ${state.name}', feature: 'Pusher');
    _state = state;
    if (!_states.isClosed) {
      _states.add(state);
    }
  }

  Future<void> connect({
    required String apiKey,
    required String cluster,
    required PusherAuthorizer authorizer,
  }) async {
    if (apiKey.isEmpty) {
      return;
    }
    _apiKey = apiKey;
    _cluster = cluster;
    _authorizer = authorizer;
    _wanted = true;
    if (isConnected) {
      return;
    }
    final existing = _opening;
    if (existing != null) {
      return existing;
    }
    final opening = _open();
    _opening = opening;
    try {
      await opening;
    } finally {
      if (identical(_opening, opening)) {
        _opening = null;
      }
    }
  }

  Future<void> _open() async {
    final epoch = ++_epoch;
    _retry?.cancel();
    _setState(RealtimeConnectionState.connecting);
    final transport = _transportFactory();
    _transport = transport;
    try {
      await transport.connect(
        Uri.https('ws-$_cluster.pusher.com', '/app/$_apiKey', {
          'protocol': '7',
          'client': '01chat-dart',
          'version': '1.0',
          'flash': 'false',
        }).replace(scheme: 'wss'),
      );
      if (!_wanted || epoch != _epoch) {
        await transport.close();
        return;
      }
      _handshakeTimeout?.cancel();
      _handshakeTimeout = Timer(
        const Duration(seconds: 25),
        () => _lost(epoch),
      );
      _subscription = transport.frames.listen(
        (frame) {
          if (epoch == _epoch) {
            _onFrame(frame, epoch);
          }
        },
        onError: (Object error) {
          if (epoch == _epoch) {
            _lost(epoch);
          }
        },
        onDone: () {
          if (epoch == _epoch) {
            _lost(epoch);
          }
        },
      );
    } catch (error) {
      _logger.warning('Connection unavailable', feature: 'Pusher');
      if (epoch == _epoch) {
        _lost(epoch);
      }
    }
  }

  void _lost(int epoch, {Duration? retryAfter}) {
    if (epoch != _epoch) {
      return;
    }
    ++_epoch;
    _probing = false;
    _socketId = null;
    _subscribed.clear();
    _subscribing.clear();
    _clearSubscribeRetries();
    _heartbeat?.cancel();
    _handshakeTimeout?.cancel();
    _pongTimeout?.cancel();
    unawaited(_subscription?.cancel());
    unawaited(_transport?.close());
    _transport = null;
    if (!_wanted) {
      _setState(RealtimeConnectionState.disconnected);
      return;
    }
    _setState(RealtimeConnectionState.reconnecting);
    _retry?.cancel();
    _retry = Timer(retryAfter ?? retryDelay, () {
      if (_wanted) {
        unawaited(_open());
      }
    });
  }

  /// Checks the socket right away instead of waiting for the next heartbeat.
  ///
  /// Called when the app returns to the foreground and when a push reports a
  /// message the socket should already have delivered. iOS suspends a
  /// backgrounded app: its socket often comes back half-open while the state
  /// still reads `connected`, and the regular heartbeat (activity timeout up
  /// to 120 s, then a 30 s pong wait) would notice it minutes later, leaving
  /// the inbox and the open thread silent in the meantime.
  ///
  /// - connected: subscribes again every channel whose subscription failed or
  ///   was given up, then sends a `pusher:ping` and reconnects at once when no
  ///   pong arrives within [probeTimeout];
  /// - reconnecting: skips the remaining back-off delay.
  void ensureAlive({Duration probeTimeout = const Duration(seconds: 5)}) {
    if (!_wanted) {
      return;
    }
    switch (_state) {
      case RealtimeConnectionState.connected:
        _rearmSubscriptions();
        if (_probing) {
          return;
        }
        final epoch = _epoch;
        _probing = true;
        _logger.debug('Liveness probe', feature: 'Pusher');
        _send({'event': 'pusher:ping', 'data': {}});
        _pongTimeout?.cancel();
        _pongTimeout = Timer(probeTimeout, () {
          _probing = false;
          _logger.warning('Liveness probe timed out', feature: 'Pusher');
          _lost(epoch, retryAfter: Duration.zero);
        });
      case RealtimeConnectionState.reconnecting:
        if (_retry?.isActive ?? false) {
          _logger.debug('Reconnecting now', feature: 'Pusher');
          _retry!.cancel();
          unawaited(_open());
        }
      case RealtimeConnectionState.connecting:
      case RealtimeConnectionState.disconnected:
        break;
    }
  }

  Map<String, dynamic> _map(Object? value) {
    if (value is String) {
      try {
        value = jsonDecode(value);
      } catch (_) {
        return {};
      }
    }
    return value is Map ? Map<String, dynamic>.from(value) : {};
  }

  void _onFrame(Object frame, int epoch) {
    final envelope = _map(frame);
    final event = envelope['event']?.toString();
    final data = _map(envelope['data']);
    final channel = envelope['channel']?.toString();
    if (event == 'pusher:connection_established') {
      _handshakeTimeout?.cancel();
      _socketId = data['socket_id']?.toString();
      if (_socketId == null) {
        return;
      }
      _setState(RealtimeConnectionState.connected);
      _heartbeat?.cancel();
      final timeout = (data['activity_timeout'] as num?)?.toInt() ?? 120;
      _heartbeat = Timer.periodic(Duration(seconds: timeout.clamp(10, 120)), (
        _,
      ) {
        _send({'event': 'pusher:ping', 'data': {}});
        _pongTimeout?.cancel();
        _pongTimeout = Timer(const Duration(seconds: 30), () => _lost(epoch));
      });
      for (final name in _handlers.keys.toList()) {
        unawaited(_subscribe(name, epoch));
      }
      return;
    }
    if (event == 'pusher:ping') {
      _send({'event': 'pusher:pong', 'data': {}});
      return;
    }
    if (event == 'pusher:pong') {
      _probing = false;
      _pongTimeout?.cancel();
      return;
    }
    if (event == 'pusher:error') {
      // Pusher protocol 7: only 4100-4299 ask the client to reconnect, and
      // 4000-4099 ask it not to. Anything else (code null) is informational,
      // e.g. "Invalid key in subscription auth data" for one channel, and the
      // socket stays open. Reconnecting on those restarted the session in a
      // loop and refetched the whole inbox on every cycle.
      final code = (data['code'] as num?)?.toInt();
      _logger.warning(
        'Server error ${code ?? '-'}: ${data['message'] ?? ''}',
        feature: 'Pusher',
      );
      if (code == null || code < 4000 || code >= 4300) return;
      if (code < 4100) {
        _wanted = false;
        _lost(epoch);
        return;
      }
      _lost(epoch);
      return;
    }
    if (channel == null || event == null) {
      return;
    }
    if (event == 'pusher_internal:subscription_succeeded') {
      _subscribing.remove(channel);
      _subscribed.add(channel);
      _subscribeAcks.remove(channel)?.cancel();
      _subscribeRetries.remove(channel)?.cancel();
      _subscribeAttempts.remove(channel);
    } else if (event == 'pusher:subscription_error') {
      _logger.warning('Subscription to $channel refused', feature: 'Pusher');
      _subscribeAcks.remove(channel)?.cancel();
      _subscribing.remove(channel);
      _retrySubscribe(channel, epoch);
    }
    final callbacks = _handlers[channel]?[event]?.toList() ?? [];
    for (final handler in callbacks) {
      try {
        handler(data);
      } catch (error, stack) {
        _logger.error(
          'Event handler failed',
          feature: 'Pusher',
          error: error,
          stackTrace: stack,
        );
      }
    }
  }

  Future<void> _subscribe(String channel, int epoch) async {
    final socket = _socketId;
    if (socket == null ||
        !_handlers.containsKey(channel) ||
        _subscribed.contains(channel) ||
        !_subscribing.add(channel)) {
      return;
    }
    _subscribeRetries.remove(channel)?.cancel();
    try {
      Map<String, dynamic> auth = {};
      if (channel.startsWith('private-') || channel.startsWith('presence-')) {
        final signed = await _authorizer?.call(channel, socket);
        if (signed == null || signed['auth'] == null) {
          throw StateError('Authorization unavailable');
        }
        auth = signed;
      }
      if (epoch != _epoch ||
          !_wanted ||
          !_handlers.containsKey(channel) ||
          _subscribed.contains(channel)) {
        return;
      }
      _send({
        'event': 'pusher:subscribe',
        'data': {'channel': channel, ...auth},
      });
      _subscribeAcks.remove(channel)?.cancel();
      _subscribeAcks[channel] = Timer(subscribeAckTimeout, () {
        _subscribeAcks.remove(channel);
        if (epoch != _epoch || _subscribed.contains(channel)) {
          return;
        }
        _logger.warning(
          'Subscription to $channel not acknowledged',
          feature: 'Pusher',
        );
        _subscribing.remove(channel);
        _retrySubscribe(channel, epoch);
      });
    } catch (_) {
      if (epoch == _epoch) {
        _subscribing.remove(channel);
        // The authorization request often fails right after an iOS resume:
        // every channel is authorized again at once while the network and the
        // access token are still coming back. Without a retry the channel
        // stayed silent for the whole life of the connection.
        _retrySubscribe(channel, epoch);
      }
    }
  }

  /// Schedules another subscription attempt with exponential back-off,
  /// bounded by [maxSubscribeAttempts] per connection so a revoked access
  /// does not retry forever. [ensureAlive] and a reconnect rearm it.
  void _retrySubscribe(String channel, int epoch) {
    if (epoch != _epoch ||
        !_wanted ||
        !_handlers.containsKey(channel) ||
        _subscribeRetries.containsKey(channel)) {
      return;
    }
    final attempts = _subscribeAttempts[channel] ?? 0;
    if (attempts >= maxSubscribeAttempts) {
      _logger.warning(
        'Subscription to $channel given up until the next resume',
        feature: 'Pusher',
      );
      return;
    }
    _subscribeAttempts[channel] = attempts + 1;
    _subscribeRetries[channel] = Timer(
      subscribeRetryDelay * (1 << attempts),
      () {
        _subscribeRetries.remove(channel);
        if (epoch == _epoch && isConnected) {
          unawaited(_subscribe(channel, epoch));
        }
      },
    );
  }

  /// Gives every unconfirmed channel a fresh set of attempts, now.
  void _rearmSubscriptions() {
    final epoch = _epoch;
    _subscribeAttempts.clear();
    for (final timer in _subscribeRetries.values) {
      timer.cancel();
    }
    _subscribeRetries.clear();
    for (final name in _handlers.keys.toList()) {
      if (!_subscribed.contains(name) && !_subscribing.contains(name)) {
        unawaited(_subscribe(name, epoch));
      }
    }
  }

  void _clearSubscribeRetries() {
    for (final timer in [
      ..._subscribeRetries.values,
      ..._subscribeAcks.values,
    ]) {
      timer.cancel();
    }
    _subscribeRetries.clear();
    _subscribeAcks.clear();
    _subscribeAttempts.clear();
  }

  Future<void> bindEvent({
    required String channelName,
    required String eventName,
    required PusherEventHandler handler,
  }) async {
    _handlers
        .putIfAbsent(channelName, () => {})
        .putIfAbsent(eventName, () => {})
        .add(handler);
    if (isConnected) {
      await _subscribe(channelName, _epoch);
    }
  }

  Future<void> unbindEvent({
    required String channelName,
    required String eventName,
    PusherEventHandler? handler,
  }) async {
    final events = _handlers[channelName];
    if (events == null) {
      return;
    }
    if (handler == null) {
      events.remove(eventName);
    } else {
      events[eventName]?.remove(handler);
      if (events[eventName]?.isEmpty ?? false) {
        events.remove(eventName);
      }
    }
    if (events.isEmpty) {
      _handlers.remove(channelName);
      _subscribed.remove(channelName);
      _subscribing.remove(channelName);
      _subscribeRetries.remove(channelName)?.cancel();
      _subscribeAcks.remove(channelName)?.cancel();
      _subscribeAttempts.remove(channelName);
      if (isConnected) {
        _send({
          'event': 'pusher:unsubscribe',
          'data': {'channel': channelName},
        });
      }
    }
  }

  Future<bool> trigger({
    required String channelName,
    required String eventName,
    required Map<String, dynamic> data,
  }) async {
    if (!isConnected ||
        !_subscribed.contains(channelName) ||
        !eventName.startsWith('client-') ||
        !(channelName.startsWith('private-') ||
            channelName.startsWith('presence-'))) {
      return false;
    }
    _send({'event': eventName, 'channel': channelName, 'data': data});
    return true;
  }

  void _send(Map<String, dynamic> frame) => _transport?.send(jsonEncode(frame));
  Future<void> disconnect() async {
    _wanted = false;
    _probing = false;
    ++_epoch;
    _retry?.cancel();
    _heartbeat?.cancel();
    _handshakeTimeout?.cancel();
    _pongTimeout?.cancel();
    _socketId = null;
    _handlers.clear();
    _subscribed.clear();
    _subscribing.clear();
    _clearSubscribeRetries();
    final subscription = _subscription;
    _subscription = null;
    final transport = _transport;
    _transport = null;
    _opening = null;
    _setState(RealtimeConnectionState.disconnected);
    await subscription?.cancel();
    await transport?.close();
  }

  Future<void> dispose() async {
    await disconnect();
    await _states.close();
  }
}
