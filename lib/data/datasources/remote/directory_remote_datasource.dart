import '../../../core/abstract/api_client_interface.dart';
import '../../../core/constants/api_endpoints_urls.dart';
import '../../../core/utils/api_types.dart';
import '../../../domain/entity/auth/user_role.dart';
import '../../models/directory/store_model.dart';
import '../../models/directory/user_page_model.dart';
import '../abstract/directory/directory_datasource_contract.dart';

/// Implémentation HTTP du répertoire.
class DirectoryRemoteDataSource implements DirectoryDataSourceContract {
  const DirectoryRemoteDataSource(this._client);

  final ApiClientInterface _client;

  @override
  Future<ApiResult<UserPageModel>> fetchUsers({
    required List<UserRole> roles,
    String? query,
    int page = 1,
    int limit = 100,
  }) {
    return _client.request<UserPageModel>(
      path: ApiEndpoints.users,
      method: HttpMethod.get,
      queryParameters: {
        // `role` est répété une fois par valeur : l'API accepte le paramètre
        // sous forme de tableau, ce qui évite un appel par rôle puis une fusion
        // côté application — et une pagination qui n'aurait plus de sens.
        if (roles.isNotEmpty) 'role': roles.map((r) => r.wireName).toList(),
        if (query != null && query.trim().isNotEmpty) 'query': query.trim(),
        'page': page,
        'limit': limit,
      },
      dataKey: 'data',
      fromJson: (json) => UserPageModel.fromJson(json),
    );
  }

  @override
  Future<ApiResult<StorePageModel>> fetchStores({
    int page = 1,
    int limit = 100,
  }) async {
    final result = await _client.request<List<StoreModel>>(
      path: ApiEndpoints.stores,
      method: HttpMethod.get,
      queryParameters: {'page': page, 'limit': limit},
      dataKey: 'data',
      metadataConfigs: const [MetadataConfig('meta')],
      fromJson: (json) => (json['data'] as List? ?? const [])
          .whereType<Map>()
          .map((e) => StoreModel.fromJson(e.cast<String, dynamic>()))
          .toList(),
    );
    return switch (result) {
      ApiError(
        :final message,
        :final statusCode,
        :final error,
        :final rawData,
      ) =>
        ApiError(
          message: message,
          statusCode: statusCode,
          error: error,
          rawData: rawData,
        ),
      ApiSuccess(:final data, :final statusCode, :final metadata) => ApiSuccess(
        data: StorePageModel(
          stores: data,
          pages: switch (metadata['meta']) {
            final Map meta => (meta['totalPages'] as num?)?.toInt(),
            _ => null,
          },
        ),
        statusCode: statusCode,
      ),
    };
  }
}
