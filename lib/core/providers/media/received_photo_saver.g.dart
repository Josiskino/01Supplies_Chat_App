// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'received_photo_saver.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Whether pictures received in a thread go to the photo library by
/// themselves. On by default, like other messengers; the setting is per
/// device.

@ProviderFor(AutoSaveReceivedPhotos)
final autoSaveReceivedPhotosProvider = AutoSaveReceivedPhotosProvider._();

/// Whether pictures received in a thread go to the photo library by
/// themselves. On by default, like other messengers; the setting is per
/// device.
final class AutoSaveReceivedPhotosProvider
    extends $NotifierProvider<AutoSaveReceivedPhotos, bool> {
  /// Whether pictures received in a thread go to the photo library by
  /// themselves. On by default, like other messengers; the setting is per
  /// device.
  AutoSaveReceivedPhotosProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'autoSaveReceivedPhotosProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$autoSaveReceivedPhotosHash();

  @$internal
  @override
  AutoSaveReceivedPhotos create() => AutoSaveReceivedPhotos();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(bool value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<bool>(value),
    );
  }
}

String _$autoSaveReceivedPhotosHash() =>
    r'ae5b2b115935406874d865881fcf0fa41180dec3';

/// Whether pictures received in a thread go to the photo library by
/// themselves. On by default, like other messengers; the setting is per
/// device.

abstract class _$AutoSaveReceivedPhotos extends $Notifier<bool> {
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

@ProviderFor(receivedPhotoSaver)
final receivedPhotoSaverProvider = ReceivedPhotoSaverProvider._();

final class ReceivedPhotoSaverProvider
    extends
        $FunctionalProvider<
          ReceivedPhotoSaver,
          ReceivedPhotoSaver,
          ReceivedPhotoSaver
        >
    with $Provider<ReceivedPhotoSaver> {
  ReceivedPhotoSaverProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'receivedPhotoSaverProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$receivedPhotoSaverHash();

  @$internal
  @override
  $ProviderElement<ReceivedPhotoSaver> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  ReceivedPhotoSaver create(Ref ref) {
    return receivedPhotoSaver(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ReceivedPhotoSaver value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ReceivedPhotoSaver>(value),
    );
  }
}

String _$receivedPhotoSaverHash() =>
    r'ee883d6885ca8dcda8875936d0c6f671465fa4bb';
