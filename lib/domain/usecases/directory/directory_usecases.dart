import 'package:fpdart/fpdart.dart';

import '../../../core/abstract/failure.dart';
import '../../../core/abstract/usecase.dart';
import '../../entity/auth/user_entity.dart';
import '../../entity/auth/user_role.dart';
import '../../entity/directory/directory_store_entity.dart';
import '../../repository/directory/directory_repository.dart';

/// Charge le répertoire des clients et partenaires.
class FetchContactsUseCase
    implements UseCase<DirectoryPage, FetchContactsParams> {
  const FetchContactsUseCase(this._repository);

  final DirectoryRepository _repository;

  @override
  Future<Either<Failure, DirectoryPage>> call(FetchContactsParams params) =>
      _repository.fetchContacts(params);
}

/// Every account holding one of [roles], all pages included.
class FetchAllUsersParams {
  const FetchAllUsersParams({required this.roles, this.maxPages = 30});

  final List<UserRole> roles;

  /// Safety cap (100 accounts per page): a runaway `pages` value must not
  /// keep the app paging forever.
  final int maxPages;
}

/// Pages through `GET /users` for one or more roles.
///
/// A failure on the first page fails the call, so the caller can show the
/// source as unavailable. A failure on a later page keeps what was loaded:
/// a partial directory is more useful than none, and the next refresh
/// completes it.
class FetchAllUsersUseCase
    implements UseCase<List<UserEntity>, FetchAllUsersParams> {
  const FetchAllUsersUseCase(this._repository);

  final DirectoryRepository _repository;

  @override
  Future<Either<Failure, List<UserEntity>>> call(
    FetchAllUsersParams params,
  ) async {
    final byId = <String, UserEntity>{};
    for (var page = 1; page <= params.maxPages; page++) {
      final result = await _repository.fetchContacts(
        FetchContactsParams(roles: params.roles, page: page),
      );
      if (result case Left(value: final failure)) {
        return page == 1 ? Left(failure) : Right(byId.values.toList());
      }
      final data = result.getRight().toNullable()!;
      final before = byId.length;
      for (final user in data.contacts) {
        if (user.id.isNotEmpty) byId[user.id] = user;
      }
      final last = data.pages > 0
          ? page >= data.pages
          : data.contacts.length < FetchContactsParams.maxPageSize;
      if (last || byId.length == before) break;
    }
    return Right(byId.values.toList());
  }
}

class FetchAllStoresParams {
  const FetchAllStoresParams({this.maxPages = 30});

  final int maxPages;
}

/// Pages through `GET /stores`; same failure policy as
/// [FetchAllUsersUseCase].
class FetchAllStoresUseCase
    implements UseCase<List<DirectoryStoreEntity>, FetchAllStoresParams> {
  const FetchAllStoresUseCase(this._repository);

  final DirectoryRepository _repository;

  @override
  Future<Either<Failure, List<DirectoryStoreEntity>>> call(
    FetchAllStoresParams params,
  ) async {
    final byId = <String, DirectoryStoreEntity>{};
    for (var page = 1; page <= params.maxPages; page++) {
      final result = await _repository.fetchStores(
        FetchStoresParams(page: page),
      );
      if (result case Left(value: final failure)) {
        return page == 1 ? Left(failure) : Right(byId.values.toList());
      }
      final data = result.getRight().toNullable()!;
      final before = byId.length;
      for (final store in data.stores) {
        byId[store.id] = store;
      }
      final pages = data.pages;
      final last = pages != null
          ? page >= pages
          : data.stores.length < FetchStoresParams.maxPageSize;
      if (last || byId.length == before) break;
    }
    return Right(byId.values.toList());
  }
}
