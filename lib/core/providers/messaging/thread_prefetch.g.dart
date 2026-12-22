// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'thread_prefetch.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(threadPrefetcher)
final threadPrefetcherProvider = ThreadPrefetcherProvider._();

final class ThreadPrefetcherProvider
    extends
        $FunctionalProvider<
          ThreadPrefetcher,
          ThreadPrefetcher,
          ThreadPrefetcher
        >
    with $Provider<ThreadPrefetcher> {
  ThreadPrefetcherProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'threadPrefetcherProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$threadPrefetcherHash();

  @$internal
  @override
  $ProviderElement<ThreadPrefetcher> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  ThreadPrefetcher create(Ref ref) {
    return threadPrefetcher(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ThreadPrefetcher value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ThreadPrefetcher>(value),
    );
  }
}

String _$threadPrefetcherHash() => r'8d079e1d168218371c6fd89c625f4af39f83aa7b';
