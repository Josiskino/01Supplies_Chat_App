// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'directory_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(directoryDataSource)
final directoryDataSourceProvider = DirectoryDataSourceProvider._();

final class DirectoryDataSourceProvider
    extends
        $FunctionalProvider<
          DirectoryDataSourceContract,
          DirectoryDataSourceContract,
          DirectoryDataSourceContract
        >
    with $Provider<DirectoryDataSourceContract> {
  DirectoryDataSourceProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'directoryDataSourceProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$directoryDataSourceHash();

  @$internal
  @override
  $ProviderElement<DirectoryDataSourceContract> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  DirectoryDataSourceContract create(Ref ref) {
    return directoryDataSource(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(DirectoryDataSourceContract value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<DirectoryDataSourceContract>(value),
    );
  }
}

String _$directoryDataSourceHash() =>
    r'32f55985b03d6748a43440ce1e658634edc3bc2f';

@ProviderFor(directoryRepository)
final directoryRepositoryProvider = DirectoryRepositoryProvider._();

final class DirectoryRepositoryProvider
    extends
        $FunctionalProvider<
          DirectoryRepository,
          DirectoryRepository,
          DirectoryRepository
        >
    with $Provider<DirectoryRepository> {
  DirectoryRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'directoryRepositoryProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$directoryRepositoryHash();

  @$internal
  @override
  $ProviderElement<DirectoryRepository> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  DirectoryRepository create(Ref ref) {
    return directoryRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(DirectoryRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<DirectoryRepository>(value),
    );
  }
}

String _$directoryRepositoryHash() =>
    r'484d302ad03615e413eb6e581284789557c674bd';

@ProviderFor(fetchAllUsersUseCase)
final fetchAllUsersUseCaseProvider = FetchAllUsersUseCaseProvider._();

final class FetchAllUsersUseCaseProvider
    extends
        $FunctionalProvider<
          FetchAllUsersUseCase,
          FetchAllUsersUseCase,
          FetchAllUsersUseCase
        >
    with $Provider<FetchAllUsersUseCase> {
  FetchAllUsersUseCaseProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'fetchAllUsersUseCaseProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$fetchAllUsersUseCaseHash();

  @$internal
  @override
  $ProviderElement<FetchAllUsersUseCase> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  FetchAllUsersUseCase create(Ref ref) {
    return fetchAllUsersUseCase(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(FetchAllUsersUseCase value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<FetchAllUsersUseCase>(value),
    );
  }
}

String _$fetchAllUsersUseCaseHash() =>
    r'c9146394f723b80cb05a627bdb40fb6e531a7b0b';

@ProviderFor(fetchAllStoresUseCase)
final fetchAllStoresUseCaseProvider = FetchAllStoresUseCaseProvider._();

final class FetchAllStoresUseCaseProvider
    extends
        $FunctionalProvider<
          FetchAllStoresUseCase,
          FetchAllStoresUseCase,
          FetchAllStoresUseCase
        >
    with $Provider<FetchAllStoresUseCase> {
  FetchAllStoresUseCaseProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'fetchAllStoresUseCaseProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$fetchAllStoresUseCaseHash();

  @$internal
  @override
  $ProviderElement<FetchAllStoresUseCase> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  FetchAllStoresUseCase create(Ref ref) {
    return fetchAllStoresUseCase(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(FetchAllStoresUseCase value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<FetchAllStoresUseCase>(value),
    );
  }
}

String _$fetchAllStoresUseCaseHash() =>
    r'd2eb2c3cfb76cb41c870d7d071b1359de7531171';

/// The remote part of the contacts directory: every driver, every vendor
/// account and every store, from `GET /users?role=…` and `GET /stores`.
///
/// Kept alive for the session: the lists are long to page through, and the
/// Contacts tab must show them instantly when it is reopened. A cached copy
/// is painted at once on launch, then each source is refreshed and replaces
/// its part of the list as soon as it arrives, without waiting for the
/// others. A source that fails keeps its previous contacts.

@ProviderFor(DirectorySources)
final directorySourcesProvider = DirectorySourcesProvider._();

/// The remote part of the contacts directory: every driver, every vendor
/// account and every store, from `GET /users?role=…` and `GET /stores`.
///
/// Kept alive for the session: the lists are long to page through, and the
/// Contacts tab must show them instantly when it is reopened. A cached copy
/// is painted at once on launch, then each source is refreshed and replaces
/// its part of the list as soon as it arrives, without waiting for the
/// others. A source that fails keeps its previous contacts.
final class DirectorySourcesProvider
    extends $NotifierProvider<DirectorySources, DirectorySourcesState> {
  /// The remote part of the contacts directory: every driver, every vendor
  /// account and every store, from `GET /users?role=…` and `GET /stores`.
  ///
  /// Kept alive for the session: the lists are long to page through, and the
  /// Contacts tab must show them instantly when it is reopened. A cached copy
  /// is painted at once on launch, then each source is refreshed and replaces
  /// its part of the list as soon as it arrives, without waiting for the
  /// others. A source that fails keeps its previous contacts.
  DirectorySourcesProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'directorySourcesProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$directorySourcesHash();

  @$internal
  @override
  DirectorySources create() => DirectorySources();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(DirectorySourcesState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<DirectorySourcesState>(value),
    );
  }
}

String _$directorySourcesHash() => r'34a457b5b49698a4d832dadfa5670c71c33c6812';

/// The remote part of the contacts directory: every driver, every vendor
/// account and every store, from `GET /users?role=…` and `GET /stores`.
///
/// Kept alive for the session: the lists are long to page through, and the
/// Contacts tab must show them instantly when it is reopened. A cached copy
/// is painted at once on launch, then each source is refreshed and replaces
/// its part of the list as soon as it arrives, without waiting for the
/// others. A source that fails keeps its previous contacts.

abstract class _$DirectorySources extends $Notifier<DirectorySourcesState> {
  DirectorySourcesState build();
  @$mustCallSuper
  @override
  void runBuild() {
    final ref = this.ref as $Ref<DirectorySourcesState, DirectorySourcesState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<DirectorySourcesState, DirectorySourcesState>,
              DirectorySourcesState,
              Object?,
              Object?
            >;
    element.handleCreate(ref, build);
  }
}

/// The merged directory: remote sources plus everyone the team exchanged
/// with, taken from the inbox.
///
/// Clients come from the inbox rather than from `GET /users?role=client`:
/// the directory lists the clients who interacted with the team, not every
/// account on the platform. Because the inbox already refreshes on realtime
/// events (new conversation, new message), a client writing for the first
/// time appears here without any extra call.

@ProviderFor(contactDirectory)
final contactDirectoryProvider = ContactDirectoryProvider._();

/// The merged directory: remote sources plus everyone the team exchanged
/// with, taken from the inbox.
///
/// Clients come from the inbox rather than from `GET /users?role=client`:
/// the directory lists the clients who interacted with the team, not every
/// account on the platform. Because the inbox already refreshes on realtime
/// events (new conversation, new message), a client writing for the first
/// time appears here without any extra call.

final class ContactDirectoryProvider
    extends
        $FunctionalProvider<
          ContactDirectoryView,
          ContactDirectoryView,
          ContactDirectoryView
        >
    with $Provider<ContactDirectoryView> {
  /// The merged directory: remote sources plus everyone the team exchanged
  /// with, taken from the inbox.
  ///
  /// Clients come from the inbox rather than from `GET /users?role=client`:
  /// the directory lists the clients who interacted with the team, not every
  /// account on the platform. Because the inbox already refreshes on realtime
  /// events (new conversation, new message), a client writing for the first
  /// time appears here without any extra call.
  ContactDirectoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'contactDirectoryProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$contactDirectoryHash();

  @$internal
  @override
  $ProviderElement<ContactDirectoryView> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  ContactDirectoryView create(Ref ref) {
    return contactDirectory(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ContactDirectoryView value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ContactDirectoryView>(value),
    );
  }
}

String _$contactDirectoryHash() => r'890bcdcfea52159d09c1366cc86db0c42f03a81a';
