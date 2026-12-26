// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'discussion_sounds_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Whether discussions make sounds. On by default; the setting is per device.

@ProviderFor(DiscussionSounds)
final discussionSoundsProvider = DiscussionSoundsProvider._();

/// Whether discussions make sounds. On by default; the setting is per device.
final class DiscussionSoundsProvider
    extends $NotifierProvider<DiscussionSounds, bool> {
  /// Whether discussions make sounds. On by default; the setting is per device.
  DiscussionSoundsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'discussionSoundsProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$discussionSoundsHash();

  @$internal
  @override
  DiscussionSounds create() => DiscussionSounds();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(bool value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<bool>(value),
    );
  }
}

String _$discussionSoundsHash() => r'2f80d33ee2cc8558ae3b47e46ccdea58ac390347';

/// Whether discussions make sounds. On by default; the setting is per device.

abstract class _$DiscussionSounds extends $Notifier<bool> {
  bool build();
  @$mustCallSuper
  @override
  void runBuild() {
    final ref = this.ref as $Ref<bool, bool>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<bool, bool>,
              bool,
              Object?,
              Object?
            >;
    element.handleCreate(ref, build);
  }
}
