import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supplies_chat_app/core/abstract/failure.dart';
import 'package:supplies_chat_app/core/providers/auth/auth_provider.dart';
import 'package:supplies_chat_app/core/providers/directory/contact_directory_cache.dart';
import 'package:supplies_chat_app/core/providers/directory/directory_provider.dart';
import 'package:supplies_chat_app/core/providers/directory/shareable_contacts_provider.dart';
import 'package:supplies_chat_app/core/providers/request/api_provider.dart';
import 'package:supplies_chat_app/core/services/wattisend_session.dart';
import 'package:supplies_chat_app/core/utils/api_types.dart';
import 'package:supplies_chat_app/core/whatsapp/whatsapp_repository.dart';
import 'package:supplies_chat_app/core/whatsapp/whatsapp_store.dart';
import 'package:supplies_chat_app/domain/entity/auth/user_entity.dart';
import 'package:supplies_chat_app/domain/entity/auth/user_role.dart';
import 'package:supplies_chat_app/domain/entity/directory/directory_contact_entity.dart';
import 'package:supplies_chat_app/domain/entity/directory/directory_store_entity.dart';
import 'package:supplies_chat_app/domain/repository/directory/directory_repository.dart';
import 'package:supplies_chat_app/flavors.dart';

import '../../whatsapp/inbox_test.dart' show FakeClient, noPoll, noQueue;

UserEntity _user(
  String id,
  String name,
  List<UserRole> roles, {
  List<String> phones = const [],
}) => UserEntity(
  id: id,
  email: '',
  firstName: name,
  lastName: '',
  role: roles.first,
  roles: roles,
  phones: phones,
);

final _accounts = [
  _user('c1', 'Élodie', [UserRole.client], phones: ['90000001']),
  _user('c2', 'Sans numéro', [UserRole.client]),
  _user(
    'd1',
    'Kodjo',
    [UserRole.client, UserRole.delivery],
    phones: ['90000002'],
  ),
  _user('v1', 'Afi', [UserRole.client, UserRole.vendor], phones: ['90000003']),
  _user(
    's1',
    'Collègue',
    [UserRole.client, UserRole.support],
    phones: ['90000004'],
  ),
  _user('s2', 'Direction', [UserRole.superAdmin], phones: ['90000005']),
];

/// Answers like `GET /users`: everyone holding one of the roles.
class _Directory implements DirectoryRepository {
  bool refuseClients = false;
  bool refuseTeam = false;

  @override
  Future<Either<Failure, DirectoryPage>> fetchContacts(
    FetchContactsParams p,
  ) async {
    if (refuseClients && p.roles.contains(UserRole.client) ||
        refuseTeam && p.roles.contains(UserRole.support)) {
      return Left(ForbiddenFailure('denied'));
    }
    return Right(
      DirectoryPage(
        contacts: [
          for (final user in _accounts)
            if (user.roles.any(p.roles.contains)) user,
        ],
        total: 0,
        pages: 1,
      ),
    );
  }

  @override
  Future<Either<Failure, StorePage>> fetchStores(FetchStoresParams p) async =>
      const Right(
        StorePage(
          stores: [
            DirectoryStoreEntity(
              id: 'shop',
              name: 'Boutique de la direction',
              contactPhones: ['+22890000005'],
            ),
          ],
          pages: 1,
        ),
      );
}

/// Two pages of customers. The inbox only reads the first one.
class _Customers extends FakeClient {
  @override
  Future<ApiResult<Map<String, dynamic>>> respond(
    String path,
    String method,
    dynamic data,
  ) async {
    if (!path.endsWith('/conversations')) {
      return super.respond(path, method, data);
    }
    final older = requests.last.uri.queryParameters['cursor'] != null;
    Map<String, dynamic> row(String id, String? name, String? phone) => {
      'id': id,
      'name': name,
      'phone': phone,
      'last_at': older ? '2026-12-01T10:00:00Z' : '2026-12-20T10:00:00Z',
    };
    return ApiSuccess(
      statusCode: 200,
      data: {
        'items': older
            ? [row('old', 'Zita', '22890000008'), row('hidden', 'Pseudo', null)]
            : [
                row('new', '22890000007', '22890000007'),
                row('known', 'elo 🌸', '22890000001'),
                row('team', 'Moi', '22890000004'),
              ],
        'next_cursor': older ? null : 'next',
      },
    );
  }
}

Future<(ProviderContainer, ContactDirectoryView)> _read(
  _Directory directory, {
  bool wattisend = true,
}) async {
  final client = _Customers()..permissions = wattisend ? ['read'] : [];
  final container = ProviderContainer(
    retry: (_, _) => null,
    overrides: [
      directoryRepositoryProvider.overrideWithValue(directory),
      contactDirectoryCacheProvider.overrideWithValue(
        InMemoryContactDirectoryCache(),
      ),
      apiClientProvider.overrideWithValue(client),
      wattisendDioProvider.overrideWithValue(client.direct),
      whatsAppStoreProvider.overrideWithValue(
        WhatsAppStore(root: () => Future.error('no storage')),
      ),
      noQueue,
      noPoll,
    ],
  );
  addTearDown(container.dispose);
  container
      .read(currentUserProvider.notifier)
      .set(_user('me', 'Agent', [UserRole.support]));
  container.listen(shareableContactsProvider, (_, _) {});
  for (var i = 0; i < 100; i++) {
    await Future<void>.delayed(const Duration(milliseconds: 5));
    if (i > 10 && !container.read(shareableContactsProvider).isLoading) break;
  }
  return (container, container.read(shareableContactsProvider));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  FlavorConfig.flavor = Flavor.development;
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('clients, drivers, vendors and Wattisend, from A to Z, without the '
      'team', () async {
    final (container, view) = await _read(_Directory());
    expect(view.isLoading, isFalse);
    expect(view.unavailable, isEmpty);
    expect(
      [
        for (final c in view.contacts)
          '${c.name}: ${c.kinds.map((k) => k.name).join(' ')}',
      ],
      [
        // A number nobody named comes first.
        ': wattisend',
        'Afi: vendor',
        // The account names the person; WhatsApp only adds its tag.
        'Élodie: client wattisend',
        'Kodjo: driver',
        'Zita: wattisend',
      ],
    );
    // The inbox did not grow for it.
    expect(
      container.read(whatsAppRepositoryProvider)!.conversations,
      hasLength(3),
    );
  });

  test('without Wattisend, the accounts are still listed', () async {
    final (_, view) = await _read(_Directory(), wattisend: false);
    expect(view.contacts.map((c) => c.name), ['Afi', 'Élodie', 'Kodjo']);
  });

  test('a refused source is announced and the others stay', () async {
    final (_, view) = await _read(_Directory()..refuseClients = true);
    expect(view.unavailable, {ContactKind.client});
    expect(
      view.contacts.map((c) => c.name),
      containsAll(['Afi', 'Kodjo', 'Zita']),
    );
    expect(view.contacts.map((c) => c.name), isNot(contains('Moi')));
  });

  test('colleagues are recognised even when the team cannot be read', () async {
    final (_, view) = await _read(_Directory()..refuseTeam = true);
    final names = view.contacts.map((c) => c.name);
    expect(names, isNot(contains('Collègue')));
    expect(names, isNot(contains('Moi')));
  });
}
