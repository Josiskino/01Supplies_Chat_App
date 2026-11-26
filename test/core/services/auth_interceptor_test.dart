import 'dart:async';
import 'dart:convert';
import 'dart:io' show HttpDate;
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supplies_chat_app/core/abstract/api_client_interface.dart';
import 'package:supplies_chat_app/core/abstract/local_storage_interface.dart';
import 'package:supplies_chat_app/core/services/api_client.dart';
import 'package:supplies_chat_app/core/services/auth_interceptor.dart';
import 'package:supplies_chat_app/core/utils/api_types.dart';
import 'package:supplies_chat_app/core/services/local_storage/shared_preferences_storage.dart';
import 'package:supplies_chat_app/core/utils/preferences.dart';

import '../../helpers/test_environment.dart';

/// In-memory replacement for SharedPreferences.
class _MemoryStorage implements LocalStorageInterface {
  final Map<String, Object> values = {};

  @override
  Future<String> getString(String key) async => values[key] as String? ?? '';
  @override
  Future<int> getInt(String key) async => values[key] as int? ?? 0;
  @override
  Future<bool?> getBool(String key) async => values[key] as bool?;
  @override
  Future<bool> setString(String key, String value) async {
    values[key] = value;
    return true;
  }

  @override
  Future<bool> setInt(String key, int value) async {
    values[key] = value;
    return true;
  }

  @override
  Future<bool> setBool(String key, bool value) async {
    values[key] = value;
    return true;
  }

  @override
  Future<bool> remove(String key) async => values.remove(key) != null;
  @override
  Future<bool> clear() async {
    values.clear();
    return true;
  }
}

typedef _Handler = Future<ResponseBody> Function(RequestOptions options);

/// Fake HTTP adapter that records requests and tracks concurrency.
class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.handler);

  final _Handler handler;
  final List<RequestOptions> requests = [];
  int inFlight = 0;
  int maxInFlight = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    inFlight++;
    if (inFlight > maxInFlight) maxInFlight = inFlight;
    try {
      return await handler(options);
    } finally {
      inFlight--;
    }
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _json(int status, Object body) => ResponseBody.fromString(
  jsonEncode(body),
  status,
  headers: {
    Headers.contentTypeHeader: [Headers.jsonContentType],
  },
);

ResponseBody _jsonWithHeaders(
  int status,
  Object body,
  Map<String, List<String>> headers,
) => ResponseBody.fromString(
  jsonEncode(body),
  status,
  headers: {
    Headers.contentTypeHeader: [Headers.jsonContentType],
    ...headers,
  },
);

/// Unsigned JWT carrying [claims] (the client never checks signatures).
String _jwt(Map<String, Object> claims) {
  String part(Object json) =>
      base64Url.encode(utf8.encode(jsonEncode(json))).replaceAll('=', '');
  return '${part({'alg': 'HS256', 'typ': 'JWT'})}.${part(claims)}.signature';
}

int _epochSeconds(DateTime time) => time.millisecondsSinceEpoch ~/ 1000;

String? _bearer(RequestOptions o) => o.headers['Authorization'] as String?;

const _oldToken = 'old-access-token-0123456789';
const _newToken = 'new-access-token-9876543210';

Map<String, Object> _refreshBody() => {
  'data': {
    'tokens': {
      'access': {
        'token': _newToken,
        'expires': DateTime.now()
            .add(const Duration(hours: 1))
            .toIso8601String(),
      },
      'refresh': {'token': 'new-refresh-token'},
    },
  },
};

void main() {
  late _MemoryStorage storage;
  late int logoutCount;

  setUpAll(setUpTestEnvironment);
  tearDownAll(
    () => SharedPreferencesHelper.setStorage(SharedPreferencesStorage()),
  );

  setUp(() {
    AuthInterceptor.resetForTesting();
    storage = _MemoryStorage();
    SharedPreferencesHelper.setStorage(storage);
    storage.values
      ..['token'] = _oldToken
      ..['token_expires'] = DateTime.now()
          .add(const Duration(hours: 1))
          .toIso8601String()
      ..['refresh_token'] = 'old-refresh-token';
    logoutCount = 0;
    onAuthInterceptorFailure = () => logoutCount++;
  });

  tearDown(() {
    onAuthInterceptorFailure = null;
    AuthInterceptor.resetForTesting();
  });

  ({DioClient client, _FakeAdapter api, _FakeAdapter refresh}) build({
    required _Handler api,
    required _Handler refresh,
  }) {
    final apiAdapter = _FakeAdapter(api);
    final refreshAdapter = _FakeAdapter(refresh);
    final dio = Dio(BaseOptions(baseUrl: 'https://api.test/api/'))
      ..httpClientAdapter = apiAdapter;
    final refreshDio = Dio(BaseOptions(baseUrl: 'https://api.test/api/'))
      ..httpClientAdapter = refreshAdapter;
    return (
      client: DioClient(dio: dio, refreshDio: refreshDio),
      api: apiAdapter,
      refresh: refreshAdapter,
    );
  }

  Future<ApiResult<Map<String, dynamic>>> get(DioClient client, String path) =>
      client.request<Map<String, dynamic>>(
        path: path,
        method: HttpMethod.get,
        fromJson: (json) => json,
      );

  test('concurrent requests run in parallel', () async {
    final gate = Completer<void>();
    final env = build(
      api: (o) async {
        await gate.future;
        return _json(200, {'ok': true});
      },
      refresh: (o) async => _json(200, _refreshBody()),
    );

    final futures = [for (var i = 0; i < 5; i++) get(env.client, '/items/$i')];
    // Let every request reach the adapter while the gate is closed.
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(env.api.inFlight, 5);

    gate.complete();
    final results = await Future.wait(futures);
    expect(results, everyElement(isA<ApiSuccess<Map<String, dynamic>>>()));
    expect(env.api.maxInFlight, 5);
    expect(env.refresh.requests, isEmpty);
    expect(env.api.requests.map(_bearer), everyElement('Bearer $_oldToken'));
  });

  test(
    'concurrent 401s trigger exactly one refresh and one retry each',
    () async {
      final refreshGate = Completer<void>();
      final env = build(
        api: (o) async => _bearer(o) == 'Bearer $_newToken'
            ? _json(200, {'path': o.path})
            : _json(401, {'message': 'expired'}),
        refresh: (o) async {
          await refreshGate.future;
          return _json(200, _refreshBody());
        },
      );

      final futures = [
        for (var i = 0; i < 3; i++) get(env.client, '/items/$i'),
      ];
      await Future<void>.delayed(const Duration(milliseconds: 50));
      refreshGate.complete();
      final results = await Future.wait(futures);

      expect(results, everyElement(isA<ApiSuccess<Map<String, dynamic>>>()));
      expect(env.refresh.requests, hasLength(1));
      expect(env.refresh.requests.single.data, {
        'refreshToken': 'old-refresh-token',
        // No role claim and no stored profile: staff fallback.
        'role': AuthInterceptor.fallbackRole,
      });
      // 3 originals with the old token + exactly 3 retries with the new one.
      expect(env.api.requests, hasLength(6));
      expect(
        env.api.requests.where((o) => _bearer(o) == 'Bearer $_newToken'),
        hasLength(3),
      );
      expect(storage.values['token'], _newToken);
      expect(storage.values['refresh_token'], 'new-refresh-token');
      expect(logoutCount, 0);
    },
  );

  test('a 401 arriving after the refresh reuses the new token', () async {
    final env = build(
      api: (o) async {
        if (_bearer(o) == 'Bearer $_newToken') return _json(200, {});
        // The second request is slower: its 401 lands after the refresh.
        if (o.path.endsWith('/slow')) {
          await Future<void>.delayed(const Duration(milliseconds: 100));
        }
        return _json(401, {});
      },
      refresh: (o) async => _json(200, _refreshBody()),
    );

    final results = await Future.wait([
      get(env.client, '/fast'),
      get(env.client, '/slow'),
    ]);

    expect(results, everyElement(isA<ApiSuccess<Map<String, dynamic>>>()));
    expect(env.refresh.requests, hasLength(1));
  });

  test('refresh rejection logs out once and fails every waiter', () async {
    final refreshGate = Completer<void>();
    final env = build(
      api: (o) async => _json(401, {'message': 'expired'}),
      refresh: (o) async {
        await refreshGate.future;
        return _json(401, {'message': 'invalid refresh token'});
      },
    );

    final futures = [for (var i = 0; i < 3; i++) get(env.client, '/items/$i')];
    await Future<void>.delayed(const Duration(milliseconds: 50));
    refreshGate.complete();
    final results = await Future.wait(futures);

    for (final result in results) {
      expect(result, isA<ApiError<Map<String, dynamic>>>());
      expect((result as ApiError).statusCode, 401);
    }
    expect(env.refresh.requests, hasLength(1));
    expect(logoutCount, 1);
    expect(env.api.requests, hasLength(3), reason: 'no retry after failure');
    expect(storage.values.containsKey('token'), isFalse);
    expect(storage.values.containsKey('refresh_token'), isFalse);
  });

  test(
    'transient refresh error fails the request without logging out',
    () async {
      final env = build(
        api: (o) async => _json(401, {}),
        refresh: (o) async => _json(503, {}),
      );

      final result = await get(env.client, '/items');

      expect(result, isA<ApiError<Map<String, dynamic>>>());
      expect(env.refresh.requests, hasLength(1));
      expect(logoutCount, 0);
      expect(storage.values['token'], _oldToken);
    },
  );

  test('a 401 on the refresh endpoint does not loop', () async {
    final env = build(
      api: (o) async => _json(401, {}),
      refresh: (o) async => _json(200, _refreshBody()),
    );

    final result = await get(env.client, '/auth/refresh-tokens');

    expect(result, isA<ApiError<Map<String, dynamic>>>());
    expect(env.api.requests, hasLength(1));
    expect(env.refresh.requests, isEmpty);
    expect(logoutCount, 0);
  });

  test('a request retried once and still 401 is not retried again', () async {
    final env = build(
      api: (o) async => _json(401, {}),
      refresh: (o) async => _json(200, _refreshBody()),
    );

    final result = await get(env.client, '/items');

    expect(result, isA<ApiError<Map<String, dynamic>>>());
    expect(env.refresh.requests, hasLength(1));
    expect(env.api.requests, hasLength(2));
  });

  test(
    'a request started during a refresh waits and uses the new token',
    () async {
      final refreshGate = Completer<void>();
      final env = build(
        api: (o) async =>
            _bearer(o) == 'Bearer $_newToken' ? _json(200, {}) : _json(401, {}),
        refresh: (o) async {
          await refreshGate.future;
          return _json(200, _refreshBody());
        },
      );

      final first = get(env.client, '/first');
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(env.refresh.requests, hasLength(1), reason: 'refresh in flight');

      final second = get(env.client, '/second');
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(
        env.api.requests.where((o) => o.path.endsWith('/second')),
        isEmpty,
        reason: 'the new request waits for the refresh',
      );

      refreshGate.complete();
      final results = await Future.wait([first, second]);

      expect(results, everyElement(isA<ApiSuccess<Map<String, dynamic>>>()));
      final secondRequests = env.api.requests
          .where((o) => o.path.endsWith('/second'))
          .toList();
      expect(secondRequests, hasLength(1));
      expect(_bearer(secondRequests.single), 'Bearer $_newToken');
      expect(env.refresh.requests, hasLength(1));
    },
  );

  test(
    'an expiring token is refreshed once before concurrent requests',
    () async {
      storage.values['token_expires'] = DateTime.now()
          .add(const Duration(seconds: 5))
          .toIso8601String();
      final env = build(
        api: (o) async => _json(200, {}),
        refresh: (o) async => _json(200, _refreshBody()),
      );

      final results = await Future.wait([
        for (var i = 0; i < 4; i++) get(env.client, '/items/$i'),
      ]);

      expect(results, everyElement(isA<ApiSuccess<Map<String, dynamic>>>()));
      expect(env.refresh.requests, hasLength(1));
      expect(env.api.requests.map(_bearer), everyElement('Bearer $_newToken'));
    },
  );

  test('requests without a session never trigger a refresh', () async {
    storage.values.clear();
    final env = build(
      api: (o) async => _json(401, {}),
      refresh: (o) async => _json(200, _refreshBody()),
    );

    final result = await get(env.client, '/items');

    expect(result, isA<ApiError<Map<String, dynamic>>>());
    expect(env.api.requests.single.headers['Authorization'], isNull);
    expect(env.refresh.requests, isEmpty);
    expect(logoutCount, 0);
  });

  test('a 429 on refresh keeps the session and pauses refresh calls', () async {
    final env = build(
      api: (o) async => _json(401, {}),
      refresh: (o) async => _jsonWithHeaders(
        429,
        {'error': 'Too many requests', 'retryAfter': 120},
        {
          'retry-after': ['120'],
        },
      ),
    );

    final first = await get(env.client, '/items/1');
    final second = await get(env.client, '/items/2');

    expect(first, isA<ApiError<Map<String, dynamic>>>());
    expect(second, isA<ApiError<Map<String, dynamic>>>());
    expect(env.refresh.requests, hasLength(1), reason: 'cooldown honored');
    expect(logoutCount, 0);
    expect(storage.values['token'], _oldToken);
    expect(storage.values['refresh_token'], 'old-refresh-token');
  });

  test('the refresh is tried again once the cooldown is over', () async {
    var now = DateTime(2026, 11, 26, 12);
    AuthInterceptor.clock = () => now;
    storage.values['token_expires'] = now
        .add(const Duration(hours: 1))
        .toIso8601String();
    var refreshCalls = 0;
    final env = build(
      api: (o) async =>
          _bearer(o) == 'Bearer $_newToken' ? _json(200, {}) : _json(401, {}),
      refresh: (o) async =>
          ++refreshCalls == 1 ? _json(502, {}) : _json(200, _refreshBody()),
    );

    expect(await get(env.client, '/a'), isA<ApiError<Map<String, dynamic>>>());
    now = now.add(AuthInterceptor.transientCooldown);
    expect(
      await get(env.client, '/b'),
      isA<ApiSuccess<Map<String, dynamic>>>(),
    );
    expect(env.refresh.requests, hasLength(2));
    expect(logoutCount, 0);
  });

  test('a network error during refresh never logs out', () async {
    final env = build(
      api: (o) async => _json(401, {}),
      refresh: (o) async => throw DioException.connectionError(
        requestOptions: o,
        reason: 'offline',
      ),
    );

    final results = await Future.wait([
      for (var i = 0; i < 3; i++) get(env.client, '/items/$i'),
    ]);

    expect(results, everyElement(isA<ApiError<Map<String, dynamic>>>()));
    expect(env.refresh.requests, hasLength(1));
    expect(logoutCount, 0);
    expect(storage.values['token'], _oldToken);
    expect(storage.values['refresh_token'], 'old-refresh-token');
  });

  test('a generic 500 on refresh keeps the session', () async {
    final env = build(
      api: (o) async => _json(401, {}),
      refresh: (o) async => _json(500, {
        'success': false,
        'message': 'Database error',
        'errorCode': 'DATABASE_ERROR',
      }),
    );

    expect(
      await get(env.client, '/items'),
      isA<ApiError<Map<String, dynamic>>>(),
    );
    expect(logoutCount, 0);
    expect(storage.values['refresh_token'], 'old-refresh-token');
  });

  test(
    'a rotated-away refresh token (500 Invalid refresh token) logs out',
    () async {
      final env = build(
        api: (o) async => _json(401, {}),
        refresh: (o) async => _json(500, {
          'success': false,
          'message': 'Invalid refresh token',
          'errorMessages': [
            {'path': '', 'message': 'Invalid refresh token'},
          ],
          'errorCode': 'GENERAL_ERROR',
        }),
      );

      expect(
        await get(env.client, '/items'),
        isA<ApiError<Map<String, dynamic>>>(),
      );
      expect(logoutCount, 1);
      expect(storage.values.containsKey('token'), isFalse);
    },
  );

  test('a rejection does not end a session signed in meanwhile', () async {
    final env = build(
      api: (o) async => _json(401, {}),
      refresh: (o) async {
        // The user signs in again while the old refresh is in flight.
        storage.values
          ..['token'] = 'fresh-session-token-000000'
          ..['refresh_token'] = 'fresh-session-refresh';
        return _json(401, {'message': 'Invalid token'});
      },
    );

    await get(env.client, '/items');

    expect(logoutCount, 0);
    expect(storage.values['refresh_token'], 'fresh-session-refresh');
  });

  test('the refresh sends the role claimed by the refresh token', () async {
    final refreshJwt = _jwt({
      'id': 'u1',
      'role': 'logistic',
      'type': 'refresh',
    });
    storage.values
      ..['refresh_token'] = refreshJwt
      ..['user_profile'] = jsonEncode({'role': 'admin'});
    final env = build(
      api: (o) async =>
          _bearer(o) == 'Bearer $_newToken' ? _json(200, {}) : _json(401, {}),
      refresh: (o) async => _json(200, _refreshBody()),
    );

    await get(env.client, '/items');

    expect(env.refresh.requests.single.data, {
      'refreshToken': refreshJwt,
      'role': 'logistic',
    });
  });

  test('a JWT about to expire is refreshed before the request', () async {
    final now = DateTime.now();
    final access = _jwt({
      'exp': _epochSeconds(now.add(const Duration(seconds: 20))),
    });
    storage.values
      ..['token'] = access
      // Stale stored expiry: the JWT claim wins.
      ..['token_expires'] = now.add(const Duration(hours: 1)).toIso8601String();
    final env = build(
      api: (o) async => _json(200, {}),
      refresh: (o) async => _json(200, _refreshBody()),
    );

    await get(env.client, '/items');

    expect(env.refresh.requests, hasLength(1));
    expect(_bearer(env.api.requests.single), 'Bearer $_newToken');
  });

  test(
    'a device clock ahead of the server does not cause refresh storms',
    () async {
      final serverNow = DateTime.now().toUtc();
      // Device clock two hours ahead: every token looks expired locally.
      var deviceNow = serverNow.add(const Duration(hours: 2));
      AuthInterceptor.clock = () => deviceNow;
      final access = _jwt({
        'exp': _epochSeconds(serverNow.add(const Duration(minutes: 15))),
      });
      storage.values['token'] = access;
      final dateHeader = {
        'date': [HttpDate.format(serverNow)],
      };
      final env = build(
        api: (o) async => _jsonWithHeaders(200, {}, dateHeader),
        refresh: (o) async => _jsonWithHeaders(200, _refreshBody(), dateHeader),
      );

      // The very first request may refresh (offset not known yet); after the
      // first response, the server clock is used and no refresh follows.
      for (var i = 0; i < 10; i++) {
        await get(env.client, '/items/$i');
      }
      // Past the post-refresh guard: only the server clock offset protects.
      deviceNow = deviceNow.add(const Duration(minutes: 2));
      for (var i = 0; i < 10; i++) {
        await get(env.client, '/later/$i');
      }

      expect(env.refresh.requests.length, lessThanOrEqualTo(1));
      expect(logoutCount, 0);
    },
  );

  test('freshAccessToken refreshes an expiring token once', () async {
    storage.values['token_expires'] = DateTime.now()
        .add(const Duration(seconds: 5))
        .toIso8601String();
    final env = build(
      api: (o) async => _json(200, {}),
      refresh: (o) async => _json(200, _refreshBody()),
    );

    final tokens = await Future.wait([
      AuthInterceptor.freshAccessToken(),
      AuthInterceptor.freshAccessToken(),
    ]);

    expect(tokens, everyElement(_newToken));
    expect(env.refresh.requests, hasLength(1));
  });

  group('refresh outcome classification', () {
    Future<void> refreshWith(_Handler refresh) async {
      final env = build(api: (o) async => _json(401, {}), refresh: refresh);
      await get(env.client, '/items');
    }

    test('a 400 keeps the session', () async {
      await refreshWith((o) async => _json(400, {'message': 'Bad request'}));
      expect(logoutCount, 0);
      expect(storage.values['refresh_token'], 'old-refresh-token');
    });

    test('a timeout keeps the session', () async {
      await refreshWith(
        (o) async => throw DioException.receiveTimeout(
          timeout: const Duration(seconds: 30),
          requestOptions: o,
        ),
      );
      expect(logoutCount, 0);
      expect(storage.values['refresh_token'], 'old-refresh-token');
    });

    test('a malformed 200 keeps the session', () async {
      await refreshWith((o) async => _json(200, {'data': {}}));
      expect(logoutCount, 0);
      expect(storage.values['token'], _oldToken);
    });

    test('a 403 (banned or suspended) ends the session', () async {
      await refreshWith((o) async => _json(403, {'message': 'Account banned'}));
      expect(logoutCount, 1);
    });

    test('a 401 SESSION_REVOKED ends the session', () async {
      await refreshWith(
        (o) async => _json(401, {
          'message': 'Session revoked',
          'errorCode': 'SESSION_REVOKED',
        }),
      );
      expect(logoutCount, 1);
    });

    test('a 500 User not found or inactive ends the session', () async {
      await refreshWith(
        (o) async => _json(500, {'message': 'User not found or inactive'}),
      );
      expect(logoutCount, 1);
    });
  });

  test(
    'the replay keeps query, custom headers and the client interceptors',
    () async {
      final env = build(
        api: (o) async =>
            _bearer(o) == 'Bearer $_newToken' ? _json(200, {}) : _json(401, {}),
        refresh: (o) async => _json(200, _refreshBody()),
      );

      final result = await env.client.request<Map<String, dynamic>>(
        path: '/items',
        method: HttpMethod.get,
        queryParameters: {'page': 2},
        headers: {'X-Trace': 'abc'},
        fromJson: (json) => json,
      );

      expect(result, isA<ApiSuccess<Map<String, dynamic>>>());
      final replay = env.api.requests.last;
      expect(replay.queryParameters, {'page': 2});
      expect(replay.headers['X-Trace'], 'abc');
      expect(replay.extra[AuthInterceptor.retriedExtraKey], isTrue);
    },
  );
}
