import 'dart:async';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:supplies_chat_app/core/services/pusher_service.dart';
import 'package:supplies_chat_app/core/services/pusher_transport.dart';

class FakeTransport implements PusherTransport {
  final controller = StreamController<Object>.broadcast(sync: true);
  final sent = <Map<String, dynamic>>[];
  Uri? connectedUri;
  @override
  Stream<Object> get frames => controller.stream;
  @override
  Future<void> connect(Uri uri) async {
    connectedUri = uri;
  }

  @override
  void send(String frame) =>
      sent.add(jsonDecode(frame) as Map<String, dynamic>);
  @override
  Future<void> close() async {}
  void receive(String event, Object data, [String? channel]) => controller.add(
    jsonEncode({'event': event, 'data': data, 'channel': ?channel}),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  Future<(FakeTransport, PusherService, List<RealtimeConnectionState>)>
  connected() async {
    final transport = FakeTransport();
    final service = PusherService(transportFactory: () => transport);
    final states = <RealtimeConnectionState>[];
    service.connectionStates.listen(states.add);
    await service.connect(
      apiKey: 'key',
      cluster: 'eu',
      authorizer: (_, _) async => {'auth': 'signed'},
    );
    transport.receive(
      'pusher:connection_established',
      jsonEncode({'socket_id': '1.1', 'activity_timeout': 120}),
    );
    await Future<void>.delayed(Duration.zero);
    return (transport, service, states);
  }

  test('an informational pusher:error keeps the connection open', () async {
    final (transport, service, states) = await connected();
    states.clear();
    transport.receive('pusher:error', {
      'code': null,
      'message': "Invalid key in subscription auth data: 'abc'",
    });
    await Future<void>.delayed(Duration.zero);
    expect(service.isConnected, isTrue);
    expect(states, isEmpty);
    await service.disconnect();
  });

  test('a 4100-4299 pusher:error reconnects', () async {
    final (transport, service, states) = await connected();
    states.clear();
    transport.receive('pusher:error', {'code': 4201, 'message': 'pong'});
    await Future<void>.delayed(Duration.zero);
    expect(states, contains(RealtimeConnectionState.reconnecting));
    await service.disconnect();
  });

  test('a 4000-4099 pusher:error stops without reconnecting', () async {
    final (transport, service, states) = await connected();
    states.clear();
    transport.receive('pusher:error', {'code': 4001, 'message': 'app'});
    await Future<void>.delayed(Duration.zero);
    expect(states.last, RealtimeConnectionState.disconnected);
    expect(states, isNot(contains(RealtimeConnectionState.reconnecting)));
    await service.disconnect();
  });

  test('connects to the secure Pusher websocket endpoint', () async {
    final transport = FakeTransport();
    final service = PusherService(transportFactory: () => transport);
    await service.connect(
      apiKey: 'public-key',
      cluster: 'eu',
      authorizer: (_, _) async => {'auth': 'signed'},
    );
    expect(transport.connectedUri?.scheme, 'wss');
    expect(transport.connectedUri?.host, 'ws-eu.pusher.com');
    expect(transport.connectedUri?.path, '/app/public-key');
    expect(transport.connectedUri?.queryParameters['protocol'], '7');
    await service.disconnect();
  });
  test('shared handlers survive removal of a single owner', () async {
    final transport = FakeTransport();
    final service = PusherService(transportFactory: () => transport);
    var a = 0;
    var b = 0;
    void first(Map<String, dynamic> _) {
      a++;
    }

    void second(Map<String, dynamic> _) {
      b++;
    }

    await service.bindEvent(
      channelName: 'private-test',
      eventName: 'message.new',
      handler: first,
    );
    await service.bindEvent(
      channelName: 'private-test',
      eventName: 'message.new',
      handler: second,
    );
    await service.connect(
      apiKey: 'key',
      cluster: 'eu',
      authorizer: (_, _) async => {'auth': 'signed'},
    );
    transport.receive(
      'pusher:connection_established',
      jsonEncode({'socket_id': '1.1', 'activity_timeout': 120}),
    );
    await Future<void>.delayed(Duration.zero);
    transport.receive(
      'pusher_internal:subscription_succeeded',
      '{}',
      'private-test',
    );
    await service.unbindEvent(
      channelName: 'private-test',
      eventName: 'message.new',
      handler: first,
    );
    transport.receive('message.new', '{}', 'private-test');
    expect(a, 0);
    expect(b, 1);
    await service.disconnect();
  });
  test('late authorization cannot subscribe a disconnected session', () async {
    final transport = FakeTransport();
    final authorization = Completer<Map<String, dynamic>?>();
    final service = PusherService(transportFactory: () => transport);
    await service.bindEvent(
      channelName: 'private-test',
      eventName: 'message.new',
      handler: (_) {},
    );
    await service.connect(
      apiKey: 'key',
      cluster: 'eu',
      authorizer: (_, _) => authorization.future,
    );
    transport.receive(
      'pusher:connection_established',
      jsonEncode({'socket_id': '1.1'}),
    );
    await service.disconnect();
    authorization.complete({'auth': 'old'});
    await Future<void>.delayed(Duration.zero);
    expect(
      transport.sent.where((f) => f['event'] == 'pusher:subscribe'),
      isEmpty,
    );
  });
  test('client typing is sent only after authorized subscription', () async {
    final transport = FakeTransport();
    final service = PusherService(transportFactory: () => transport);
    await service.connect(
      apiKey: 'key',
      cluster: 'eu',
      authorizer: (_, _) async => {'auth': 'signed'},
    );
    await service.bindEvent(
      channelName: 'private-test',
      eventName: 'client-typing',
      handler: (_) {},
    );
    expect(
      await service.trigger(
        channelName: 'private-test',
        eventName: 'client-typing',
        data: {'isTyping': true},
      ),
      false,
    );
    transport.receive(
      'pusher:connection_established',
      jsonEncode({'socket_id': '1.1'}),
    );
    await Future<void>.delayed(Duration.zero);
    transport.receive(
      'pusher_internal:subscription_succeeded',
      '{}',
      'private-test',
    );
    expect(
      await service.trigger(
        channelName: 'private-test',
        eventName: 'client-typing',
        data: {'isTyping': true},
      ),
      true,
    );
    await service.disconnect();
  });
  testWidgets('a socket without a Pusher handshake is retried', (tester) async {
    var attempts = 0;
    final service = PusherService(
      transportFactory: () {
        attempts++;
        return FakeTransport();
      },
    );
    await service.connect(
      apiKey: 'key',
      cluster: 'eu',
      authorizer: (_, _) async => {'auth': 'signed'},
    );
    await tester.pump(const Duration(seconds: 25));
    expect(service.connectionState, RealtimeConnectionState.reconnecting);
    await tester.pump(const Duration(seconds: 2));
    expect(attempts, 2);
    await tester.pump();
    unawaited(service.disconnect());
    await tester.pump();
  });

  group('ensureAlive (app resume / foreground push)', () {
    test('a ping answered by a pong keeps the socket', () async {
      final (transport, service, states) = await connected();
      states.clear();
      service.ensureAlive(probeTimeout: const Duration(milliseconds: 20));
      expect(transport.sent.last['event'], 'pusher:ping');
      transport.receive('pusher:pong', {});
      await Future<void>.delayed(const Duration(milliseconds: 40));
      expect(service.isConnected, isTrue);
      expect(states, isEmpty);
      await service.disconnect();
    });

    test('a half-open socket is replaced at once, without back-off', () async {
      final transports = <FakeTransport>[];
      final service = PusherService(
        transportFactory: () {
          final transport = FakeTransport();
          transports.add(transport);
          return transport;
        },
        retryDelay: const Duration(minutes: 5),
      );
      await service.connect(
        apiKey: 'key',
        cluster: 'eu',
        authorizer: (_, _) async => {'auth': 'signed'},
      );
      transports.single.receive(
        'pusher:connection_established',
        jsonEncode({'socket_id': '1.1', 'activity_timeout': 120}),
      );
      expect(service.isConnected, isTrue);
      service.ensureAlive(probeTimeout: const Duration(milliseconds: 10));
      // Repeated signals while a probe is pending send a single ping.
      service.ensureAlive(probeTimeout: const Duration(milliseconds: 10));
      expect(
        transports.single.sent.where((f) => f['event'] == 'pusher:ping'),
        hasLength(1),
      );
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(transports, hasLength(2));
      expect(service.connectionState, RealtimeConnectionState.connecting);
      await service.disconnect();
    });

    test('a pending reconnect skips the remaining back-off', () async {
      final transports = <FakeTransport>[];
      final service = PusherService(
        transportFactory: () {
          final transport = FakeTransport();
          transports.add(transport);
          return transport;
        },
        retryDelay: const Duration(minutes: 5),
      );
      await service.connect(
        apiKey: 'key',
        cluster: 'eu',
        authorizer: (_, _) async => {'auth': 'signed'},
      );
      transports.single.receive(
        'pusher:connection_established',
        jsonEncode({'socket_id': '1.1'}),
      );
      await transports.single.controller.close();
      expect(service.connectionState, RealtimeConnectionState.reconnecting);
      service.ensureAlive();
      await Future<void>.delayed(Duration.zero);
      expect(transports, hasLength(2));
      await service.disconnect();
    });

    test('does nothing once disconnected on purpose', () async {
      final (transport, service, _) = await connected();
      await service.disconnect();
      transport.sent.clear();
      service.ensureAlive();
      expect(transport.sent, isEmpty);
    });
  });

  group('channel subscription retries', () {
    Future<(FakeTransport, PusherService)> withAuthorizer(
      Future<Map<String, dynamic>?> Function() authorize, {
      int maxAttempts = 4,
    }) async {
      final transport = FakeTransport();
      final service = PusherService(
        transportFactory: () => transport,
        subscribeRetryDelay: const Duration(milliseconds: 5),
        subscribeAckTimeout: const Duration(milliseconds: 30),
        maxSubscribeAttempts: maxAttempts,
      );
      await service.bindEvent(
        channelName: 'private-conversation-1',
        eventName: 'message.new',
        handler: (_) {},
      );
      await service.connect(
        apiKey: 'key',
        cluster: 'eu',
        authorizer: (_, _) => authorize(),
      );
      transport.receive(
        'pusher:connection_established',
        jsonEncode({'socket_id': '1.1', 'activity_timeout': 120}),
      );
      await Future<void>.delayed(Duration.zero);
      return (transport, service);
    }

    Iterable<Map<String, dynamic>> subscribes(FakeTransport transport) =>
        transport.sent.where((f) => f['event'] == 'pusher:subscribe');

    test('a failed authorization is retried on the same connection', () async {
      var calls = 0;
      final (transport, service) = await withAuthorizer(() async {
        calls++;
        // First call fails like a request sent right after an iOS resume.
        return calls == 1 ? null : {'auth': 'signed'};
      });
      expect(subscribes(transport), isEmpty);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(calls, 2);
      expect(subscribes(transport), hasLength(1));
      await service.disconnect();
    });

    test('an unacknowledged subscription is sent again', () async {
      final (transport, service) = await withAuthorizer(
        () async => {'auth': 'signed'},
      );
      expect(subscribes(transport), hasLength(1));
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(subscribes(transport).length, greaterThanOrEqualTo(2));
      transport.receive(
        'pusher_internal:subscription_succeeded',
        '{}',
        'private-conversation-1',
      );
      final sent = subscribes(transport).length;
      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(subscribes(transport), hasLength(sent));
      await service.disconnect();
    });

    test('gives up after the bounded attempts, resume rearms', () async {
      var calls = 0;
      var allow = false;
      final (transport, service) = await withAuthorizer(() async {
        calls++;
        return allow ? {'auth': 'signed'} : null;
      }, maxAttempts: 2);
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(calls, 3);
      expect(subscribes(transport), isEmpty);
      allow = true;
      service.ensureAlive(probeTimeout: const Duration(seconds: 1));
      await Future<void>.delayed(Duration.zero);
      expect(calls, 4);
      expect(subscribes(transport), hasLength(1));
      await service.disconnect();
    });

    test('an unbound channel is not retried', () async {
      var calls = 0;
      final (_, service) = await withAuthorizer(() async {
        calls++;
        return null;
      });
      await service.unbindEvent(
        channelName: 'private-conversation-1',
        eventName: 'message.new',
      );
      await Future<void>.delayed(const Duration(milliseconds: 40));
      expect(calls, 1);
      await service.disconnect();
    });
  });
}
