import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/entity/auth/user_entity.dart';
import '../../../domain/entity/auth/user_role.dart';
import '../../../domain/entity/directory/contact_directory.dart';
import '../../../domain/entity/directory/directory_contact_entity.dart';
import '../../../domain/usecases/directory/directory_usecases.dart';
import '../../utils/app_logger.dart';
import '../../whatsapp/whatsapp_changes.dart';
import '../../whatsapp/whatsapp_repository.dart';
import '../../whatsapp/whatsapp_store.dart';
import '../auth/auth_provider.dart';
import 'directory_provider.dart';

/// What the contacts to send need besides the Contacts tab: every client
/// account with its number, and who is on the team, to leave them out.
class DirectoryAccounts {
  const DirectoryAccounts({
    this.clients = const [],
    this.team = const [],
    this.clientsUnavailable = false,
  });

  final List<DirectoryContactEntity> clients;
  final List<UserEntity> team;
  final bool clientsUnavailable;
}

/// Read when the contact list first opens and kept for the session, in memory
/// only: the numbers of every client have no reason to stay on the phone.
final directoryAccountsProvider =
    AsyncNotifierProvider<DirectoryAccountsNotifier, DirectoryAccounts>(
      DirectoryAccountsNotifier.new,
    );

class DirectoryAccountsNotifier extends AsyncNotifier<DirectoryAccounts> {
  static const _staleAfter = Duration(minutes: 10);

  /// 100 accounts per page.
  static const _maxPages = 100;

  DateTime? _readAt;

  @override
  Future<DirectoryAccounts> build() async {
    final me = ref.watch(currentUserProvider.select((user) => user?.id));
    if (me == null) return const DirectoryAccounts();
    final fetch = ref.watch(fetchAllUsersUseCaseProvider);
    final (clients, team) = await (
      fetch(
        const FetchAllUsersParams(
          roles: [UserRole.client],
          maxPages: _maxPages,
        ),
      ),
      fetch(
        const FetchAllUsersParams(
          roles: [UserRole.admin, UserRole.support, UserRole.superAdmin],
        ),
      ),
    ).wait;
    for (final result in [clients, team]) {
      result.match(
        (failure) => AppLogger().warning(
          'Accounts unavailable for the contact list',
          feature: 'Directory',
          data: {'failure': failure.message},
        ),
        (_) {},
      );
    }
    final accounts = clients.getRight().toNullable();
    _readAt = accounts == null ? null : DateTime.now();
    return DirectoryAccounts(
      clients: [
        for (final user in accounts ?? const <UserEntity>[])
          if (!ContactDirectory.isTeam(user)) ContactDirectory.fromClient(user),
      ],
      team: [
        ...?team.getRight().toNullable(),
        // An agent who may not list the team still recognises who also holds
        // the client role.
        ...?accounts?.where(ContactDirectory.isTeam),
      ],
      clientsUnavailable: accounts == null,
    );
  }

  /// Reads again what is old or failed. The previous list stays meanwhile.
  void refreshIfStale() {
    if (state.isLoading) return;
    final at = _readAt;
    if (at == null || DateTime.now().difference(at) > _staleAfter) {
      ref.invalidateSelf();
    }
  }
}

/// Reads the Wattisend conversations the inbox did not reach yet.
final _wattisendContactsProvider = FutureProvider.autoDispose<void>(
  (ref) => ref.watch(whatsAppRepositoryProvider)?.readEveryone(),
);

/// Everyone whose contact card can be sent: clients, drivers, vendors and the
/// people who write on Wattisend, from A to Z, without the team.
final shareableContactsProvider = Provider.autoDispose<ContactDirectoryView>((
  ref,
) {
  final sources = ref.watch(directorySourcesProvider);
  final accounts = ref.watch(directoryAccountsProvider);
  final known = accounts.value ?? const DirectoryAccounts();
  final wattisend = ref.watch(_wattisendContactsProvider);
  ref.watch(whatsAppChangesProvider);
  final repository = ref.watch(whatsAppRepositoryProvider);

  final drivers = sources[DirectorySource.drivers];
  final vendors = sources[DirectorySource.vendors];
  final stores = sources[DirectorySource.stores];
  // The team is only known once the accounts are read: nobody of it may show
  // in the meantime.
  final ready = accounts.hasValue;

  return ContactDirectoryView(
    contacts: !ready
        ? const []
        : ContactDirectory.alphabetical(
            ContactDirectory.shareable([
              // The names of the accounts are the most reliable, those people
              // choose on WhatsApp the least.
              ...drivers.contacts,
              ...vendors.contacts,
              ...known.clients,
              ...stores.contacts,
              for (final row in repository?.everyone ?? const <WhatsAppRow>[])
                ?ContactDirectory.fromWhatsApp(
                  conversation: '${row['id']}',
                  name: row['name']?.toString(),
                  phone: row['phone']?.toString(),
                ),
            ], team: known.team),
          ),
    unavailable: {
      if (drivers.isUnavailable) ContactKind.driver,
      if (vendors.isUnavailable && stores.isUnavailable) ContactKind.vendor,
      if (ready && known.clientsUnavailable) ContactKind.client,
    },
    isLoading:
        drivers.isLoading ||
        vendors.isLoading ||
        stores.isLoading ||
        accounts.isLoading ||
        wattisend.isLoading,
  );
});
