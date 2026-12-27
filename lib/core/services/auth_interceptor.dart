import 'dart:async';
import 'dart:convert';
import 'dart:io' show HttpDate;

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../constants/api_constant.dart';
import '../utils/app_logger.dart';
import '../utils/preferences.dart';

/// Outcome of a token refresh attempt.
enum TokenRefreshOutcome {
  /// New tokens were stored (or another request already stored them).
  refreshed,

  /// The session is definitively over (no refresh token, or the backend
  /// rejected it). The logout path has run exactly once for this cycle.
  rejected,

  /// The refresh could not complete (network error, timeout, rate limit, 5xx,
  /// 400, malformed payload). The session is kept; the caller fails this time
  /// and a later request tries again once the cooldown is over.
  transientFailure,
}

/// Attaches the bearer token to requests and refreshes it when needed.
///
/// Backend contract (`POST /auth/refresh-tokens`, body
/// `{refreshToken, role}`): the refresh token ROTATES on every success, and
/// `role` must equal the `role` claim of the refresh token. Definitive
/// rejections are a 401 (`INVALID_TOKEN`, `SESSION_REVOKED`), a 403 (account
/// banned or suspended) and a 5xx whose message says the token or the
/// account is no longer valid (`Invalid refresh token`, `User not found`,
/// `Role mismatch`...). Everything else (network, timeout, 429 rate limit,
/// 400, other 5xx) is transient and never signs the user out. The route is
/// rate limited per IP, and support agents often share one office IP, so
/// refresh calls are kept to the strict minimum.
///
/// Requests are NOT serialized: this is a plain [Interceptor], so every
/// request runs concurrently. Only the token refresh is single-flight:
/// - the first 401 (or the proactive expiry check) starts one refresh;
/// - every other request needing a token awaits that same [Future];
/// - a request that fails with 401 is retried at most once, with the new
///   token, through the same [Dio] instance (so options, timeouts, cancel
///   token, interceptors and logging are preserved);
/// - a rejected refresh runs a single logout and all waiters fail with their
///   original 401;
/// - a transient failure arms a cooldown so a dead network or a 429 does not
///   turn every request into a new refresh call;
/// - auth endpoints (including `/auth/refresh-tokens`) never trigger a
///   refresh, and the refresh call itself uses a separate, interceptor-free
///   [Dio], so no loop is possible.
///
/// Only the main isolate refreshes. Background isolates (FCM, calls) read the
/// stored token and never refresh: two isolates rotating the same refresh
/// token would invalidate each other's session.
class AuthInterceptor extends Interceptor {
  AuthInterceptor({required Dio dio, Dio? refreshDio})
    : _dio = dio,
      _refreshDioOverride = refreshDio {
    _active = this;
  }

  /// Invoked once when the session is definitively over.
  static VoidCallback? onAuthFailure;

  /// Invoked after a successful refresh with the new access token.
  static void Function(String newToken)? onTokenRefreshed;

  /// Marks a request that has already been retried after a 401.
  static const String retriedExtraKey = 'auth_interceptor_retried';

  /// An access token expiring within this margin is refreshed before use.
  static const Duration expiryMargin = Duration(seconds: 60);

  /// Pause after a network error or a 5xx before the next refresh attempt.
  static const Duration transientCooldown = Duration(seconds: 5);

  /// Pause after a 429 when the backend sends no `Retry-After`.
  static const Duration rateLimitCooldown = Duration(seconds: 30);

  /// No proactive refresh within this delay after a successful one: a token
  /// that looks expired right after being issued means the device clock is
  /// off, and refreshing again would only burn the backend rate limit.
  static const Duration proactiveRefreshGuard = Duration(seconds: 60);

  /// Role sent when neither the refresh token nor the stored profile names
  /// one. The app is only open to staff accounts.
  static const String fallbackRole = 'admin';

  /// Backend messages (5xx responses) meaning the refresh token or its
  /// account can never be refreshed again.
  static const Set<String> _definitiveRefreshMessages = {
    'invalid refresh token',
    'refresh token required',
    'user not found',
    'user not found or inactive',
    'role mismatch',
    'invalid role',
  };

  /// In-flight refresh shared by every interceptor instance, so concurrent
  /// 401s (even across [Dio] instances) trigger a single refresh call.
  static Future<TokenRefreshOutcome>? _inFlightRefresh;

  /// No refresh call before this instant (transient failure cooldown).
  static DateTime? _refreshBlockedUntil;

  /// Last successful refresh, local clock.
  static DateTime? _lastRefreshAt;

  /// Server clock minus device clock, from the `Date` response header. Keeps
  /// the expiry check right on devices whose clock is off.
  static Duration _serverClockOffset = Duration.zero;

  /// Interceptor of this isolate, used by [freshAccessToken].
  static AuthInterceptor? _active;

  /// Clock, replaceable in tests.
  @visibleForTesting
  static DateTime Function() clock = DateTime.now;

  /// Clears the shared refresh state between tests.
  @visibleForTesting
  static void resetForTesting() {
    _inFlightRefresh = null;
    _refreshBlockedUntil = null;
    _lastRefreshAt = null;
    _serverClockOffset = Duration.zero;
    _active = null;
    clock = DateTime.now;
  }

  static final AppLogger _logger = AppLogger();
  static const String _feature = 'Auth';

  final Dio _dio;
  final Dio? _refreshDioOverride;
  Dio? _defaultRefreshDio;

  Dio get _refreshDio =>
      _refreshDioOverride ??
      (_defaultRefreshDio ??= Dio(
        BaseOptions(
          baseUrl: ApiConstant.baseUrlWithPrefix,
          // Generous on purpose: a refresh that succeeds on the server but
          // times out here has already rotated the refresh token, and the
          // one we still hold is then refused forever.
          connectTimeout: const Duration(seconds: 15),
          sendTimeout: const Duration(seconds: 15),
          receiveTimeout: const Duration(seconds: 30),
          headers: {
            'Accept': 'application/json',
            'Content-Type': 'application/json',
            if (ApiConstant.xApiKey.isNotEmpty)
              'x-api-key': ApiConstant.xApiKey,
          },
        ),
      ));

  static bool isAuthEndpoint(String path) {
    return path.contains('/auth/login') ||
        path.contains('auth/refresh-tokens') ||
        path.contains('/auth/forgot-password') ||
        path.contains('/auth/reset-password');
  }

  /// Current access token, refreshed first when it is about to expire.
  ///
  /// For consumers outside Dio that forward the token themselves (calls
  /// session exchange). Joins an in-flight refresh. Returns null when there
  /// is no session. Without an interceptor in this isolate it only reads the
  /// stored token: refreshing from two isolates would rotate the refresh
  /// token behind the main isolate's back.
  static Future<String?> freshAccessToken() async {
    final active = _active;
    final token = active == null
        ? await SharedPreferencesHelper.getValue(StorageKeys.token)
        : await active._tokenForRequest();
    return token.isEmpty ? null : token;
  }

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    if (isAuthEndpoint(options.path)) {
      return handler.next(options);
    }

    final token = await _tokenForRequest();
    if (token.isEmpty) {
      return handler.next(options);
    }

    options.headers['Authorization'] = 'Bearer $token';
    handler.next(options);
  }

  @override
  void onResponse(Response response, ResponseInterceptorHandler handler) {
    _trackServerClock(response.headers);
    handler.next(response);
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final errorResponse = err.response;
    if (errorResponse != null) _trackServerClock(errorResponse.headers);

    final options = err.requestOptions;
    final alreadyRetried = options.extra[retriedExtraKey] == true;

    if (errorResponse?.statusCode != 401 ||
        isAuthEndpoint(options.path) ||
        alreadyRetried) {
      return handler.next(err);
    }

    final usedToken = _bearerOf(options);
    if (usedToken == null) {
      // The request was sent without a session: nothing to refresh.
      return handler.next(err);
    }

    _logger.info(
      '401 received, refreshing the session',
      feature: _feature,
      data: {'path': options.path},
    );
    final outcome = await _refreshIfStale(usedToken);
    if (outcome != TokenRefreshOutcome.refreshed) {
      _logger.warning(
        'Session refresh unavailable, request fails',
        feature: _feature,
        data: {'path': options.path, 'outcome': outcome.name},
      );
      return handler.next(err);
    }

    final newToken = await SharedPreferencesHelper.getValue(StorageKeys.token);
    if (newToken.isEmpty) {
      return handler.next(err);
    }

    try {
      // Replayed through the same Dio: options, timeouts and interceptors are
      // kept. The retried flag stops a second 401 from looping.
      final response = await _dio.fetch<dynamic>(
        _retryOptions(options, newToken),
      );
      return handler.resolve(response);
    } on DioException catch (retryError) {
      return handler.next(retryError);
    } catch (_) {
      return handler.next(err);
    }
  }

  /// Stored access token, refreshed first when it is about to expire.
  Future<String> _tokenForRequest() async {
    // A request started while a refresh is running waits for it, so it goes
    // out with the new token instead of burning a guaranteed 401.
    final pending = _inFlightRefresh;
    if (pending != null) await pending;

    final token = await SharedPreferencesHelper.getValue(StorageKeys.token);
    if (token.isEmpty) return token;

    if (!_recentlyRefreshed && await _isTokenExpiringSoon(token)) {
      final outcome = await _refreshIfStale(token);
      if (outcome == TokenRefreshOutcome.refreshed) {
        final newToken = await SharedPreferencesHelper.getValue(
          StorageKeys.token,
        );
        if (newToken.isNotEmpty) return newToken;
      }
      // On failure the request goes out with the old token; the 401 handler
      // decides what happens next.
    }
    return token;
  }

  RequestOptions _retryOptions(RequestOptions options, String newToken) {
    final data = options.data;
    return options.copyWith(
      // A finalized FormData cannot be sent twice.
      data: data is FormData ? data.clone() : data,
      headers: {...options.headers, 'Authorization': 'Bearer $newToken'},
      extra: {...options.extra, retriedExtraKey: true},
    );
  }

  static String? _bearerOf(RequestOptions options) {
    final header = options.headers['Authorization'];
    if (header is! String || !header.startsWith('Bearer ')) return null;
    final token = header.substring('Bearer '.length);
    return token.isEmpty ? null : token;
  }

  static bool get _recentlyRefreshed {
    final last = _lastRefreshAt;
    return last != null && clock().difference(last) < proactiveRefreshGuard;
  }

  static DateTime get _serverNow => clock().add(_serverClockOffset);

  static void _trackServerClock(Headers headers) {
    final value = headers.value('date');
    if (value == null) return;
    try {
      _serverClockOffset = HttpDate.parse(value).difference(clock());
    } catch (_) {
      // Malformed header: keep the previous estimate.
    }
  }

  /// Decoded payload of a JWT, or null when [token] is not one.
  static Map<String, dynamic>? _jwtPayload(String token) {
    final parts = token.split('.');
    if (parts.length != 3) return null;
    try {
      final json = utf8.decode(base64Url.decode(base64Url.normalize(parts[1])));
      final payload = jsonDecode(json);
      return payload is Map<String, dynamic> ? payload : null;
    } catch (_) {
      return null;
    }
  }

  static DateTime? _jwtExpiry(String token) {
    final exp = _jwtPayload(token)?['exp'];
    if (exp is! num) return null;
    return DateTime.fromMillisecondsSinceEpoch(
      (exp * 1000).round(),
      isUtc: true,
    );
  }

  static Future<bool> _isTokenExpiringSoon(String token) async {
    var expiry = _jwtExpiry(token);
    if (expiry == null) {
      final stored = await SharedPreferencesHelper.getValue(
        StorageKeys.tokenExpires,
      );
      if (stored.isEmpty) return false;
      expiry = DateTime.tryParse(stored);
      if (expiry == null) return false;
    }
    return expiry.difference(_serverNow) < expiryMargin;
  }

  /// Refreshes the token unless [staleToken] has already been replaced.
  ///
  /// Joins the in-flight refresh when there is one. When the stored token
  /// differs from [staleToken], another request already refreshed it and the
  /// caller only needs to retry with the stored token.
  Future<TokenRefreshOutcome> _refreshIfStale(String staleToken) async {
    final pending = _inFlightRefresh;
    if (pending != null) return pending;

    final current = await SharedPreferencesHelper.getValue(StorageKeys.token);

    // Re-check after the await: another request may have started a refresh.
    final started = _inFlightRefresh;
    if (started != null) return started;

    if (current.isEmpty) {
      // Logged out in the meantime: the session is over.
      return TokenRefreshOutcome.rejected;
    }
    if (current != staleToken && !await _isTokenExpiringSoon(current)) {
      return TokenRefreshOutcome.refreshed;
    }

    final blockedUntil = _refreshBlockedUntil;
    if (blockedUntil != null && clock().isBefore(blockedUntil)) {
      return TokenRefreshOutcome.transientFailure;
    }

    final future = _performRefresh();
    _inFlightRefresh = future;
    try {
      return await future;
    } finally {
      if (identical(_inFlightRefresh, future)) _inFlightRefresh = null;
    }
  }

  Future<TokenRefreshOutcome> _performRefresh() async {
    final refreshToken = await SharedPreferencesHelper.getValue(
      StorageKeys.refreshToken,
    );
    if (refreshToken.isEmpty) {
      _logger.warning(
        'No refresh token stored, ending session',
        feature: _feature,
      );
      await _handleLogout();
      return TokenRefreshOutcome.rejected;
    }

    try {
      final response = await _refreshDio.post<dynamic>(
        'auth/refresh-tokens',
        data: {
          'refreshToken': refreshToken,
          'role': await _roleFor(refreshToken),
        },
      );
      _trackServerClock(response.headers);

      final body = response.data;
      final data = body is Map ? body['data'] : null;
      final tokens = data is Map ? data['tokens'] : null;
      final access = tokens is Map ? tokens['access'] : null;
      final refresh = tokens is Map ? tokens['refresh'] : null;
      final newAccess = access is Map ? access['token'] : null;
      final newRefresh = refresh is Map ? refresh['token'] : null;
      if (newAccess is! String ||
          newAccess.isEmpty ||
          newRefresh is! String ||
          newRefresh.isEmpty) {
        _logger.error('Token refresh returned no tokens', feature: _feature);
        _blockRefreshFor(transientCooldown);
        return TokenRefreshOutcome.transientFailure;
      }

      // The old refresh token is dead from now on: persist the new one
      // first, so an interruption cannot leave us with only the old one.
      await SharedPreferencesHelper.setValue(
        StorageKeys.refreshToken,
        newRefresh,
      );
      await SharedPreferencesHelper.setValue(StorageKeys.token, newAccess);
      final expires = access is Map ? access['expires'] : null;
      if (expires is String && expires.isNotEmpty) {
        await SharedPreferencesHelper.setValue(
          StorageKeys.tokenExpires,
          expires,
        );
      } else {
        await SharedPreferencesHelper.deleteValue(StorageKeys.tokenExpires);
      }
      _lastRefreshAt = clock();
      _refreshBlockedUntil = null;
      _logger.info('Session refreshed', feature: _feature);

      try {
        onTokenRefreshed?.call(newAccess);
      } catch (e, stackTrace) {
        _logger.error(
          'onTokenRefreshed callback threw',
          feature: _feature,
          error: e,
          stackTrace: stackTrace,
        );
      }
      return TokenRefreshOutcome.refreshed;
    } on DioException catch (e) {
      final response = e.response;
      if (response != null) _trackServerClock(response.headers);
      final status = response?.statusCode;
      final message = _serverMessage(response?.data);

      if (_isDefinitiveRejection(status, message)) {
        return _onRefreshRejected(refreshToken, status, message);
      }

      if (status == 429) {
        _blockRefreshFor(_retryAfter(response!) ?? rateLimitCooldown);
      } else {
        _blockRefreshFor(transientCooldown);
      }
      _logger.warning(
        'Token refresh failed, session kept',
        feature: _feature,
        data: {'status': status, 'message': message, 'type': e.type.name},
      );
      return TokenRefreshOutcome.transientFailure;
    } catch (e, stackTrace) {
      _blockRefreshFor(transientCooldown);
      _logger.error(
        'Token refresh failed, session kept',
        feature: _feature,
        error: e,
        stackTrace: stackTrace,
      );
      return TokenRefreshOutcome.transientFailure;
    }
  }

  /// Most specific server message: `errorMessages[0].message`, then
  /// `message`, then `error`.
  static String? _serverMessage(Object? body) {
    if (body is! Map) return body is String && body.isNotEmpty ? body : null;
    final list = body['errorMessages'];
    if (list is List && list.isNotEmpty && list.first is Map) {
      final first = (list.first as Map)['message'];
      if (first is String && first.isNotEmpty) return first;
    }
    for (final key in const ['message', 'error']) {
      final value = body[key];
      if (value is String && value.isNotEmpty) return value;
    }
    return null;
  }

  static bool _isDefinitiveRejection(int? status, String? message) {
    if (status == 401 || status == 403) return true;
    if (status != null && status >= 500 && message != null) {
      return _definitiveRefreshMessages.contains(message.trim().toLowerCase());
    }
    return false;
  }

  Future<TokenRefreshOutcome> _onRefreshRejected(
    String usedRefreshToken,
    int? status,
    String? message,
  ) async {
    final stored = await SharedPreferencesHelper.getValue(
      StorageKeys.refreshToken,
    );
    if (stored.isEmpty) {
      // Already signed out meanwhile.
      return TokenRefreshOutcome.rejected;
    }
    if (stored != usedRefreshToken) {
      // A new session (sign-in) replaced the token while this refresh was in
      // flight: it is not the one that was refused.
      return TokenRefreshOutcome.refreshed;
    }
    _logger.warning(
      'Refresh token rejected, ending session',
      feature: _feature,
      data: {'status': status, 'message': message},
    );
    await _handleLogout();
    return TokenRefreshOutcome.rejected;
  }

  static void _blockRefreshFor(Duration delay) {
    _refreshBlockedUntil = clock().add(delay);
  }

  static Duration? _retryAfter(Response<dynamic> response) {
    final header = int.tryParse(
      response.headers.value('retry-after')?.trim() ?? '',
    );
    final body = response.data;
    final fromBody = body is Map ? body['retryAfter'] : null;
    final seconds = header ?? (fromBody is num ? fromBody.toInt() : null);
    if (seconds == null || seconds <= 0) return null;
    // Never lock the session out for long on a misbehaving header.
    return Duration(seconds: seconds.clamp(1, 900));
  }

  /// Role the backend expects: it must equal the refresh token's own `role`
  /// claim (otherwise `Role mismatch`). Falls back to the stored profile.
  static Future<String> _roleFor(String refreshToken) async {
    final claim = _jwtPayload(refreshToken)?['role'];
    if (claim is String && claim.isNotEmpty) return claim;

    final profileJson = await SharedPreferencesHelper.getValue(
      StorageKeys.userProfile,
    );
    if (profileJson.isNotEmpty) {
      try {
        final data = jsonDecode(profileJson);
        if (data is Map && data['role'] is String) {
          final role = data['role'] as String;
          if (role.isNotEmpty) return role;
        }
      } catch (_) {
        // Unreadable profile: use the fallback role.
      }
    }
    return fallbackRole;
  }

  Future<void> _handleLogout() async {
    await SharedPreferencesHelper.deleteValue(StorageKeys.token);
    await SharedPreferencesHelper.deleteValue(StorageKeys.tokenExpires);
    await SharedPreferencesHelper.deleteValue(StorageKeys.refreshToken);
    await SharedPreferencesHelper.deleteValue(StorageKeys.userProfile);
    try {
      onAuthFailure?.call();
    } catch (e, stackTrace) {
      _logger.error(
        'onAuthFailure callback threw',
        feature: _feature,
        error: e,
        stackTrace: stackTrace,
      );
    }
  }
}
