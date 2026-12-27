// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'contact_directory_cache.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(contactDirectoryCache)
final contactDirectoryCacheProvider = ContactDirectoryCacheProvider._();

final class ContactDirectoryCacheProvider
    extends
        $FunctionalProvider<
          ContactDirectoryCache,
          ContactDirectoryCache,
          ContactDirectoryCache
        >
    with $Provider<ContactDirectoryCache> {
  ContactDirectoryCacheProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'contactDirectoryCacheProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$contactDirectoryCacheHash();

  @$internal
  @override
  $ProviderElement<ContactDirectoryCache> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  ContactDirectoryCache create(Ref ref) {
    return contactDirectoryCache(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ContactDirectoryCache value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ContactDirectoryCache>(value),
    );
  }
}

String _$contactDirectoryCacheHash() =>
    r'ce5683c3137be0e9989f7ddf229255905a7695c7';
