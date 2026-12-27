import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:supplies_chat_app/core/abstract/failure.dart';
import 'package:supplies_chat_app/core/providers/auth/auth_provider.dart';
import 'package:supplies_chat_app/core/providers/directory/contact_directory_cache.dart';
import 'package:supplies_chat_app/core/providers/directory/directory_provider.dart';
import 'package:supplies_chat_app/core/providers/messaging/support_provider.dart';
import 'package:supplies_chat_app/domain/entity/auth/user_entity.dart';
import 'package:supplies_chat_app/domain/entity/auth/user_role.dart';
import 'package:supplies_chat_app/domain/entity/directory/directory_contact_entity.dart';
import 'package:supplies_chat_app/domain/entity/directory/directory_store_entity.dart';
import 'package:supplies_chat_app/domain/entity/messaging/conversation_list_entry.dart';
import 'package:supplies_chat_app/domain/repository/directory/directory_repository.dart';
import 'package:supplies_chat_app/domain/usecases/directory/directory_usecases.dart';

/// In-memory directory API: `pages[role]` is the list of pages for a role.
class FakeDirectoryRepository implements DirectoryRepository {
  FakeDirectoryRepository({
    this.users = const {},
    this.stores = const [],
    this.failRoles = const {},
    this.failStores = false,
    this.failAfterPage,
  });

  final Map<UserRole, List<List<UserEntity>>> users;
  final List<List<DirectoryStoreEntity>> stores;
  final Set<UserRole> failRoles;
  final bool failStores;

  /// Pages after this one fail (partial loading).
  final int? failAfterPage;

  final calls = <String>[];

  @override
  Future<Either<Failure, DirectoryPage>> fetchContacts(
    FetchContactsParams p,
  ) async {
    final role = p.roles.single;
    calls.add('users:${role.wireName}:${p.page}');
    if (failRoles.contains(role)) return Left(ForbiddenFailure('denied'));
    if (failAfterPage != null && p.page > failAfterPage!) {
      return Left(NetworkFailure('offline'));
    }
    final pages = users[role] ?? const [];
    final page = p.page <= pages.length ? pages[p.page - 1] : <UserEntity>[];
    return Right(DirectoryPage(contacts: page, total: 0, pages: pages.length));
  }

  @override
  Future<Either<Failure, StorePage>> fetchStores(FetchStoresParams p) async {
    calls.add('stores:${p.page}');
    if (failStores) return Left(NotFoundFailure('missing'));
    final page = p.page <= stores.length
        ? stores[p.page - 1]
        : const <DirectoryStoreEntity>[];
    return Right(StorePage(stores: List.of(page), pages: stores.length));
  }
}

UserEntity user(
  String id,
  String name, {
  UserRole role = UserRole.delivery,
  List<String> phones = const [],
}) => UserEntity(
  id: id,
  email: '',
  firstName: name,
  lastName: '',
  role: role,
  phones: phones,
);

class _Queue extends SupportQueue {
  _Queue(this.entries);
  final List<ConversationListEntry> entries;
  @override
  Future<List<ConversationListEntry>> build() async => entries;
}

class _FailingQueue extends SupportQueue {
  @override
  Future<List<ConversationListEntry>> build() async =>
      throw Exception('queue down');
}

ProviderContainer _container(
  FakeDirectoryRepository repo, {
  SupportQueue Function()? queue,
  ContactDirectoryCache? cache,
}) {
  final container = ProviderContainer(
    overrides: [
      directoryRepositoryProvider.overrideWithValue(repo),
      contactDirectoryCacheProvider.overrideWithValue(
        cache ?? InMemoryContactDirectoryCache(),
      ),
      supportQueueProvider.overrideWith(queue ?? () => _Queue(const [])),
    ],
  );
  container
      .read(currentUserProvider.notifier)
      .set(user('me', 'Agent', role: UserRole.support));
  return container;
}

Future<void> _settle(ProviderContainer container) async {
  container.listen(contactDirectoryProvider, (_, _) {});
  for (var i = 0; i < 20; i++) {
    await Future<void>.delayed(Duration.zero);
  }
  await container.read(directorySourcesProvider.notifier).refresh();
}

void main() {
  group('use cases', () {
    test('page through every user page', () async {
      final repo = FakeDirectoryRepository(
        users: {
          UserRole.delivery: [
            [user('a', 'A')],
            [user('b', 'B')],
            [user('c', 'C')],
          ],
        },
      );
      final result = await FetchAllUsersUseCase(
        repo,
      ).call(const FetchAllUsersParams(roles: [UserRole.delivery]));
      expect(result.getRight().toNullable()!.map((u) => u.id), ['a', 'b', 'c']);
      expect(repo.calls, [
        'users:delivery:1',
        'users:delivery:2',
        'users:delivery:3',
      ]);
    });

    test('a failing later page keeps the loaded pages', () async {
      final repo = FakeDirectoryRepository(
        users: {
          UserRole.delivery: [
            [user('a', 'A')],
            [user('b', 'B')],
          ],
        },
        failAfterPage: 1,
      );
      final result = await FetchAllUsersUseCase(
        repo,
      ).call(const FetchAllUsersParams(roles: [UserRole.delivery]));
      expect(result.getRight().toNullable()!.map((u) => u.id), ['a']);
    });

    test('a failing first page is a failure', () async {
      final repo = FakeDirectoryRepository(failRoles: {UserRole.delivery});
      final result = await FetchAllUsersUseCase(
        repo,
      ).call(const FetchAllUsersParams(roles: [UserRole.delivery]));
      expect(result.getLeft().toNullable(), isA<ForbiddenFailure>());
    });

    test('page through stores', () async {
      final repo = FakeDirectoryRepository(
        stores: [
          [const DirectoryStoreEntity(id: 's1', name: 'One')],
          [const DirectoryStoreEntity(id: 's2', name: 'Two')],
        ],
      );
      final result = await FetchAllStoresUseCase(
        repo,
      ).call(const FetchAllStoresParams());
      expect(result.getRight().toNullable()!.map((s) => s.id), ['s1', 's2']);
    });
  });

  group('contactDirectoryProvider', () {
    test('merges drivers, vendors, stores and inbox clients', () async {
      final repo = FakeDirectoryRepository(
        users: {
          UserRole.delivery: [
            [
              user('d1', 'Driver One', phones: ['+22890000001']),
            ],
          ],
          UserRole.vendor: [
            [user('v1', 'Vendor One', role: UserRole.vendor)],
          ],
        },
        stores: [
          [
            const DirectoryStoreEntity(
              id: 's1',
              name: 'Vendor Shop',
              ownerId: 'v1',
            ),
          ],
        ],
      );
      final container = _container(
        repo,
        queue: () => _Queue([
          ConversationListEntry(
            conversationId: 'c1',
            title: 'Client One',
            preview: '',
            date: DateTime(2026, 12, 4),
            peerId: 'cl1',
            peerRole: UserRole.client,
            isSupport: true,
          ),
          // The driver also wrote: same person, one row, two sources.
          ConversationListEntry(
            conversationId: 'c2',
            title: 'Driver One',
            preview: '',
            date: DateTime(2026, 12, 3),
            peerId: 'd1',
            peerRole: UserRole.delivery,
          ),
        ]),
      );
      addTearDown(container.dispose);
      await _settle(container);

      final view = container.read(contactDirectoryProvider);
      expect(view.isLoading, isFalse);
      expect(view.unavailable, isEmpty);
      expect(view.contacts.map((c) => c.name), [
        'Client One',
        'Driver One',
        'Vendor One',
      ]);
      final vendor = view.contacts.last;
      expect(vendor.storeNames, ['Vendor Shop']);
      expect(view.contacts[1].conversationId, 'c2');
      expect(view.contacts[1].phones, ['+22890000001']);
    });

    test('a refused source is reported, the others still load', () async {
      final repo = FakeDirectoryRepository(
        users: {
          UserRole.vendor: [
            [user('v1', 'Vendor', role: UserRole.vendor)],
          ],
        },
        failRoles: {UserRole.delivery},
        failStores: true,
      );
      final container = _container(repo, queue: _FailingQueue.new);
      addTearDown(container.dispose);
      await _settle(container);

      final view = container.read(contactDirectoryProvider);
      expect(view.unavailable, {ContactKind.driver, ContactKind.client});
      expect(view.contacts.map((c) => c.name), ['Vendor']);
    });

    test('cached contacts are shown, then saved after refresh', () async {
      final cache = InMemoryContactDirectoryCache();
      await cache.save('me', {
        DirectorySource.drivers: [
          const DirectoryContactEntity(
            key: 'old',
            userId: 'old',
            name: 'Cached Driver',
            kinds: {ContactKind.driver},
          ),
        ],
      });
      final repo = FakeDirectoryRepository(failRoles: {UserRole.delivery});
      final container = _container(repo, cache: cache);
      addTearDown(container.dispose);
      await _settle(container);

      // The API failed: the cached copy stays and the source is not
      // reported as unavailable.
      final view = container.read(contactDirectoryProvider);
      expect(view.contacts.map((c) => c.name), ['Cached Driver']);
      expect(view.unavailable, isEmpty);

      final saved = await cache.load('me');
      expect(saved[DirectorySource.drivers]!.single.name, 'Cached Driver');
      expect(saved[DirectorySource.vendors], isEmpty);
    });
  });
}
