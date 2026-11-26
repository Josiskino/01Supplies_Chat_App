// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'location_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Kept alive: it remembers a missing native plugin for the whole session.

@ProviderFor(currentLocationService)
final currentLocationServiceProvider = CurrentLocationServiceProvider._();

/// Kept alive: it remembers a missing native plugin for the whole session.

final class CurrentLocationServiceProvider
    extends
        $FunctionalProvider<
          CurrentLocationService,
          CurrentLocationService,
          CurrentLocationService
        >
    with $Provider<CurrentLocationService> {
  /// Kept alive: it remembers a missing native plugin for the whole session.
  CurrentLocationServiceProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'currentLocationServiceProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$currentLocationServiceHash();

  @$internal
  @override
  $ProviderElement<CurrentLocationService> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  CurrentLocationService create(Ref ref) {
    return currentLocationService(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(CurrentLocationService value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<CurrentLocationService>(value),
    );
  }
}

String _$currentLocationServiceHash() =>
    r'31763335473512abeb1ce6ee7cda5bd815d389df';
