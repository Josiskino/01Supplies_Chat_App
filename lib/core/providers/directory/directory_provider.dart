import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fpdart/fpdart.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../data/datasources/abstract/directory/directory_datasource_contract.dart';
import '../../../data/datasources/remote/directory_remote_datasource.dart';
import '../../../data/repository/directory_repository_impl.dart';
import '../../../domain/entity/auth/user_role.dart';
import '../../../domain/entity/directory/contact_directory.dart';
import '../../../domain/entity/directory/directory_contact_entity.dart';
import '../../../domain/repository/directory/directory_repository.dart';
import '../../../domain/usecases/directory/directory_usecases.dart';
import '../../abstract/failure.dart';
import '../../utils/app_logger.dart';
import '../auth/auth_provider.dart';
import '../messaging/support_provider.dart';
import '../request/api_provider.dart';
import 'contact_directory_cache.dart';

export 'contact_directory_cache.dart' show DirectorySource;

part 'directory_provider.g.dart';

// ── Infrastructure ──────────────────────────────────────────────────────────

@riverpod
DirectoryDataSourceContract directoryDataSource(Ref ref) =>
    DirectoryRemoteDataSource(ref.watch(apiClientProvider));

@riverpod
DirectoryRepository directoryRepository(Ref ref) =>
    DirectoryRepositoryImpl(ref.watch(directoryDataSourceProvider));

// ── Use cases ───────────────────────────────────────────────────────────────

@riverpod
FetchAllUsersUseCase fetchAllUsersUseCase(Ref ref) =>
    FetchAllUsersUseCase(ref.watch(directoryRepositoryProvider));

@riverpod
FetchAllStoresUseCase fetchAllStoresUseCase(Ref ref) =>
    FetchAllStoresUseCase(ref.watch(directoryRepositoryProvider));

// ── Notifier ────────────────────────────────────────────────────────────────

/// State of one remote source of the directory.
class DirectorySourceState {
  const DirectorySourceState({
    this.contacts = const [],
    this.hasData = false,
    this.isLoading = false,
    this.failure,
  });

  final List<DirectoryContactEntity> contacts;

  /// Contacts were loaded at least once (from the API or the cache).
  final bool hasData;

  final bool isLoading;

  /// Failure of the latest fetch; cleared by the next success.
  final Failure? failure;

  /// Nothing to show and the API refused or failed: the UI says so instead
  /// of presenting an empty list as the truth.
  bool get isUnavailable => failure != null && !hasData;
}

/// Drivers, vendor accounts and stores, each loaded independently.
class DirectorySourcesState {
  const DirectorySourcesState(this.sources);

  static const empty = DirectorySourcesState({});

  final Map<DirectorySource, DirectorySourceState> sources;

  DirectorySourceState operator [](DirectorySource source) =>
      sources[source] ?? const DirectorySourceState();

  DirectorySourcesState with_(
    DirectorySource source,
    DirectorySourceState value,
  ) => DirectorySourcesState({...sources, source: value});
}

/// The remote part of the contacts directory: every driver, every vendor
/// account and every store, from `GET /users?role=…` and `GET /stores`.
///
/// Kept alive for the session: the lists are long to page through, and the
/// Contacts tab must show them instantly when it is reopened. A cached copy
/// is painted at once on launch, then each source is refreshed and replaces
/// its part of the list as soon as it arrives, without waiting for the
/// others. A source that fails keeps its previous contacts.
@Riverpod(keepAlive: true)
class DirectorySources extends _$DirectorySources {
  int _generation = 0;
  Future<void>? _inFlight;
  DateTime? _lastRefresh;

  /// A resume or a tab switch closer than this to the previous refresh
  /// does not hit the API again.
  static const staleAfter = Duration(minutes: 2);

  @override
  DirectorySourcesState build() {
    final me = ref.watch(currentUserProvider.select((u) => u?.id));
    final generation = ++_generation;
    _inFlight = null;
    _lastRefresh = null;
    if (me == null) return DirectorySourcesState.empty;
    Future.microtask(() => _start(me, generation));
    return const DirectorySourcesState({
      DirectorySource.drivers: DirectorySourceState(isLoading: true),
      DirectorySource.vendors: DirectorySourceState(isLoading: true),
      DirectorySource.stores: DirectorySourceState(isLoading: true),
    });
  }

  bool _current(int generation) => ref.mounted && generation == _generation;

  Future<void> _start(String me, int generation) async {
    final cached = await ref.read(contactDirectoryCacheProvider).load(me);
    if (!_current(generation)) return;
    var next = state;
    for (final entry in cached.entries) {
      if (next[entry.key].hasData) continue;
      next = next.with_(
        entry.key,
        DirectorySourceState(
          contacts: entry.value,
          hasData: true,
          isLoading: true,
        ),
      );
    }
    state = next;
    await refresh();
  }

  /// Reloads every source. Concurrent calls share the same fetch; the
  /// returned future completes once all sources settled.
  Future<void> refresh() {
    final me = ref.read(currentUserProvider)?.id;
    if (me == null) return Future.value();
    return _inFlight ??= _fetchAll(
      me,
      _generation,
    ).whenComplete(() => _inFlight = null);
  }

  /// Refreshes only when the data is older than [staleAfter] (app resume).
  Future<void> refreshIfStale() {
    final last = _lastRefresh;
    if (last != null && DateTime.now().difference(last) < staleAfter) {
      return Future.value();
    }
    return refresh();
  }

  Future<void> _fetchAll(String me, int generation) async {
    _lastRefresh = DateTime.now();
    var next = state;
    for (final source in DirectorySource.values) {
      final current = next[source];
      next = next.with_(
        source,
        DirectorySourceState(
          contacts: current.contacts,
          hasData: current.hasData,
          isLoading: true,
          failure: current.failure,
        ),
      );
    }
    state = next;

    await Future.wait([
      _load(DirectorySource.drivers, generation, _drivers),
      _load(DirectorySource.vendors, generation, _vendors),
      _load(DirectorySource.stores, generation, _stores),
    ]);
    if (!_current(generation)) return;
    await ref.read(contactDirectoryCacheProvider).save(me, {
      for (final source in DirectorySource.values)
        if (state[source].hasData) source: state[source].contacts,
    });
  }

  Future<Either<Failure, List<DirectoryContactEntity>>> _drivers() async {
    final result = await ref
        .read(fetchAllUsersUseCaseProvider)
        .call(const FetchAllUsersParams(roles: [UserRole.delivery]));
    return result.map(
      (users) => [
        for (final u in users) ContactDirectory.fromUser(u, ContactKind.driver),
      ],
    );
  }

  Future<Either<Failure, List<DirectoryContactEntity>>> _vendors() async {
    final result = await ref
        .read(fetchAllUsersUseCaseProvider)
        .call(const FetchAllUsersParams(roles: [UserRole.vendor]));
    return result.map(
      (users) => [
        for (final u in users) ContactDirectory.fromUser(u, ContactKind.vendor),
      ],
    );
  }

  Future<Either<Failure, List<DirectoryContactEntity>>> _stores() async {
    final result = await ref
        .read(fetchAllStoresUseCaseProvider)
        .call(const FetchAllStoresParams());
    return result.map(
      (stores) => [for (final s in stores) ContactDirectory.fromStore(s)],
    );
  }

  Future<void> _load(
    DirectorySource source,
    int generation,
    Future<Either<Failure, List<DirectoryContactEntity>>> Function() fetch,
  ) async {
    Either<Failure, List<DirectoryContactEntity>> result;
    try {
      result = await fetch();
    } catch (error) {
      result = Left(UnexpectedFailure(error.toString()));
    }
    if (!_current(generation)) return;
    final previous = state[source];
    state = state.with_(
      source,
      result.match((failure) {
        AppLogger().warning(
          'Directory source unavailable',
          feature: 'Directory',
          data: {'source': source.name, 'failure': failure.message},
        );
        return DirectorySourceState(
          contacts: previous.contacts,
          hasData: previous.hasData,
          failure: failure,
        );
      }, (contacts) => DirectorySourceState(contacts: contacts, hasData: true)),
    );
  }
}

/// What the Contacts tab displays.
class ContactDirectoryView {
  const ContactDirectoryView({
    required this.contacts,
    this.unavailable = const {},
    this.isLoading = false,
  });

  /// Merged, de-duplicated and sorted.
  final List<DirectoryContactEntity> contacts;

  /// Kinds whose source could not be loaded and has nothing cached.
  final Set<ContactKind> unavailable;

  /// At least one source is still loading.
  final bool isLoading;
}

/// The merged directory: remote sources plus everyone the team exchanged
/// with, taken from the inbox.
///
/// Clients come from the inbox rather than from `GET /users?role=client`:
/// the directory lists the clients who interacted with the team, not every
/// account on the platform. Because the inbox already refreshes on realtime
/// events (new conversation, new message), a client writing for the first
/// time appears here without any extra call.
@riverpod
ContactDirectoryView contactDirectory(Ref ref) {
  final sources = ref.watch(directorySourcesProvider);
  final inbox = ref.watch(supportQueueProvider);

  final drivers = sources[DirectorySource.drivers];
  final vendors = sources[DirectorySource.vendors];
  final stores = sources[DirectorySource.stores];
  final interactions = inbox.value ?? const [];

  final merged = ContactDirectory.merge([
    // Accounts first: their names are the most reliable.
    ...drivers.contacts,
    ...vendors.contacts,
    for (final entry in interactions) ?ContactDirectory.fromInteraction(entry),
    ...stores.contacts,
  ]);

  return ContactDirectoryView(
    contacts: ContactDirectory.sort(merged),
    unavailable: {
      if (drivers.isUnavailable) ContactKind.driver,
      if (vendors.isUnavailable && stores.isUnavailable) ContactKind.vendor,
      if (inbox.hasError && !inbox.hasValue) ContactKind.client,
    },
    isLoading:
        drivers.isLoading ||
        vendors.isLoading ||
        stores.isLoading ||
        (inbox.isLoading && !inbox.hasValue),
  );
}
