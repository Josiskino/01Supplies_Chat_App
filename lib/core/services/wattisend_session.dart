import 'dart:async';
import 'dart:io' show HttpClient;

import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;

import '../../flavors.dart';
import '../abstract/api_client_interface.dart';
import '../providers/auth/auth_provider.dart';
import '../providers/request/api_provider.dart';
import '../utils/api_types.dart';
import 'whatsapp_updates.dart';

typedef ConnectJson = Map<String, dynamic>;

// Never inherit 01Supplies interceptors, cookies or API keys.
final wattisendDioProvider = Provider.autoDispose<Dio>((ref) {
  final dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 20),
      receiveTimeout: const Duration(seconds: 35),
    ),
  );
  // A new secured connection takes several trips on a mobile network: keep the
  // last one between two readings.
  dio.httpClientAdapter = IOHttpClientAdapter(
    createHttpClient: () =>
        HttpClient()..idleTimeout = const Duration(seconds: 60),
  );
  ref.onDispose(() => dio.close(force: true));
  return dio;
});

final wattisendSessionProvider = Provider.autoDispose<WattisendSession?>((ref) {
  final owner = ref.watch(currentUserProvider)?.id;
  if (owner == null || !FlavorConfig.whatsappEnabled) return null;
  final session = WattisendSession(
    ref.watch(apiClientProvider),
    ref.watch(wattisendDioProvider),
    ref.watch(whatsappUpdatesProvider),
    () => ref.mounted && ref.read(currentUserProvider)?.id == owner,
    name: () => ref.mounted ? ref.read(currentUserProvider)?.fullName : null,
  );
  ref.onDispose(session.dispose);
  return session;
});

final whatsappPermissionsProvider = StreamProvider.autoDispose<Set<String>>((
  ref,
) async* {
  final session = ref.watch(wattisendSessionProvider);
  if (session == null) {
    yield const {};
    return;
  }
  await session.refreshPermissions();
  yield session.permissions;
  yield* session._changes.stream;
});

class WattisendSession {
  WattisendSession(
    this._identity,
    this._dio,
    this._updates,
    this._current, {
    this.name,
    this.socketFactory = io.io,
    this.socketRetry = const Duration(seconds: 30),
  });
  final Duration socketRetry;
  final io.Socket Function(String, ConnectJson) socketFactory;
  static final _origin = FlavorConfig.wattisendOrigin;
  final ApiClientInterface _identity;
  final Dio _dio;
  final WhatsAppUpdates _updates;
  final bool Function() _current;

  /// How the agent is called in 01 Chat; Wattisend only knows their address.
  final String? Function()? name;
  final _changes = StreamController<Set<String>>.broadcast();
  final _cancel = CancelToken();
  Set<String> permissions = const {};
  String? _jwt;
  DateTime? _expires;
  Timer? _renewal;
  Timer? _event;
  io.Socket? _socket;
  Future<void>? _checking;
  bool get _active => !_cancel.isCancelled && _current();
  bool get _expired => _expires?.isAfter(DateTime.now()) != true;
  static const _denied = ApiError<ConnectJson>(
    message: 'Accès indisponible',
    statusCode: 403,
  );

  void dispose() {
    _cancel.cancel();
    _renewal?.cancel();
    _event?.cancel();
    _socket?.dispose();
    _socket = null;
    _jwt = null;
    permissions = const {};
    unawaited(_changes.close());
  }

  bool temporarilyUnavailable = false;

  /// Which step refused, with its HTTP code only: also logged in release.
  static void _trace(String step, int? status) =>
      debugPrint('[whatsapp] $step refused status=$status');

  void _revoke({bool unavailable = false}) {
    if (!_active) return;
    temporarilyUnavailable = unavailable;
    _changes.add(const {});
    dispose();
  }

  Future<void> refreshPermissions({bool renew = false}) =>
      _checking ??= _check(renew).whenComplete(() => _checking = null);

  Future<void> _check(bool renew) async {
    if (!_active) return;
    try {
      if (renew || _expired || _jwt == null) {
        final issued = DateTime.now();
        final result = await _identity.request<ConnectJson>(
          path: 'messaging/whatsapp/identity',
          method: HttpMethod.post,
          dataKey: 'data',
          fromJson: (json) => json,
        );
        if (!_active) return;
        final token = result.data?['token'];
        if (token is! String || token.isEmpty) {
          _trace('identity', switch (result) {
            ApiSuccess(:final statusCode) => statusCode,
            ApiError(:final statusCode) => statusCode,
          });
          return _revoke(unavailable: true);
        }
        _jwt = token;
        _expires = issued.add(const Duration(seconds: 285));
      }
      final me = await _send('me');
      if (!_active) return;
      if (me is ApiError<ConnectJson> && me.statusCode == 401 && !renew) {
        return await _check(true);
      }
      if (me is ApiError<ConnectJson>) _trace('access', me.statusCode);
      if (me is ApiError<ConnectJson> && me.statusCode != 403) {
        return _revoke(unavailable: true);
      }
      final grants = me.data?['permissions'];
      if (grants is! List || !grants.contains('read')) return _revoke();
      permissions = Set.unmodifiable(grants.whereType<String>());
      _changes.add(permissions);
      _introduce(me.data!);
      if (me.data?['socket_io'] == true) {
        _socket ??= _openSocket();
        _renewal?.cancel();
        _renewal = Timer(_expires!.difference(DateTime.now()), _renewSocket);
      } else {
        _renewal?.cancel();
        _socket?.dispose();
        _socket = null;
      }
    } catch (_) {
      _revoke(unavailable: true);
    }
  }

  bool _introduced = false;

  /// Colleagues read this name on the messages of the agent. Wattisend keeps
  /// the one an administrator wrote: only a missing one is given, once.
  void _introduce(ConnectJson me) {
    final name = this.name?.call()?.trim() ?? '';
    // An earlier server does not know names.
    if (_introduced || name.isEmpty || !me.containsKey('name')) return;
    if (me['name'] != null) return;
    _introduced = true;
    unawaited(_send('me', data: {'name': name}));
  }

  /// Back in front. A connection the system froze in the background still looks
  /// open, for as long as the next pings take to fail: open a new one instead.
  Future<void> wake() async {
    if (!_active) return;
    _socket?.dispose();
    _socket = null;
    await refreshPermissions();
  }

  Future<void> _renewSocket() async {
    if (!_active) return;
    _socket?.dispose();
    _socket = null;
    await refreshPermissions(renew: true);
  }

  io.Socket _openSocket() {
    var initial = true;
    final socket = socketFactory(_origin, {
      'path': '/ws/connect/socket.io',
      'transports': ['websocket'],
      'forceNew': true,
      'autoConnect': false,
      'auth': (dynamic done) async {
        if (!initial) await refreshPermissions(renew: true);
        initial = false;
        if (_active && _jwt != null) done({'token': _jwt});
      },
    });
    socket.onConnect((_) {
      if (_active) _updates.changes.add('*');
    });
    socket.on('connect.changed', (_) {
      if (!_active) return;
      // Read at once: Wattisend checks the rights of every reading anyway.
      _updates.changes.add('*');
      // The rights may be what changed: one check for a burst, beside it.
      if (_event?.isActive == true) return;
      _event = Timer(
        const Duration(milliseconds: 150),
        () => unawaited(refreshPermissions()),
      );
    });
    socket.onDisconnect((reason) {
      if (_active && reason == 'io server disconnect') {
        unawaited(_renewSocket());
      }
    });
    socket.onConnectError((_) {
      if (!_active || socket.active) return;
      // The API decides who has access. A refused socket only pauses live
      // updates, then the grants are checked again before it reopens.
      socket.dispose();
      if (identical(_socket, socket)) _socket = null;
      _renewal?.cancel();
      _renewal = Timer(socketRetry, _renewSocket);
    });
    socket.connect();
    return socket;
  }

  Future<ApiResult<ConnectJson>> _send(
    String path, {
    Object? data,
    ConnectJson? query,
    ProgressCallback? onSendProgress,
    String? method,
  }) async {
    try {
      final response = await _dio.request<Object?>(
        '$_origin/api/v1/connect/$path',
        data: data,
        queryParameters: query,
        cancelToken: _cancel,
        onSendProgress: onSendProgress,
        options: _options(
          method ?? (data == null ? 'GET' : 'POST'),
          // The server answers a file once it is checked and stored.
          receiveTimeout: data is FormData ? const Duration(minutes: 3) : null,
        ),
      );
      final body = response.data;
      final status = response.statusCode ?? 500;
      if (status >= 200 &&
          status < 300 &&
          body is ConnectJson &&
          body['success'] != false &&
          body['data'] is ConnectJson) {
        return ApiSuccess(
          data: body['data'] as ConnectJson,
          statusCode: status,
        );
      }
      return ApiError(
        message: _reason(body) ?? 'Réponse invalide',
        statusCode: status,
        rawData: body is ConnectJson ? body : null,
      );
    } on DioException catch (e) {
      final body = e.response?.data;
      return ApiError(
        message: _reason(body) ?? 'Connexion interrompue',
        statusCode: e.response?.statusCode,
        rawData: body is ConnectJson ? body : null,
      );
    }
  }

  Options _options(String method, {Duration? receiveTimeout}) => Options(
    method: method,
    followRedirects: false,
    receiveTimeout: receiveTimeout,
    headers: {'Authorization': 'Bearer $_jwt', 'Accept': 'application/json'},
  );

  static String? _reason(Object? body) {
    final message = body is ConnectJson ? body['message'] : null;
    return message is String && message.isNotEmpty ? message : null;
  }

  /// Operations that need another right than the one of their name.
  static const _rights = {
    'resume': 'release',
    'template': 'send',
    'react': 'send',
    'read': 'send',
    'call_permission': 'send',
    'call_start': 'send',
    'call_end': 'send',
    'call_answer': 'send',
    'call_accept': 'send',
  };

  bool allows(String operation, {bool attachment = false}) =>
      _granted(_rights[operation] ?? operation, attachment: attachment);

  bool _granted(String right, {bool attachment = false}) =>
      _active &&
      permissions.contains('read') &&
      permissions.contains(right) &&
      (!attachment || permissions.contains('attachments'));

  Future<ApiResult<ConnectJson>> request(
    String path, {
    ConnectJson? data,
    String? cursor,
    ConnectJson? query,
  }) {
    final operation = data?['operation'] as String?;
    final parameters = {...?query, 'cursor': ?cursor};
    return _authorized(
      operation == null
          ? (path == 'agents' ? 'assign' : 'read')
          : _rights[operation] ?? operation,
      attachment: data?['attachment'] != null,
      () => _send(
        path,
        data: data,
        query: parameters.isEmpty ? null : parameters,
      ),
    );
  }

  /// Hands a file to Wattisend and returns its `asset_id`, to send afterwards.
  Future<ApiResult<ConnectJson>> upload(
    String thread, {
    required String path,
    required String type,
    required String filename,
    void Function(double progress)? onProgress,
  }) => _authorized('send', attachment: true, () async {
    // A form is read once: each attempt builds its own.
    final form = FormData.fromMap({
      'type': type,
      'filename': filename,
      'file': await MultipartFile.fromFile(path, filename: filename),
    });
    return _send(
      'conversations/$thread/media',
      data: form,
      onSendProgress: (sent, total) {
        if (total > 0) onProgress?.call(sent / total);
      },
    );
  });

  /// Announces the messages of customers on this phone, even closed.
  Future<bool> registerPhone({
    required String deviceId,
    required String platform,
    required String token,
    ({String token, bool sandbox})? callToken,
  }) async => (await _authorized(
    'read',
    () => _send(
      'devices',
      data: {
        'device_id': deviceId,
        'platform': platform,
        'token': token,
        'call_token': ?callToken?.token,
        'call_sandbox': ?callToken?.sandbox,
      },
    ),
  )).isSuccess;

  /// Stops them: the agent signs out.
  Future<void> forgetPhone(String deviceId) =>
      _authorized('read', () => _send('devices/$deviceId', method: 'DELETE'));

  /// The favourite stickers of the agent, from the latest.
  Future<ApiResult<ConnectJson>> stickers() =>
      _authorized('read', () => _send('stickers'));

  /// Adds the sticker of a message to the favourites and returns it.
  Future<ApiResult<ConnectJson>> keepSticker(String thread, String message) =>
      _authorized(
        'send',
        attachment: true,
        () => _send('conversations/$thread/stickers/$message', method: 'POST'),
      );

  /// Makes a favourite sticker from the picture at [path] and returns it.
  Future<ApiResult<ConnectJson>> createSticker(String path) =>
      _authorized('send', attachment: true, () async {
        final form = FormData.fromMap({
          'file': await MultipartFile.fromFile(path, filename: 'sticker'),
        });
        return _send('stickers', data: form);
      });

  Future<ApiResult<ConnectJson>> removeSticker(String id) => _authorized(
    'send',
    attachment: true,
    () => _send('stickers/$id', method: 'DELETE'),
  );

  Future<bool> downloadSticker(String id, String target) =>
      _download('stickers/$id', target);

  /// Writes the file of a message to [target]; false when it is not available.
  Future<bool> download(
    String thread,
    String message,
    String target, {
    void Function(double progress)? onProgress,
  }) => _download(
    'conversations/$thread/media/$message',
    target,
    onProgress: onProgress,
  );

  Future<bool> _download(
    String path,
    String target, {
    void Function(double progress)? onProgress,
  }) async {
    final result = await _authorized('read', () async {
      try {
        final response = await _dio.download(
          '$_origin/api/v1/connect/$path',
          target,
          cancelToken: _cancel,
          options: _options('GET', receiveTimeout: const Duration(minutes: 3)),
          onReceiveProgress: (received, total) {
            if (total > 0) onProgress?.call(received / total);
          },
        );
        return ApiSuccess(
          data: const {},
          statusCode: response.statusCode ?? 200,
        );
      } on DioException catch (e) {
        return ApiError(
          message: 'Connexion interrompue',
          statusCode: e.response?.statusCode,
        );
      }
    });
    return result.isSuccess;
  }

  Future<ApiResult<ConnectJson>> _authorized(
    String right,
    Future<ApiResult<ConnectJson>> Function() send, {
    bool attachment = false,
  }) async {
    for (var attempt = 0; attempt < 2; attempt++) {
      if (!_active) return _denied;
      // A check of the rights under way does not hold what is allowed already.
      if (_expired || (_checking != null && !_granted(right))) {
        await refreshPermissions();
      }
      if (!_granted(right, attachment: attachment)) return _denied;
      final token = _jwt;
      final result = await send();
      if (!_active) return _denied;
      if (result is ApiError<ConnectJson>) {
        if (result.statusCode == 401 && attempt == 0) {
          if (_jwt == token) await refreshPermissions(renew: true);
          continue;
        }
        if (result.statusCode == 401) _revoke();
        if (result.statusCode == 403 || result.statusCode == 404) {
          await refreshPermissions();
        }
      }
      return result;
    }
    return _denied;
  }
}
