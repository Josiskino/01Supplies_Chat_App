import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../abstract/api_client_interface.dart';
import '../constants/api_constant.dart';
import '../utils/api_error_messages.dart';
import '../utils/api_response_handler.dart';
import '../utils/api_types.dart';
import '../utils/app_logger.dart';
import '../utils/log_redaction.dart';
import 'auth_interceptor.dart';

class DioClient implements ApiClientInterface {
  final Dio _dio;

  /// [refreshDio] replaces the client used for `/auth/refresh-tokens`
  /// (tests only).
  DioClient({required Dio dio, Dio? refreshDio}) : _dio = dio {
    _dio.interceptors.add(AuthInterceptor(dio: _dio, refreshDio: refreshDio));
  }

  @override
  void setAuthToken(String token) {
    // The token is handled by [AuthInterceptor], which reads it from local
    // storage on every request. Kept to satisfy the interface.
  }

  Options _defaultOptions([
    String? contentType,
    Map<String, String>? customHeaders,
  ]) {
    final headers = <String, String>{
      'Content-Type': contentType ?? 'application/json',
      'Accept': 'application/json',
    };

    final apiKey = ApiConstant.xApiKey;
    if (apiKey.isNotEmpty) {
      headers['x-api-key'] = apiKey;
    }

    if (customHeaders != null) {
      headers.addAll(customHeaders);
    }

    return Options(headers: headers);
  }

  /// Assemble base et chemin sans double slash, et laisse passer une URL déjà
  /// absolue.
  String _combineUrl(String base, String path) {
    if (path.startsWith('http://') || path.startsWith('https://')) {
      return path;
    }
    final normalizedBase = base.endsWith('/') ? base : '$base/';
    final normalizedPath = path.startsWith('/') ? path.substring(1) : path;
    return normalizedBase + normalizedPath;
  }

  @override
  Future<ApiResult<T>> request<T>({
    String? baseUrl,
    required String path,
    required HttpMethod method,
    required JsonParser<T> fromJson,
    Object? data,
    Map<String, dynamic>? queryParameters,
    Map<String, String>? headers,
    String? dataKey,
    List<MetadataConfig> metadataConfigs = const [],
    JsonParser<dynamic>? itemFromJson,
    List<String>? listPath,
  }) async {
    final effectiveBaseUrl = baseUrl ?? _dio.options.baseUrl;
    final fullUrl = effectiveBaseUrl.isNotEmpty
        ? _combineUrl(effectiveBaseUrl, path)
        : path;

    final logger = AppLogger();
    final requestOptions = _defaultOptions(null, headers);

    logger.api(
      method.value,
      path,
      'Request started',
      data: {
        'url': fullUrl,
        'queryParameters': queryParameters,
        'body': path.startsWith('messaging/whatsapp/')
            ? '[redacted]'
            : LogRedaction.redact(data),
      },
    );

    try {
      final stopwatch = Stopwatch()..start();

      final response = await _dio.request(
        fullUrl,
        data: data,
        queryParameters: queryParameters,
        options: requestOptions..method = method.value,
      );
      stopwatch.stop();

      logger.api(
        method.value,
        path,
        'Request completed successfully',
        statusCode: response.statusCode,
        data: {'duration': '${stopwatch.elapsedMilliseconds}ms'},
      );

      final result = ApiResponseHandler.handleResponse(
        response,
        fromJson,
        dataKey: dataKey,
        metadataConfigs: metadataConfigs,
        itemFromJson: itemFromJson,
        listPath: listPath,
      );

      if (result case ApiError(
        message: final message,
        statusCode: final statusCode,
        error: final error,
      )) {
        logger.error(
          'API Response: Error',
          feature: 'API',
          data: {'path': path, 'message': message, 'statusCode': statusCode},
          error: error,
        );
      }

      return result;
    } on DioException catch (e) {
      String errorMessage = e.message ?? 'Request failed';
      Map<String, dynamic>? errorData;

      if (e.response?.data != null) {
        errorData = e.response?.data is Map<String, dynamic>
            ? e.response?.data as Map<String, dynamic>
            : null;

        if (errorData != null) {
          // `errorMessages[0].message` porte le message de validation le plus
          // précis : certains contrôles métier remontent en 500 alors qu'il
          // s'agit en réalité d'une erreur de saisie.
          final errList = errorData['errorMessages'];
          final firstErrMsg =
              (errList is List && errList.isNotEmpty && errList.first is Map)
              ? (errList.first as Map)['message']?.toString()
              : null;
          errorMessage =
              (firstErrMsg != null && firstErrMsg.isNotEmpty
                  ? firstErrMsg
                  : null) ??
              errorData['error'] as String? ??
              errorData['message'] as String? ??
              errorData['errors']?.toString() ??
              errorMessage;
        } else if (e.response?.data is String) {
          errorMessage = e.response?.data as String;
        }
      }

      // Le message serveur brut reste dans les journaux.
      logger.error(
        'API Request failed',
        feature: 'API',
        data: {
          'method': method.value,
          'path': path,
          'url': fullUrl,
          'statusCode': e.response?.statusCode,
          'serverMessage': errorMessage,
          'serverResponse': errorData,
          'requestBody': LogRedaction.redact(data),
        },
        error: e,
      );

      // Ce qui remonte à l'UI est un message métier.
      return ApiError(
        message: ApiErrorMessages.resolve(
          statusCode: e.response?.statusCode,
          serverMessage: errorMessage,
          requestPath: e.requestOptions.path,
        ),
        statusCode: e.response?.statusCode,
        error: e,
        rawData: errorData,
      );
    } catch (e, stackTrace) {
      logger.fatal(
        'Unexpected error in API request',
        feature: 'API',
        data: {'method': method.value, 'path': path, 'url': fullUrl},
        error: e,
        stackTrace: stackTrace,
      );

      return ApiError(message: 'Unexpected error: $e', error: e);
    }
  }

  @override
  Future<ApiResult<T>> uploadSingleFile<T>({
    String? baseUrl,
    required String path,
    required String filePath,
    required JsonParser<T> fromJson,
    String fileKey = 'file',
    Map<String, dynamic>? additionalData,
    Map<String, String>? headers,
    HttpMethod method = HttpMethod.post,
    void Function(int sent, int total)? onSendProgress,
  }) async {
    final file = await _createSingleFileMultipart(filePath);

    final formData = FormData();
    formData.files.add(MapEntry(fileKey, file));

    additionalData?.forEach((key, value) {
      if (value != null) {
        formData.fields.add(MapEntry(key, value.toString()));
      }
    });

    return _handleFormDataUpload(
      path: baseUrl != null ? _combineUrl(baseUrl, path) : path,
      formData: formData,
      fromJson: fromJson,
      headers: headers,
      method: method,
      onSendProgress: onSendProgress,
    );
  }

  @override
  Future<ApiResult<T>> uploadFilesWithDifferentKeys<T>({
    String? baseUrl,
    required String path,
    required Map<String, String> filePathsWithKeys,
    required JsonParser<T> fromJson,
    Map<String, dynamic>? additionalData,
    Map<String, String>? headers,
    HttpMethod method = HttpMethod.post,
  }) async {
    final formData = FormData();

    for (final entry in filePathsWithKeys.entries) {
      final file = await _createSingleFileMultipart(entry.value);
      formData.files.add(MapEntry(entry.key, file));
    }

    additionalData?.forEach((key, value) {
      if (value == null) return;
      // Listes et maps sont sérialisées en JSON : un `toString()` produirait la
      // représentation Dart, que le backend ne sait pas lire.
      if (value is List || value is Map) {
        formData.fields.add(MapEntry(key, jsonEncode(value)));
      } else {
        formData.fields.add(MapEntry(key, value.toString()));
      }
    });

    return _handleFormDataUpload(
      path: baseUrl != null ? _combineUrl(baseUrl, path) : path,
      formData: formData,
      fromJson: fromJson,
      headers: headers,
      method: method,
    );
  }

  Future<ApiResult<T>> _handleFormDataUpload<T>({
    required String path,
    required FormData formData,
    required JsonParser<T> fromJson,
    Map<String, String>? headers,
    HttpMethod method = HttpMethod.post,
    void Function(int sent, int total)? onSendProgress,
  }) async {
    final logger = AppLogger();

    logger.debug(
      'Uploading form data',
      feature: 'API',
      data: {
        'path': path,
        'method': method.value,
        'fieldsCount': formData.fields.length,
        'filesCount': formData.files.length,
      },
    );

    try {
      final options = _defaultOptions('multipart/form-data', headers);

      final response = await switch (method) {
        HttpMethod.post => _dio.post(
          path,
          data: formData,
          options: options,
          onSendProgress: onSendProgress,
        ),
        HttpMethod.put => _dio.put(
          path,
          data: formData,
          options: options,
          onSendProgress: onSendProgress,
        ),
        HttpMethod.patch => _dio.patch(
          path,
          data: formData,
          options: options,
          onSendProgress: onSendProgress,
        ),
        _ => throw ArgumentError(
          'Method ${method.name} is not allowed for form data upload',
        ),
      };

      return ApiResponseHandler.handleResponse(response, fromJson);
    } on DioException catch (e) {
      logger.error(
        'Upload failed',
        feature: 'API',
        data: {'path': path, 'statusCode': e.response?.statusCode},
        error: e,
      );
      return ApiError<T>(
        message: ApiErrorMessages.resolve(
          statusCode: e.response?.statusCode,
          serverMessage: e.message,
          requestPath: path,
        ),
        statusCode: e.response?.statusCode,
        error: e,
        rawData: e.response?.data is Map<String, dynamic>
            ? e.response?.data as Map<String, dynamic>
            : null,
      );
    }
  }

  Future<MultipartFile> _createSingleFileMultipart(String filePath) {
    // Le séparateur Windows doit être pris en compte, sans quoi le nom de
    // fichier envoyé contient tout le chemin.
    final fileName = filePath.split(RegExp(r'[/\\]')).last;
    return MultipartFile.fromFile(filePath, filename: fileName);
  }
}

/// Global hook invoked once when the session is definitively over.
///
/// Wired at startup by the auth notifier, so the app leaves the authenticated
/// screens when the refresh token is refused. Never invoked for a transient
/// refresh failure (network, rate limit, 5xx).
set onAuthInterceptorFailure(VoidCallback? cb) {
  AuthInterceptor.onAuthFailure = cb;
}

/// Hook invoked after a successful refresh, with the new access token.
set onAuthTokenRefreshed(void Function(String newToken)? cb) {
  AuthInterceptor.onTokenRefreshed = cb;
}
